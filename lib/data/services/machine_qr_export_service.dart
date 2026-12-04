import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../../domain/models/machine_guide.dart';

/// Generates printable single-machine QR stickers and multi-page A4 cut-out
/// sticker sheets (6 stickers per page) for gym equipment.
class MachineQrExportService {
  const MachineQrExportService._();

  static String _asciiSafe(String raw) => raw
      .replaceAll('•', '|')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('₹', 'Rs.')
      .replaceAll(RegExp(r'[^\x20-\x7E]'), '')
      .trim();

  static String _slug(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'machine' : cleaned;
  }

  /// Builds a clean single-machine printable PDF sticker.
  static Future<Uint8List> buildSingleStickerPdf({
    required String gymName,
    required String gymId,
    required MachineGuide guide,
  }) async {
    final doc = pw.Document();
    final safeGym = _asciiSafe(gymName).toUpperCase();
    final safeName = _asciiSafe(guide.name);
    final safeMuscle = _asciiSafe(guide.muscle);
    final safeCode = _asciiSafe(guide.code);
    final safeTip = _asciiSafe(guide.mistakeTip);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Center(
          child: pw.Container(
            width: 340,
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              borderRadius: pw.BorderRadius.circular(16),
              border: pw.Border.all(color: PdfColors.grey800, width: 2),
            ),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                if (safeGym.isNotEmpty)
                  pw.Text(
                    safeGym,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.amber800,
                    ),
                  ),
                pw.SizedBox(height: 6),
                pw.Text(
                  safeName,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (safeMuscle.isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    safeMuscle,
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(
                      fontSize: 11,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
                pw.SizedBox(height: 16),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: guide.qrPayloadForGym(gymId),
                  width: 210,
                  height: 210,
                ),
                pw.SizedBox(height: 12),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.amber50,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: PdfColors.amber700),
                  ),
                  child: pw.Text(
                    safeCode,
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.amber900,
                    ),
                  ),
                ),
                if (safeTip.isNotEmpty) ...[
                  pw.SizedBox(height: 12),
                  pw.Text(
                    'Tip: $safeTip',
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(
                      fontSize: 10.5,
                      color: PdfColors.grey800,
                    ),
                  ),
                ],
                pw.SizedBox(height: 10),
                pw.Text(
                  'Scan in SmartGym App for Form Video & Posture Guide',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    fontSize: 9.5,
                    color: PdfColors.grey600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return doc.save();
  }

  /// Builds a multi-page A4 cut-out sheet PDF (2 columns x 3 rows = 6 stickers/page)
  /// so gyms can print all machine QR stickers at once and cut & paste them.
  static Future<Uint8List> buildAllStickersSheetPdf({
    required String gymName,
    required String gymId,
    required List<MachineGuide> guides,
  }) async {
    final doc = pw.Document();
    final safeGym = _asciiSafe(gymName).toUpperCase();
    const perPage = 6;

    for (var start = 0; start < guides.length; start += perPage) {
      final chunk = guides.skip(start).take(perPage).toList();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (_) {
            final rows = <pw.Widget>[];
            for (var r = 0; r < chunk.length; r += 2) {
              final left = chunk[r];
              final right = r + 1 < chunk.length ? chunk[r + 1] : null;
              rows.add(
                pw.Expanded(
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      pw.Expanded(
                        child: _buildStickerTile(
                          safeGym: safeGym,
                          gymId: gymId,
                          guide: left,
                        ),
                      ),
                      pw.SizedBox(width: 14),
                      pw.Expanded(
                        child: right != null
                            ? _buildStickerTile(
                                safeGym: safeGym,
                                gymId: gymId,
                                guide: right,
                              )
                            : pw.SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              );
              if (r + 2 < chunk.length) {
                rows.add(pw.SizedBox(height: 14));
              }
            }
            // Pad remaining grid slots on the last page so tiles stay uniform
            final rowCount = (chunk.length / 2).ceil();
            for (var pad = rowCount; pad < 3; pad++) {
              rows.add(pw.SizedBox(height: 14));
              rows.add(pw.Expanded(child: pw.SizedBox.shrink()));
            }
            return pw.Column(children: rows);
          },
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _buildStickerTile({
    required String safeGym,
    required String gymId,
    required MachineGuide guide,
  }) {
    final safeName = _asciiSafe(guide.name);
    final safeMuscle = _asciiSafe(guide.muscle);
    final safeCode = _asciiSafe(guide.code);
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        borderRadius: pw.BorderRadius.circular(12),
        border: pw.Border.all(color: PdfColors.grey600, width: 1.2),
      ),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          if (safeGym.isNotEmpty)
            pw.Text(
              safeGym,
              maxLines: 1,
              style: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.amber800,
              ),
            ),
          pw.SizedBox(height: 3),
          pw.Text(
            safeName,
            maxLines: 1,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          if (safeMuscle.isNotEmpty)
            pw.Text(
              safeMuscle,
              maxLines: 1,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 8.5,
                color: PdfColors.grey700,
              ),
            ),
          pw.SizedBox(height: 8),
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: guide.qrPayloadForGym(gymId),
            width: 118,
            height: 118,
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            '$safeCode  |  Scan for Form Video',
            maxLines: 1,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey800,
            ),
          ),
        ],
      ),
    );
  }

  static Future<String> savePdfToDownloads(
    Uint8List bytes, {
    required String prefix,
  }) async {
    final fileName =
        '${_slug(prefix)}_${DateTime.now().millisecondsSinceEpoch}.pdf';
    if (Platform.isAndroid) {
      final publicDownloads = Directory('/storage/emulated/0/Download');
      try {
        if (await publicDownloads.exists()) {
          final out = File('${publicDownloads.path}/$fileName');
          await out.writeAsBytes(bytes);
          return 'Downloads/$fileName';
        }
      } catch (_) {}
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final out = File('${extDir.path}/$fileName');
        await out.writeAsBytes(bytes);
        return out.path;
      }
    }
    final docsDir = await getApplicationDocumentsDirectory();
    final out = File('${docsDir.path}/$fileName');
    await out.writeAsBytes(bytes);
    return out.path;
  }

  static Future<void> sharePdf(
    Uint8List bytes, {
    required String prefix,
    required String subject,
    required String text,
  }) async {
    final dir = await getTemporaryDirectory();
    final fileName =
        '${_slug(prefix)}_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles(
      [XFile(file.path)],
      subject: subject,
      text: text,
    );
  }
}
