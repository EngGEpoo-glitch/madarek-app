import 'dart:convert';
import 'dart:typed_data';

/// A minimal real .xlsx writer: an uncompressed (stored) ZIP of the four
/// XML parts Excel needs, with inline strings.
///
/// Why hand-rolled: the export is one flat table of text. Pulling in a
/// spreadsheet package (and its archive/xml tree) for that would grow the
/// APK the performance work just shrank, and the format subset used here —
/// stored entries, inlineStr cells — is small, stable, and testable.
Uint8List buildXlsx({
  required String sheetName,
  required List<List<String>> rows,
}) {
  final sheet = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetData>',
    );
  for (var r = 0; r < rows.length; r++) {
    sheet.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      sheet.write(
        '<c r="${_columnName(c)}${r + 1}" t="inlineStr">'
        '<is><t xml:space="preserve">${_xmlEscape(rows[r][c])}</t></is></c>',
      );
    }
    sheet.write('</row>');
  }
  sheet.write('</sheetData></worksheet>');

  final safeSheetName = _xmlEscape(
    sheetName.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim().isEmpty
        ? 'Sheet1'
        : sheetName.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim(),
  );
  // Excel caps sheet names at 31 characters.
  final cappedSheetName = safeSheetName.length > 31
      ? safeSheetName.substring(0, 31)
      : safeSheetName;

  return _storedZip({
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="$cappedSheetName" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '</Relationships>',
    'xl/worksheets/sheet1.xml': sheet.toString(),
  });
}

String _columnName(int index) {
  var name = '';
  var value = index;
  do {
    name = String.fromCharCode(0x41 + value % 26) + name;
    value = value ~/ 26 - 1;
  } while (value >= 0);
  return name;
}

String _xmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Control characters are illegal in XML 1.0 even escaped; drop them.
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

/// ZIP with stored (method 0) entries: local headers, central directory,
/// end record. No compression — a student table is small, and stored
/// entries keep this writer dependency-free.
Uint8List _storedZip(Map<String, String> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  var offset = 0;

  void u16(BytesBuilder b, int v) => b
    ..addByte(v & 0xFF)
    ..addByte((v >> 8) & 0xFF);
  void u32(BytesBuilder b, int v) => b
    ..addByte(v & 0xFF)
    ..addByte((v >> 8) & 0xFF)
    ..addByte((v >> 16) & 0xFF)
    ..addByte((v >> 24) & 0xFF);

  for (final entry in files.entries) {
    final name = utf8.encode(entry.key);
    final data = utf8.encode(entry.value);
    final crc = _crc32(data);

    u32(out, 0x04034B50); // local file header
    u16(out, 20); // version needed
    u16(out, 0x0800); // UTF-8 file names
    u16(out, 0); // stored
    u16(out, 0); // mod time
    u16(out, 0x21); // mod date: 1980-01-01
    u32(out, crc);
    u32(out, data.length);
    u32(out, data.length);
    u16(out, name.length);
    u16(out, 0); // extra
    out
      ..add(name)
      ..add(data);

    u32(central, 0x02014B50); // central directory header
    u16(central, 20); // version made by
    u16(central, 20); // version needed
    u16(central, 0x0800);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0x21);
    u32(central, crc);
    u32(central, data.length);
    u32(central, data.length);
    u16(central, name.length);
    u16(central, 0); // extra
    u16(central, 0); // comment
    u16(central, 0); // disk
    u16(central, 0); // internal attrs
    u32(central, 0); // external attrs
    u32(central, offset);
    central.add(name);

    offset += 30 + name.length + data.length;
  }

  final centralBytes = central.toBytes();
  out.add(centralBytes);
  u32(out, 0x06054B50); // end of central directory
  u16(out, 0);
  u16(out, 0);
  u16(out, files.length);
  u16(out, files.length);
  u32(out, centralBytes.length);
  u32(out, offset);
  u16(out, 0); // comment length
  return out.toBytes();
}

final _crcTable = () {
  final table = List<int>.filled(256, 0);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[n] = c;
  }
  return table;
}();

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
