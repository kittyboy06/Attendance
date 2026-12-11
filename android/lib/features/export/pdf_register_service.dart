import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/models.dart';

class PdfRegisterService {
  static Future<void> shareDailyRegister({
    required ClassInfo classInfo,
    required AttendanceSessionModel session,
    required List<StudentModel> students,
    required Map<String, AttendanceStatus> statuses,
  }) async {
    final doc = pw.Document();
    final exportedAt =
        DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now().toUtc());

    var presentCount = 0;
    var absentCount = 0;
    var odCount = 0;

    if (session.held) {
      for (final s in students) {
        final st = statuses[s.id] ?? AttendanceStatus.absent;
        switch (st) {
          case AttendanceStatus.present:
            presentCount++;
            break;
          case AttendanceStatus.absent:
            absentCount++;
            break;
          case AttendanceStatus.od:
            odCount++;
            break;
        }
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '${classInfo.name} — Daily Attendance Register',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Date: ${session.sessionDate} (${session.sessionSlot.label})   |   Academic Start: ${classInfo.academicStartDate}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ],
              ),
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey500),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  session.held ? 'HELD' : 'NOT HELD (CANCELED)',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          if (!session.held)
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border.all(color: PdfColors.grey400),
              ),
              child: pw.Text(
                'This session was marked as NOT HELD. No absences are recorded and this slot is excluded from percentage calculations.',
                style: const pw.TextStyle(fontSize: 10),
              ),
            )
          else ...[
            pw.Text(
              'Roster: ${students.length}   |   Present: $presentCount   |   Absent: $absentCount   |   OD: $odCount',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF2563EB),
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              headers: const ['Roll Number', 'Student Name', 'Status'],
              data: students.map((s) {
                final st = statuses[s.id] ?? AttendanceStatus.absent;
                return [s.rollNumber, s.fullName, st.label];
              }).toList(),
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Text(
            'Exported: $exportedAt UTC',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );

    final bytes = await doc.save();
    final safeName = classInfo.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    await Printing.sharePdf(
      bytes: bytes,
      filename:
          'Attendance_${safeName}_${session.sessionDate}_${session.sessionSlot.dbValue}.pdf',
    );
  }
}
