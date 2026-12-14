/// Draws an invitation's text off-screen — port of the website's
/// `design/exportCard.js` and the animation maths in `einviteDesign.js`.
///
/// * [renderVideoLayers] is what the server needs to make a video's MP4:
///   every text box as a small transparent PNG (plus one PNG per frame of its
///   entrance animation, at 15 fps) and where it goes on a 720-wide frame.
///   The server lays them over the footage. This is `renderVideoLayers`,
///   step for step: same 720 width, same 6 px padding around the ink, same
///   extra room below for "slide-up", same frame count (`ceil(0.8·15)+1`).
/// * [renderPagePng] is `renderPageToCanvas` for a still card (white, then
///   the background stretched to fill, then the text) — the web's
///   "Download".
///
/// Text is laid out with the same [einviteTextStyle] the on-screen card
/// uses, so the video shows exactly what the customer saw while typing.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

import '../../data/einvite_design.dart';
import '../einvite_page_view.dart' show einviteTextStyle;

// -----------------------------------------------------------------------------
// Animation (einviteDesign.js)
// -----------------------------------------------------------------------------

const double kEinviteAnimationSeconds = 0.8;

/// Slide distance in units of the 1000-wide design space.
const double kEinviteSlideDistance = 40;
const double _kZoomFrom = 0.8;

const int kEinviteVideoOutWidth = 720;
const int kEinviteLayerFps = 15;

/// A text box's look partway through its entrance.
class EinviteEntranceState {
  const EinviteEntranceState({
    required this.opacity,
    required this.dy,
    required this.scale,
    required this.reveal,
  });

  final double opacity;

  /// Downwards offset in design units.
  final double dy;
  final double scale;

  /// 0–1 of the box width shown.
  final double reveal;
}

double _easeOut(double p) => 1 - math.pow(1 - p, 3).toDouble();

/// `entranceState(animation, local)`.
EinviteEntranceState einviteEntranceState(String animation, double local) {
  if (animation == 'none') {
    return const EinviteEntranceState(opacity: 1, dy: 0, scale: 1, reveal: 1);
  }
  final e = _easeOut(
    math.min(1, math.max(0, local / kEinviteAnimationSeconds)).toDouble(),
  );
  switch (animation) {
    case 'slide-up':
      return EinviteEntranceState(
        opacity: e,
        dy: (1 - e) * kEinviteSlideDistance,
        scale: 1,
        reveal: 1,
      );
    case 'zoom-in':
      return EinviteEntranceState(
        opacity: e,
        dy: 0,
        scale: _kZoomFrom + (1 - _kZoomFrom) * e,
        reveal: 1,
      );
    case 'reveal':
      return EinviteEntranceState(opacity: 1, dy: 0, scale: 1, reveal: e);
    default:
      return EinviteEntranceState(opacity: e, dy: 0, scale: 1, reveal: 1);
  }
}

/// `animationFrameCount(animation, fps)`.
int einviteAnimationFrameCount(String animation, int fps) =>
    animation == 'none' ? 1 : (kEinviteAnimationSeconds * fps).ceil() + 1;

// -----------------------------------------------------------------------------
// Drawing
// -----------------------------------------------------------------------------

/// The laid-out text of one field and the box it occupies (`fieldBox`).
class _FieldLayout {
  _FieldLayout(this.painter, this.box);

  final TextPainter painter;
  final Rect box;
}

TextAlign _align(String align) {
  switch (align) {
    case 'left':
      return TextAlign.left;
    case 'right':
      return TextAlign.right;
    default:
      return TextAlign.center;
  }
}

/// How a field's text is styled; [einviteTextStyle] unless a test swaps it.
typedef EinviteFieldStyler =
    TextStyle Function(EinviteField field, double scale);

