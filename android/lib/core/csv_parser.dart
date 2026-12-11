import 'package:csv/csv.dart';

class CsvPreviewRow {
  const CsvPreviewRow({
    required this.rowNumber,
    required this.rollNumber,
    required this.fullName,
    this.error,
  });

  final int rowNumber;
  final String rollNumber;
  final String fullName;
  final String? error;

  bool get isValid => error == null;
}

class CsvParseResult {
  const CsvParseResult({
    required this.validRows,
    required this.invalidRows,
  });

  final List<CsvPreviewRow> validRows;
  final List<CsvPreviewRow> invalidRows;
}

/// Parses CSV content expecting `roll_number,full_name` and flags
/// malformed rows, in-file duplicates, and existing roster roll numbers.
CsvParseResult parseRosterCsv({
  required String rawCsv,
  required Set<String> existingNormalizedRolls,
}) {
  final rows = const CsvDecoder().convert(rawCsv.trim());
  final seenInFile = <String>{};
  final valid = <CsvPreviewRow>[];
  final invalid = <CsvPreviewRow>[];

  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    final rowNum = i + 1;

    if (row.isEmpty || row.every((cell) => cell.toString().trim().isEmpty)) {
      continue;
    }

    if (row.length < 2) {
      invalid.add(CsvPreviewRow(
        rowNumber: rowNum,
        rollNumber: row.isNotEmpty ? row[0].toString().trim() : '',
        fullName: '',
        error: 'Malformed row',
      ));
      continue;
    }

    final roll = row[0].toString().trim();
    final name = row[1].toString().trim();

    if (i == 0 &&
        (roll.toLowerCase() == 'roll_number' ||
            roll.toLowerCase() == 'roll no')) {
      continue;
    }

    if (roll.isEmpty || name.isEmpty) {
      invalid.add(CsvPreviewRow(
        rowNumber: rowNum,
        rollNumber: roll,
        fullName: name,
        error: 'Missing roll number or name',
      ));
      continue;
    }

    final norm = roll.toLowerCase();
    if (existingNormalizedRolls.contains(norm) || seenInFile.contains(norm)) {
      invalid.add(CsvPreviewRow(
        rowNumber: rowNum,
        rollNumber: roll,
        fullName: name,
        error: 'Duplicate roll number',
      ));
      continue;
    }

    seenInFile.add(norm);
    valid.add(CsvPreviewRow(
      rowNumber: rowNum,
      rollNumber: roll,
      fullName: name,
    ));
  }

  return CsvParseResult(validRows: valid, invalidRows: invalid);
}
