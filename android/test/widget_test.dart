import 'package:attendance_cr/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AttendanceCrApp renders missing config prompt when unconfigured',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AttendanceCrApp());
    expect(find.textContaining('Missing Supabase configuration'), findsOneWidget);
  });
}
