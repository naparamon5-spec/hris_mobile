import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/leave_rules.dart';

void main() {
  DateTime d(int y, int m, int day, [int h = 8]) => DateTime(y, m, day, h);
  test('Friday to Monday is blocked (weekend in between)', () {
    expect(leaveRangeProblem(d(2026, 12, 11), d(2026, 12, 14, 18))?.title,
        'Weekend in between');
  });
  test('weekdays only, one day, and weekend only are allowed', () {
    expect(leaveRangeProblem(d(2026, 12, 8), d(2026, 12, 11, 18)), isNull);
    expect(leaveRangeProblem(d(2026, 12, 11), d(2026, 12, 11, 18)), isNull);
    expect(leaveRangeProblem(d(2026, 12, 12), d(2026, 12, 13, 18)), isNull);
  });
  test('crossing a cut-off is allowed for now', () {
    expect(leaveRangeProblem(d(2026, 12, 14), d(2026, 12, 15, 18)), isNull);
    expect(leaveRangeProblem(d(2026, 12, 15), d(2026, 12, 16, 18)), isNull);
  });
}
