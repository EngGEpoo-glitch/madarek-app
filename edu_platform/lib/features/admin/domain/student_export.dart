import 'dart:convert';
import 'dart:typed_data';

import 'models/admin_teacher_students.dart';
import 'xlsx_writer.dart';

/// Student export for the admin only: Excel (.xlsx), contacts CSV, and
/// vCard. The files are built on the admin's device from rows the admin
/// already read and handed to the system share sheet — nothing is uploaded
/// anywhere by the app.
///
/// No activation code and no quiz/grade data ever enters an export: the
/// code is the student's sign-in secret, and scores belong to the teacher.

/// One exportable student with the teacher's name resolved, so a whole-
/// platform export still says whose student each row is.
class ExportStudent {
  const ExportStudent({required this.row, required this.teacherName});

  final AdminStudentRow row;
  final String teacherName;
}

String _date(DateTime? value) {
  if (value == null) return '';
  final y = value.year.toString().padLeft(4, '0');
  final m = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String _statusLabel(String status) => switch (status) {
  'active' => 'نشط',
  'archived' => 'مؤرشف',
  _ => status,
};

const studentExportHeaders = [
  'اسم الطالب',
  'المدرس',
  'الصف',
  'رقم ولي الأمر',
  'البريد الإلكتروني',
  'الحالة',
  'تاريخ انتهاء الكود',
];

List<String> _studentCells(ExportStudent student) => [
  student.row.name,
  student.teacherName,
  '${student.row.grade}',
  student.row.parentPhone,
  student.row.recoveryEmail,
  _statusLabel(student.row.status),
  _date(student.row.subscriptionEndsAt),
];

/// A real Excel workbook of the students table.
Uint8List buildStudentsXlsx(List<ExportStudent> students) => buildXlsx(
  sheetName: 'الطلاب',
  rows: [studentExportHeaders, ...students.map(_studentCells)],
);

String _csvCell(String value) {
  // A leading =, +, - or @ would make Excel run the cell as a formula;
  // student names and phones are data, never formulas.
  final safe = value.isNotEmpty && '=+-@\t\r'.contains(value[0])
      ? "'$value"
      : value;
  if (safe.contains(',') ||
      safe.contains('"') ||
      safe.contains('\n') ||
      safe.contains('\r')) {
    return '"${safe.replaceAll('"', '""')}"';
  }
  return safe;
}

String _csv(List<List<String>> rows) =>
    rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');

/// The students table as CSV Excel opens correctly: UTF-8 BOM so Arabic
/// headers survive, CRLF rows.
Uint8List buildStudentsCsv(List<ExportStudent> students) => Uint8List.fromList([
  0xEF,
  0xBB,
  0xBF,
  ...utf8.encode(_csv([studentExportHeaders, ...students.map(_studentCells)])),
]);

/// Contacts CSV in the shape Google Contacts imports: the parent phone is
/// the contact number, labelled with the student and teacher in the name
/// and notes so the admin knows whose number it is.
Uint8List buildContactsCsv(List<ExportStudent> students) {
  final rows = <List<String>>[
    ['Name', 'Phone 1 - Type', 'Phone 1 - Value', 'E-mail 1 - Value', 'Notes'],
    for (final student in students)
      if (student.row.parentPhone.trim().isNotEmpty)
        [
          '${student.row.name} (ولي أمر)',
          'Mobile',
          student.row.parentPhone.trim(),
          student.row.recoveryEmail,
          'طالب عند ${student.teacherName} — الصف ${student.row.grade}'
              '${student.row.subscriptionEndsAt == null ? '' : ' — انتهاء الكود ${_date(student.row.subscriptionEndsAt)}'}',
        ],
  ];
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(_csv(rows))]);
}

String _vcardEscape(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll('\n', '\\n')
    .replaceAll(',', '\\,')
    .replaceAll(';', '\\;');

/// vCard 3.0 contacts, one card per student (parent phone), importable by
/// Android/iPhone contacts.
Uint8List buildStudentsVCard(List<ExportStudent> students) {
  final buffer = StringBuffer();
  for (final student in students) {
    final phone = student.row.parentPhone.trim();
    if (phone.isEmpty) continue;
    buffer
      ..write('BEGIN:VCARD\r\n')
      ..write('VERSION:3.0\r\n')
      ..write('FN:${_vcardEscape('${student.row.name} (ولي أمر)')}\r\n')
      ..write('TEL;TYPE=CELL:${_vcardEscape(phone)}\r\n');
    if (student.row.recoveryEmail.trim().isNotEmpty) {
      buffer.write(
        'EMAIL:${_vcardEscape(student.row.recoveryEmail.trim())}\r\n',
      );
    }
    buffer
      ..write(
        'NOTE:${_vcardEscape('طالب عند ${student.teacherName} — الصف ${student.row.grade}')}\r\n',
      )
      ..write('END:VCARD\r\n');
  }
  return Uint8List.fromList(utf8.encode(buffer.toString()));
}

/// The three files the admin can share, named for the share sheet.
enum StudentExportKind {
  excel(
    'Excel',
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  ),
  contactsCsv('جهات اتصال CSV', 'csv', 'text/csv'),
  vCard('جهات اتصال vCard', 'vcf', 'text/vcard');

  const StudentExportKind(this.label, this.extension, this.mimeType);

  final String label;
  final String extension;
  final String mimeType;

  Uint8List build(List<ExportStudent> students) => switch (this) {
    StudentExportKind.excel => buildStudentsXlsx(students),
    StudentExportKind.contactsCsv => buildContactsCsv(students),
    StudentExportKind.vCard => buildStudentsVCard(students),
  };

  String fileName(DateTime now) => 'borhan-students-${_date(now)}.$extension';
}
