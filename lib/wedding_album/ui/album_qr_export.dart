/// The QR as something to hand to whoever prints the signage — the app's
/// version of the web dashboard's "Download" (a PNG of the canvas) and
/// "Print" (a printable card with only the code on it, not the dashboard).
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

/// Same ink as the web's `fgColor="#2d2d2d"`.
const Color albumQrInk = Color(0xFF2D2D2D);

/// A white-backed PNG with a quiet zone (`includeMargin` on the web), big
/// enough to survive being printed.
Future<Uint8List> renderAlbumQrPng(String data, {double size = 1024}) async {
  final painter = QrPainter(
    data: data,
    version: QrVersions.auto,
    errorCorrectionLevel: QrErrorCorrectLevel.M,
    gapless: true,
    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: albumQrInk),
    dataModuleStyle: const QrDataModuleStyle(
      dataModuleShape: QrDataModuleShape.square,
      color: albumQrInk,
    ),
  );
  final margin = (size * 0.08).roundToDouble();
  final total = size + margin * 2;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, total, total), Paint()..color = const Color(0xFFFFFFFF));
  canvas.save();
  canvas.translate(margin, margin);
  painter.paint(canvas, Size.square(size));
  canvas.restore();

  final image = await recorder.endRecording().toImage(total.round(), total.round());
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('QR image could not be encoded');
    return bytes.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Opens the share sheet with the QR as `wedding-album-qr.png` (from there it
/// can be saved to the phone or sent to a printer shop).
Future<void> shareAlbumQr(String url) async {
  final png = await renderAlbumQrPng(url);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/wedding-album-qr.png');
  await file.writeAsBytes(png, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'image/png', name: 'wedding-album-qr.png')],
      text: 'Scan to share your photos with us: $url',
      subject: 'Share your photos with us',
    ),
  );
}

/// The web's `printQr` sheet: heading, one line, the code, the link under it.
Future<void> printAlbumQr(String url) async {
  final png = await renderAlbumQrPng(url);
  final qr = pw.MemoryImage(png);
  final heading = pw.Font.timesBold();
  final body = pw.Font.times();

  await Printing.layoutPdf(
    name: 'Scan to share your photos',
    onLayout: (PdfPageFormat format) async {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 56),
          build: (_) => pw.Center(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(
                  'Share your photos with us',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: heading, fontSize: 30, color: PdfColor.fromInt(0xFF2D2D2D)),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Scan this code with your phone camera',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: body, fontSize: 17, color: PdfColor.fromInt(0xFF555555)),
                ),
                pw.SizedBox(height: 28),
                pw.Image(qr, width: 260, height: 260),
                pw.SizedBox(height: 26),
                pw.Text(
                  url,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: body, fontSize: 11, color: PdfColor.fromInt(0xFF888888)),
                ),
              ],
            ),
          ),
        ),
      );
      return doc.save();
    },
  );
}
