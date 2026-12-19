import 'package:finance_tracker/models/dashboard_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 6, 18, 12);

  test('monthly range includes the whole selected calendar month', () {
    final range = DashboardRange.monthly(DateTime(2026, 5, 20));

    expect(range.includes(DateTime(2026, 5, 1), today: today), isTrue);
    expect(range.includes(DateTime(2026, 5, 31, 23), today: today), isTrue);
    expect(range.includes(DateTime(2026, 4, 30), today: today), isFalse);
    expect(range.includes(DateTime(2026, 6, 1), today: today), isFalse);
  });

  test('weekly range uses Monday through Sunday', () {
    final range = DashboardRange.weekly(DateTime(2026, 6, 18));

    expect(range.anchor, DateTime(2026, 6, 15));
    expect(range.includes(DateTime(2026, 6, 15), today: today), isTrue);
    expect(range.includes(DateTime(2026, 6, 21, 23), today: today), isTrue);
    expect(range.includes(DateTime(2026, 6, 22), today: today), isFalse);
  });

  test('today range compares calendar days, not time of day', () {
    const range = DashboardRange.today();

    expect(range.includes(DateTime(2026, 6, 18), today: today), isTrue);
    expect(range.includes(DateTime(2026, 6, 17, 23), today: today), isFalse);
  });

  test('available periods include the current month and week', () {
    final dates = [
      DateTime(2026, 4, 30),
      DateTime(2026, 5, 10),
      DateTime(2026, 5, 21),
    ];

    expect(
      DashboardRange.availableMonths(dates, today),
      [DateTime(2026, 6), DateTime(2026, 5), DateTime(2026, 4)],
    );
    expect(
      DashboardRange.availableWeeks(dates, today),
      [
        DateTime(2026, 6, 15),
        DateTime(2026, 5, 18),
        DateTime(2026, 5, 4),
        DateTime(2026, 4, 27),
      ],
    );
  });
}