_FieldLayout _layoutField(
  EinviteField field,
  double scale,
  double width,
  double height, {
  EinviteFieldStyler styleFor = einviteTextStyle,
}) {
  final text = field.uppercase
      ? field.defaultText.toUpperCase()
      : field.defaultText;
  final painter = TextPainter(
    text: TextSpan(text: text, style: styleFor(field, scale)),
    // A field without a box width is drawn from its left edge, unwrapped.
    textAlign: field.width == null ? TextAlign.left : _align(field.align),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  );
  final boxWidth = field.width == null ? null : field.width! * width;
  if (boxWidth == null) {
    painter.layout();
  } else {
    painter.layout(minWidth: boxWidth, maxWidth: boxWidth);
  }
  final box = Rect.fromLTWH(
    field.x * width,
    field.y * height,
    boxWidth ?? math.max(painter.width, 1),
    painter.height,
  );
  return _FieldLayout(painter, box);
}

/// `drawFieldState` — one text box in an animation state.
void _drawFieldState(
  Canvas canvas,
  _FieldLayout layout,
  EinviteEntranceState state,
  double scale,
) {
  final box = layout.box;
  canvas.save();
  final cx = box.left + box.width / 2;
  final cy = box.top + box.height / 2;
  canvas.translate(cx, cy + state.dy * scale);
  canvas.scale(state.scale, state.scale);
  canvas.translate(-cx, -cy);
  if (state.reveal < 1) {
    canvas.clipRect(
      Rect.fromLTWH(
        box.left,
        box.top - box.height * 0.5,
        box.width * state.reveal,
        box.height * 2,
      ),
    );
  }
  final faded = state.opacity < 1;
  if (faded) {
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, state.opacity.clamp(0.0, 1.0)),
    );
  }
  layout.painter.paint(canvas, box.topLeft);
  if (faded) canvas.restore();
  canvas.restore();
}

