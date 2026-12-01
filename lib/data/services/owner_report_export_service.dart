import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../domain/models/gym_member.dart';
import '../../domain/models/gym_tenant.dart';

/// Generates & shares/saves CSV spreadsheets and printable A4 PDF reports
/// for a gym's Members Directory and Collection Summary.
class OwnerReportExportService {
  OwnerReportExportService._();

  static String buildCsvContent({
    required GymTenant gym,
    required List<GymMember> members,
    String filterLabel = 'All',
  }) {
    final buf = StringBuffer();
    buf.writeln(
      [
        'Member Name',
        'Gender',
        'Phone',
        'Plan',
        'Status',
        'Days Left',
        'Fee Paid (INR)',
        'Pending Due (INR)',
        'Payment Mode',
        'Paid Date',
        'Expiry Date',
        'PT Trainer',
        'Added By',
      ].map(_csvCell).join(','),
    );

    var totalPaid = 0;
    var totalDue = 0;
    var activeCount = 0;

    for (final m in members) {
      final live = m.withLiveDaysLeft();
      if (!live.isExpired) activeCount++;
      totalPaid += live.feePaid;
      totalDue += live.dueAmount;

      final status = live.isExpired
          ? 'Expired'
          : live.isExpiringSoon
              ? 'Expiring Soon'
              : 'Active';

      buf.writeln(
        [
          live.name,
          live.genderLabel.isEmpty ? '-' : live.genderLabel,
          live.phone,
          live.planTitle,
          status,
          '${live.daysLeft}',
          '${live.feePaid}',
          '${live.dueAmount}',
          live.paymentMode,
          live.joinedDate,
          live.expiryDate,
          live.isPtClient ? (live.assignedTrainer ?? 'Unassigned') : 'Regular',
          live.addedByTrainer,
        ].map(_csvCell).join(','),
      );
    }

    buf.writeln();
    buf.writeln(
      [
        'SUMMARY (${gym.name} - $filterLabel)',
        '',
        'Total Shown: ${members.length}',
        'Active: $activeCount',
        '',
        '',
        '$totalPaid',
        '$totalDue',
        '',
        'Generated ${GymMember.formatDateTimeLabel(DateTime.now())}',
        '',
        '',
        '',
      ].map(_csvCell).join(','),
    );

    return buf.toString();
  }

  static Future<List<int>> buildPdfBytes({
    required GymTenant gym,
    required List<GymMember> members,
    String filterLabel = 'All',
  }) async {
    final doc = pw.Document();
    final nowLabel = GymMember.formatDateTimeLabel(DateTime.now());
    final liveMembers = members.map((m) => m.withLiveDaysLeft()).toList();
    final activeCount = liveMembers.where((m) => !m.isExpired).length;
    final totalPaid = liveMembers.fold<int>(0, (s, m) => s + m.feePaid);
    final totalDue = liveMembers.fold<int>(0, (s, m) => s + m.dueAmount);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    gym.name.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (gym.area.trim().isNotEmpty)
                    pw.Text(
                      gym.area,
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey700,
                      ),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'MEMBERS & COLLECTIONS REPORT ($filterLabel)',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Generated: $nowLabel',
                    style: const pw.TextStyle(
                      fontSize: 9.5,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            decoration: pw.BoxDecoration(
              color: PdfColors.amber50,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              border: pw.Border.all(color: PdfColors.amber300),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _pdfMetric('Members Listed', '${liveMembers.length}'),
                _pdfMetric('Active Members', '$activeCount'),
                _pdfMetric('Total Fee Paid', 'INR $totalPaid'),
                _pdfMetric('Total Pending Dues', 'INR $totalDue'),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.blueGrey900,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 5,
              vertical: 4,
            ),
            headers: const [
              'Name',
              'Gender',
              'Phone',
              'Plan',
              'Days Left',
              'Paid (INR)',
              'Due (INR)',
              'Mode',
              'Paid Date',
              'Expiry',
              'PT Coach',
            ],
            data: liveMembers.map((m) {
              return [
                _pdfSafe(m.name),
                _pdfSafe(m.genderLabel.isEmpty ? '-' : m.genderLabel),
                _pdfSafe(m.phone),
                _pdfSafe(m.planTitle),
                m.isExpired ? 'Expired' : '${m.daysLeft}d',
                '${m.feePaid}',
                '${m.dueAmount}',
                _pdfSafe(m.paymentMode),
                _pdfSafe(m.joinedDate),
                _pdfSafe(m.expiryDate),
                _pdfSafe(
                  m.isPtClient ? (m.assignedTrainer ?? '-') : 'Regular',
                ),
              ];
            }).toList(),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<String> exportCsv({
    required GymTenant gym,
    required List<GymMember> members,
    String filterLabel = 'All',
    bool shareSheet = true,
  }) async {
    final csv = buildCsvContent(
      gym: gym,
      members: members,
      filterLabel: filterLabel,
    );
    final slug = _slugify(gym.name);
    final fileName =
        '${slug}_members_${DateTime.now().millisecondsSinceEpoch}.csv';
    final bytes = utf8.encode(csv);
    final path = await _writeExportFile(bytes, fileName);
    if (shareSheet) {
      await Share.shareXFiles(
        [XFile(path, mimeType: 'text/csv')],
        subject: '${gym.name} • Members & Collections CSV',
      );
    }
    return path;
  }

  static Future<String> exportPdf({
    required GymTenant gym,
    required List<GymMember> members,
    String filterLabel = 'All',
    bool shareSheet = true,
  }) async {
    final bytes = await buildPdfBytes(
      gym: gym,
      members: members,
      filterLabel: filterLabel,
    );
    final slug = _slugify(gym.name);
    final fileName =
        '${slug}_report_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final path = await _writeExportFile(bytes, fileName);
    if (shareSheet) {
      await Share.shareXFiles(
        [XFile(path, mimeType: 'application/pdf')],
        subject: '${gym.name} • Members & Collections PDF',
      );
    }
    return path;
  }

  static Future<String> _writeExportFile(
    List<int> bytes,
    String fileName,
  ) async {
    if (Platform.isAndroid) {
      final downloads = Directory('/storage/emulated/0/Download');
      try {
        if (await downloads.exists()) {
          final file = File('${downloads.path}/$fileName');
          await file.writeAsBytes(bytes);
          return file.path;
        }
      } catch (_) {}
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  static String _slugify(String raw) {
    final s = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return s.isEmpty ? 'smartgym' : s;
  }

  static String _pdfSafe(String value) {
    return value
        .replaceAll('₹', 'Rs.')
        .replaceAll('•', '-')
        .replaceAll('–', '-')
        .replaceAll('—', '-');
  }

  static String _csvCell(String value) {
    final escaped = value.replaceAll('"', '""');
    if (escaped.contains(',') ||
        escaped.contains('"') ||
        escaped.contains('\n')) {
      return '"$escaped"';
    }
    return escaped;
  }

  static pw.Widget _pdfMetric(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }
}
