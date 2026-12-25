import 'package:finance_tracker/models/transaction_date_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('current day filter includes only dates on the selected local day', () {
    final filter = TransactionDateFilter.currentDay(
      DateTime(2026, 4, 2, 15, 30),
    );

    expect(filter.includes(DateTime(2026, 4, 2, 0, 1)), isTrue);
    expect(filter.includes(DateTime(2026, 4, 1, 23, 59)), isFalse);
    expect(filter.includes(DateTime(2026, 4, 3)), isFalse);
    expect(filter.label(DateTime(2026, 4, 2)), 'Today');
  });

  test('week, month, and year filters use inclusive period boundaries', () {
    final week = TransactionDateFilter.forPeriod(
      TransactionPeriod.week,
      DateTime(2026, 1, 1),
    );
    final month = TransactionDateFilter.forPeriod(
      TransactionPeriod.month,
      DateTime(2026, 2, 15),
    );
    final year = TransactionDateFilter.forPeriod(
      TransactionPeriod.year,
      DateTime(2026, 7, 1),
    );

    expect(week.anchor, DateTime(2025, 12, 29));
    expect(week.includes(DateTime(2026, 1, 4, 23, 59)), isTrue);
    expect(week.includes(DateTime(2026, 1, 5)), isFalse);
    expect(month.includes(DateTime(2026, 2, 1)), isTrue);
    expect(month.includes(DateTime(2026, 3, 1)), isFalse);
    expect(year.includes(DateTime(2026, 12, 31)), isTrue);
    expect(year.includes(DateTime(2027, 1, 1)), isFalse);
  });

  test('period navigation shifts across calendar boundaries', () {
    final filter = TransactionDateFilter.forPeriod(
      TransactionPeriod.month,
      DateTime(2026, 1, 31),
    ).shift(-1);

    expect(filter.anchor, DateTime(2025, 12, 1));
    expect(filter.shift(1).anchor, DateTime(2026, 1, 1));
  });
}
