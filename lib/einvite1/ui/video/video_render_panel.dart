/// "Video file (MP4)" — port of the website's `share/VideoRenderPanel.jsx`.
///
/// Makes the couple's MP4 on the server and offers it to play, send or save:
///   * the text is drawn on the phone ([renderVideoLayers]) and uploaded with
///     `POST einvites/cards/:id/render`;
///   * `GET einvites/cards/:id/render` is polled every 2 s while the server
///     is queued/rendering (4 s after a failed poll), as on the web;
///   * a paid design that is still locked is paid for here first
///     ([payForInvitation]), then the video is created straight away;
///   * [autoStart] creates the video once the status has loaded, unless an
///     up-to-date one exists — the web's `?create=1` after the Review step.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../../core/core.dart';
import '../../data/einvite_api.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_payment.dart';
import '../einvite_widgets.dart';
import 'einvite_video_layers.dart';

/// Draws the text layers. Injected in tests (painting real PNGs needs the
/// engine); defaults to [renderVideoLayers].
typedef EinviteLayerRenderer =
    Future<EinviteVideoLayers> Function(List<EinvitePage> pages);

class EinviteVideoRenderPanel extends StatefulWidget {
  const EinviteVideoRenderPanel({
    super.key,
    required this.api,
    required this.card,
    required this.pages,
    this.autoStart = false,
    this.onUnlocked,
    this.renderLayers = renderVideoLayers,
    this.pollInterval = const Duration(seconds: 2),
  });

  final EinviteApi api;
  final Map<String, dynamic> card;
  final List<EinvitePage> pages;
  final bool autoStart;
  final VoidCallback? onUnlocked;
  final EinviteLayerRenderer renderLayers;
  final Duration pollInterval;

  @override
  State<EinviteVideoRenderPanel> createState() =>
      _EinviteVideoRenderPanelState();
}

class _EinviteVideoRenderPanelState extends State<EinviteVideoRenderPanel> {
  late bool _unlocked = widget.card['isUnlocked'] != false;
  late EinviteVideoRender _state = EinviteVideoRender.fromJson(
    widget.card['videoRender'],
  );

  /// Before the first poll answers (only matters for [autoStart]).
  late bool _statusLoading = widget.autoStart;
  bool _autoStarted = false;
  bool _paying = false;
  bool _preparing = false;
  bool _busy = false;
  Timer? _timer;

  String get _cardId => '${widget.card['id']}';
  EinvitePricing get _pricing => EinvitePricing.of(widget.card);
  bool get _working => _preparing || _paying || _state.isWorking;