/// The smallest rectangle holding every visible pixel (`inkBounds`), or null.
/// [rgba] is `width × height` straight RGBA.
({int x0, int y0, int x1, int y1})? einviteInkBounds(
  Uint8List rgba,
  int width,
  int height,
) {
  var x0 = width, y0 = height, x1 = -1, y1 = -1;
  for (var y = 0; y < height; y++) {
    final row = y * width * 4;
    for (var x = 0; x < width; x++) {
      if (rgba[row + x * 4 + 3] > 0) {
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
  }
  return x1 < 0 ? null : (x0: x0, y0: y0, x1: x1, y1: y1);
}

Future<ui.Image> _record(
  int width,
  int height,
  void Function(Canvas canvas) draw,
) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  draw(canvas);
  final picture = recorder.endRecording();
  return picture.toImage(width, height).whenComplete(picture.dispose);
}

Future<Uint8List> _png(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (data == null) throw StateError('Could not create the image');
  return data.buffer.asUint8List();
}

Future<void> _fontsReady(List<EinvitePage> pages) async {
  // Building the styles requests the Google fonts; wait for them so the
  // first frame is not drawn in a fallback face.
  for (final page in pages) {
    for (final field in page.fields) {
      einviteTextStyle(field, 1);
    }
  }
  try {
    await GoogleFonts.pendingFonts();
  } catch (_) {
    // A font that will not load falls back, exactly as on screen.
  }
}

/// Where one text box goes on the video, and how many frames it has.
class EinviteVideoLayer {
  const EinviteVideoLayer({
    required this.scene,
    required this.field,
    required this.frames,
    required this.fps,
    required this.x,
    required this.y,
  });

  final int scene;
  final String field;
  final int frames;
  final int fps;
  final int x;
  final int y;

  Map<String, dynamic> toJson() => {
    'scene': scene,
    'field': field,
    'frames': frames,
    'fps': fps,
    'x': x,
    'y': y,
  };
}

/// `{layers, blobs}` — [frames] are in layer order.
class EinviteVideoLayers {
  const EinviteVideoLayers(this.layers, this.frames);

  final List<EinviteVideoLayer> layers;
  final List<Uint8List> frames;
}

/// Port of `renderVideoLayers(pages)`. [styleFor] is for tests, which
/// cannot download Google fonts.
Future<EinviteVideoLayers> renderVideoLayers(
  List<EinvitePage> pages, {
  EinviteFieldStyler? styleFor,
}) async {
  const width = kEinviteVideoOutWidth;
  const scale = width / kDesignWidth;
  final layers = <EinviteVideoLayer>[];
  final frames = <Uint8List>[];

  if (styleFor == null) await _fontsReady(pages);

  for (var sceneIndex = 0; sceneIndex < pages.length; sceneIndex++) {
    final page = pages[sceneIndex];
    final height = (width * page.heightFactor).round();

    for (final field in page.fields) {
      if (field.defaultText.trim().isEmpty) continue;
      final animation = field.animation.isEmpty ? 'fade' : field.animation;
      final layout = _layoutField(
        field,
        scale,
        width.toDouble(),
        height.toDouble(),
        styleFor: styleFor ?? einviteTextStyle,
      );
      const still = EinviteEntranceState(
        opacity: 1,
        dy: 0,
        scale: 1,
        reveal: 1,
      );

      // Where the finished text sits, then room for where it moves from.
      final full = await _record(
        width,
        height,
        (canvas) => _drawFieldState(canvas, layout, still, scale),
      );
      final raw = await full.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      full.dispose();
      if (raw == null) continue;
      final ink = einviteInkBounds(raw.buffer.asUint8List(), width, height);
      if (ink == null) continue;

      const pad = 6;
      final slide = animation == 'slide-up'
          ? (kEinviteSlideDistance * scale).ceil()
          : 0;
      final cropX = math.max(0, ink.x0 - pad);
      final cropY = math.max(0, ink.y0 - pad);
      final cropW = math.min(width, ink.x1 + pad + 1) - cropX;
      final cropH = math.min(height, ink.y1 + pad + 1 + slide) - cropY;

      final count = einviteAnimationFrameCount(animation, kEinviteLayerFps);
      for (var frame = 0; frame < count; frame++) {
        final state = count == 1
            ? still
            : einviteEntranceState(animation, frame / kEinviteLayerFps);
        final image = await _record(cropW, cropH, (canvas) {
          canvas.translate(-cropX.toDouble(), -cropY.toDouble());
          _drawFieldState(canvas, layout, state, scale);
        });
        frames.add(await _png(image));
      }
      layers.add(
        EinviteVideoLayer(
          scene: sceneIndex,
          field: field.id,
          frames: count,
          fps: kEinviteLayerFps,
          x: cropX,
          y: cropY,
        ),
      );
    }
  }
  return EinviteVideoLayers(layers, frames);
}

/// Port of `renderPageToCanvas(page, CARD_WIDTH)` → PNG: a full-resolution
/// still card for the customer to save or send.
Future<Uint8List> renderPagePng(
  EinvitePage page, {
  int outputWidth = 1000,
  http.Client? client,
}) async {
  final width = outputWidth;
  final height = (outputWidth * page.heightFactor).round();
  final scale = width / kDesignWidth;
  await _fontsReady([page]);

  ui.Image? background;
  if (page.backgroundUrl.isNotEmpty) {
    try {
      final c = client ?? http.Client();
      final res = await c
          .get(Uri.parse(page.backgroundUrl))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        final codec = await ui.instantiateImageCodec(res.bodyBytes);
        background = (await codec.getNextFrame()).image;
      }
      if (client == null) c.close();
    } catch (_) {
      // The web throws here; a card with a clean white backdrop is kinder.
    }
  }

  final layouts = [
    for (final field in page.fields)
      if (field.defaultText.isNotEmpty)
        _layoutField(field, scale, width.toDouble(), height.toDouble()),
  ];
  const still = EinviteEntranceState(opacity: 1, dy: 0, scale: 1, reveal: 1);
  final image = await _record(width, height, (canvas) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final bg = background;
    if (bg != null) {
      // Stretched to fill, never cropped (`drawImage(bg, 0, 0, w, h)`).
      canvas.drawImageRect(
        bg,
        Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
    }
    for (final layout in layouts) {
      _drawFieldState(canvas, layout, still, scale);
    }
  });
  background?.dispose();
  return _png(image);
}
