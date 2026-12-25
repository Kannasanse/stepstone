import 'package:intl/intl.dart';

enum TransactionPeriod { day, week, month, year }

class TransactionDateFilter {
  TransactionDateFilter.forPeriod(TransactionPeriod period, DateTime date)
      : period = period,
        anchor = _periodStart(period, date);

  TransactionDateFilter.currentDay(DateTime now)
      : this.forPeriod(TransactionPeriod.day, now);

  final TransactionPeriod period;
  final DateTime anchor;

  DateTime get end => switch (period) {
        TransactionPeriod.day =>
          DateTime(anchor.year, anchor.month, anchor.day + 1),
        TransactionPeriod.week =>
          DateTime(anchor.year, anchor.month, anchor.day + 7),
        TransactionPeriod.month => DateTime(anchor.year, anchor.month + 1),
        TransactionPeriod.year => DateTime(anchor.year + 1),
      };

  bool includes(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(anchor) && day.isBefore(end);
  }

  TransactionDateFilter withPeriod(TransactionPeriod value, DateTime now) =>
      TransactionDateFilter.forPeriod(value, now);

  TransactionDateFilter shift(int amount) {
    final date = switch (period) {
      TransactionPeriod.day =>
        DateTime(anchor.year, anchor.month, anchor.day + amount),
      TransactionPeriod.week =>
        DateTime(anchor.year, anchor.month, anchor.day + amount * 7),
      TransactionPeriod.month => DateTime(anchor.year, anchor.month + amount),
      TransactionPeriod.year => DateTime(anchor.year + amount),
    };
    return TransactionDateFilter.forPeriod(period, date);
  }

  String label(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final thisWeek = _periodStart(TransactionPeriod.week, now);
    final thisMonth = DateTime(now.year, now.month);
    switch (period) {
      case TransactionPeriod.day:
        return anchor == today
            ? 'Today'
            : DateFormat('d MMM yyyy').format(anchor);
      case TransactionPeriod.week:
        if (anchor == thisWeek) return 'This week';
        final lastDay = end.subtract(const Duration(days: 1));
        return '${DateFormat('d MMM').format(anchor)} - '
            '${DateFormat('d MMM yyyy').format(lastDay)}';
      case TransactionPeriod.month:
        if (anchor == thisMonth) return 'This month';
        return DateFormat('MMMM yyyy').format(anchor);
      case TransactionPeriod.year:
        return anchor.year == now.year ? 'This year' : '${anchor.year}';
    }
  }

  static DateTime _periodStart(TransactionPeriod period, DateTime date) =>
      switch (period) {
        TransactionPeriod.day => DateTime(date.year, date.month, date.day),
        TransactionPeriod.week => DateTime(
            date.year,
            date.month,
            date.day - date.weekday + DateTime.monday,
          ),
        TransactionPeriod.month => DateTime(date.year, date.month),
        TransactionPeriod.year => DateTime(date.year),
      };
}