  @override
  void initState() {
    super.initState();
    // Pick up a render already running (e.g. reopened mid-render).
    _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, _poll);
  }

  Future<void> _poll() async {
    try {
      final next = await widget.api.getVideoRender(_cardId);
      if (!mounted) return;
      setState(() {
        _state = _state.merge(next);
        _statusLoading = false;
      });
      if (_state.isWorking) _schedule(widget.pollInterval);
    } catch (_) {
      if (!mounted) return;
      setState(() => _statusLoading = false);
      _schedule(widget.pollInterval * 2);
    }
    _maybeAutoStart();
  }

  /// After the Review step: create once the status is known, unless an
  /// up-to-date video exists or one is being made.
  void _maybeAutoStart() {
    if (!widget.autoStart || _autoStarted || !_unlocked) return;
    if (_statusLoading || _working) return;
    if (_state.status == 'done' && _state.isCurrent) return;
    _autoStarted = true;
    _create();
  }

  Future<void> _create() async {
    setState(() => _preparing = true);
    try {
      final layers = await widget.renderLayers(widget.pages);
      final next = await widget.api.startVideoRender(
        _cardId,
        layers: [for (final l in layers.layers) l.toJson()],
        frames: layers.frames,
      );
      if (!mounted) return;
      setState(() {
        _state = EinviteVideoRender(
          status: next.status,
          url: next.url ?? _state.url,
          isCurrent: next.isCurrent,
          position: next.position,
        );
      });
      _schedule(widget.pollInterval);
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } catch (e) {
      debugPrint('[VideoRenderPanel] layers failed: $e');
      if (mounted) {
        AppSnackbar.error(context, "Couldn't start creating the video.");
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _payAndCreate() async {
    setState(() => _paying = true);
    try {
      final order = await payForInvitation(
        context,
        api: widget.api,
        cardId: _cardId,
      );
      if (order == null || !mounted) return;
      setState(() => _unlocked = true);
      widget.onUnlocked?.call();
      final number = '${order['orderNumber'] ?? ''}';
      AppSnackbar.success(
        context,
        'Payment successful${number.isEmpty ? '' : ' (order $number)'}. '
        'Creating your video now.',
      );
      setState(() => _paying = false);
      await _create();
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  String get _fileName =>
      '${einviteFileSlug('${widget.card['name'] ?? ''}')}.mp4';

  /// Downloads the MP4 to the cache so it can be handed to other apps.
  Future<File> _download() async {
    final res = await http
        .get(Uri.parse(_state.url!))
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) throw StateError("Couldn't fetch the video");
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$_fileName');
    await file.writeAsBytes(res.bodyBytes, flush: true);
    return file;
  }

  /// Phones hand the MP4 itself to WhatsApp and other apps — and the share
  /// sheet's "Save" is the download.
  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final file = await _download();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'video/mp4', name: _fileName)],
          text: '${widget.card['name'] ?? ''}',
        ),
      );
    } catch (e) {
      debugPrint('[VideoRenderPanel] share failed: $e');
      if (mounted) {
        AppSnackbar.info(
          context,
          "Sharing the file didn't work. Opening the video so you can save it.",
        );
        await einviteLaunch(Uri.parse(_state.url!));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _play() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _VideoDialog(url: _state.url!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasVideo = _state.hasVideo;
    return EinvitePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.movie_outlined, size: 18),
              const SizedBox(width: AppSpacing.sm),
              Text('Video file (MP4)', style: AppText.cardTitle),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_working) ...[
            Text(
              _paying
                  ? 'Waiting for your payment...'
                  : _preparing
                  ? 'Preparing your text and animations...'
                  : _state.status == 'queued' && _state.position > 1
                  ? 'Waiting to start (${_state.position - 1} ahead of you)...'
                  : 'Creating your video. This takes about 10–20 seconds...',
              style: AppText.bodySm,
            ),
            const SizedBox(height: AppSpacing.sm),
            const LinearProgressIndicator(minHeight: 4),
          ] else if (!_unlocked) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xs,
              children: [
                Text('This is a paid design.', style: AppText.bodySm),
                EinvitePriceTag(pricing: _pricing),
                Text(
                  'once, then create and re-create your video as often as you '
                  'like.',
                  style: AppText.bodySm,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            PremiumButton(
              label: 'Pay ${einviteRupees(_pricing.price)} & create video',
              icon: Icons.movie_creation_outlined,
              size: PremiumButtonSize.medium,
              onPressed: _payAndCreate,
            ),
          ] else ...[
            if (_state.status == 'failed')
              Text(
                _state.error ?? "We couldn't create your video.",
                style: AppText.bodySm.copyWith(color: AppColors.error),
              ),
            if (hasVideo && _state.isCurrent)
              Text('Your video is ready.', style: AppText.bodySm),
            if (hasVideo && !_state.isCurrent && _state.status != 'failed')
              Text(
                "You've changed the text since this video was made. Create it "
                'again to update it.',
                style: AppText.bodySm,
              ),
            if (!hasVideo && _state.status != 'failed')
              Text(
                'Create a 10-second MP4 to download or send on WhatsApp.',
                style: AppText.bodySm,
              ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (!hasVideo || !_state.isCurrent || _state.status == 'failed')
                  EinviteChipButton(
                    filled: true,
                    icon: hasVideo || _state.status == 'failed'
                        ? Icons.refresh_rounded
                        : Icons.movie_creation_outlined,
                    label: hasVideo
                        ? 'Create again'
                        : _state.status == 'failed'
                        ? 'Try again'
                        : 'Create video',
                    onPressed: _create,
                  ),
                if (hasVideo && (_state.url ?? '').isNotEmpty) ...[
                  EinviteChipButton(
                    label: 'Play',
                    icon: Icons.play_arrow_rounded,
                    onPressed: _play,
                  ),
                  EinviteChipButton(
                    label: _busy ? 'Preparing...' : 'Share video',
                    icon: Icons.ios_share_rounded,
                    onPressed: _busy ? null : _share,
                  ),
                  EinviteChipButton(
                    label: 'Download',
                    icon: Icons.download_rounded,
                    tooltip: 'Open the MP4 to save it',
                    onPressed: () => einviteLaunch(Uri.parse(_state.url!)),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Plays the finished MP4, with sound.
class _VideoDialog extends StatefulWidget {
  const _VideoDialog({required this.url});

  final String url;

  @override
  State<_VideoDialog> createState() => _VideoDialogState();
}

class _VideoDialogState extends State<_VideoDialog> {
  late final VideoPlayerController _controller =
      VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller
        .initialize()
        .then((_) {
          if (!mounted) return;
          setState(() {});
          _controller
            ..setLooping(true)
            ..play();
        })
        .catchError((Object e) {
          debugPrint('[VideoRenderPanel] playback failed: $e');
          if (mounted) setState(() => _failed = true);
        });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller.value.isInitialized;
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: Stack(
        children: [
          AspectRatio(
            aspectRatio: ready ? _controller.value.aspectRatio : 9 / 16,
            child: _failed
                ? Center(
                    child: Text(
                      "The video couldn't be played.",
                      style: AppText.body.copyWith(color: Colors.white),
                    ),
                  )
                : ready
                ? GestureDetector(
                    onTap: () => setState(() {
                      _controller.value.isPlaying
                          ? _controller.pause()
                          : _controller.play();
                    }),
                    child: VideoPlayer(_controller),
                  )
                : const Center(child: AppLoader(color: Colors.white)),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              tooltip: 'Close',
              color: Colors.white,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}
