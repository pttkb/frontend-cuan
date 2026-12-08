import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

/// Hasil menyimpan QR ke galeri.
enum QrSaveResult { saved, permissionDenied, failed }

/// Gambar QRIS untuk disimpan / dibagikan, supaya bisa dibayar dari HP yang
/// sama (unggah dari galeri di aplikasi bank / e-wallet).
///
/// Fungsi simpan dan bagikan bisa diganti di tes ([save], [share]).
class QrExport {
  QrExport._();

  /// PNG: judul, nominal, QR besar berlatar putih (dengan zona tenang supaya
  /// mudah dipindai), nomor invoice, dan batas bayar.
  static Future<Uint8List> render({
    required String data,
    required String title,
    required String amount,
    String? invoice,
    String? until,
  }) async {
    const w = 720.0, pad = 56.0, qr = w - pad * 2;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    TextPainter text(String s, double size, FontWeight weight, Color color) =>
        TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(
              fontSize: size,
              fontWeight: weight,
              color: color,
              height: 1.25,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: w - pad * 2);

    const ink = Color(0xFF1F1F1F), muted = Color(0xFF5F5F5F);
    final head = [
      text('QRIS', 26, FontWeight.w700, const Color(0xFF00787C)),
      text(title, 32, FontWeight.w700, ink),
      text(amount, 48, FontWeight.w800, ink),
    ];
    final foot = [
      if (invoice != null && invoice.isNotEmpty)
        text(invoice, 26, FontWeight.w600, muted),
      if (until != null && until.isNotEmpty)
        text(until, 26, FontWeight.w500, muted),
    ];

    double headH = 0, footH = 0;
    for (final p in head) {
      headH += p.height + 8;
    }
    for (final p in foot) {
      footH += p.height + 6;
    }
    final h = pad + headH + 24 + qr + 28 + footH + pad;

    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);

    var y = pad;
    for (final p in head) {
      p.paint(canvas, Offset((w - p.width) / 2, y));
      y += p.height + 8;
    }
    y += 24;

    canvas.save();
    canvas.translate(pad, y);
    QrPainter(
      data: data,
      version: QrVersions.auto,
      gapless: true,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
    ).paint(canvas, const Size(qr, qr));
    canvas.restore();
    y += qr + 28;

    for (final p in foot) {
      p.paint(canvas, Offset((w - p.width) / 2, y));
      y += p.height + 6;
    }

    final image = await recorder.endRecording().toImage(w.toInt(), h.ceil());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  /// Simpan PNG ke galeri. Izin diminta otomatis bila perlu.
  static Future<QrSaveResult> Function(Uint8List png, String name) save =
      _galSave;

  /// Buka lembar bagikan sistem dengan PNG.
  static Future<void> Function(Uint8List png, String name, String text) share =
      _sharePng;

  /// Buka aplikasi galeri (aksi "Lihat" setelah tersimpan).
  static Future<void> Function() openGallery = Gal.open;

  static Future<QrSaveResult> _galSave(Uint8List png, String name) async {
    try {
      await Gal.putImageBytes(png, name: name);
      return QrSaveResult.saved;
    } on GalException catch (e) {
      return e.type == GalExceptionType.permissionDenied
          ? QrSaveResult.permissionDenied
          : QrSaveResult.failed;
    } catch (_) {
      return QrSaveResult.failed;
    }
  }

  static Future<void> _sharePng(Uint8List png, String name, String text) =>
      SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(png, mimeType: 'image/png', name: '$name.png'),
          ],
          fileNameOverrides: ['$name.png'],
          text: text,
        ),
      );
}
