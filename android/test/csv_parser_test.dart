import 'package:attendance_cr/core/csv_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseRosterCsv flags duplicates, existing rolls, and malformed rows', () {
    const csv = '''
roll_number,full_name
24CS049,Kavya Reddy
24CS014,Ananya Krishnan
24CS049,Duplicate In File
MalformedOnlyRoll
,Missing Roll
''';

    final res = parseRosterCsv(
      rawCsv: csv,
      existingNormalizedRolls: {'24cs014'},
    );

    expect(res.validRows.length, 1);
    expect(res.validRows.first.rollNumber, '24CS049');
    expect(res.validRows.first.fullName, 'Kavya Reddy');

    expect(res.invalidRows.length, 4);
    expect(res.invalidRows[0].error, 'Duplicate roll number');
    expect(res.invalidRows[1].error, 'Duplicate roll number');
    expect(res.invalidRows[2].error, 'Malformed row');
    expect(res.invalidRows[3].error, 'Missing roll number or name');
  });
}
