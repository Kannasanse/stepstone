import 'package:intl/intl.dart';

enum DashboardRangeType { overall, monthly, weekly, today }

class DashboardRange {
  const DashboardRange._(this.type, this.anchor);

  const DashboardRange.overall() : this._(DashboardRangeType.overall, null);

  const DashboardRange.today() : this._(DashboardRangeType.today, null);

  factory DashboardRange.monthly(DateTime date) => DashboardRange._(
        DashboardRangeType.monthly,
        DateTime(date.year, date.month),
      );

  factory DashboardRange.weekly(DateTime date) => DashboardRange._(
        DashboardRangeType.weekly,
        weekStart(date),
      );

  final DashboardRangeType type;
  final DateTime? anchor;

  bool includes(DateTime date, {required DateTime today}) {
    final day = DateTime(date.year, date.month, date.day);
    switch (type) {
      case DashboardRangeType.overall:
        return true;
      case DashboardRangeType.monthly:
        final start = anchor!;
        return !day.isBefore(start) &&
            day.isBefore(DateTime(start.year, start.month + 1));
      case DashboardRangeType.weekly:
        final start = anchor!;
        return !day.isBefore(start) &&
            day.isBefore(start.add(const Duration(days: 7)));
      case DashboardRangeType.today:
        return day == DateTime(today.year, today.month, today.day);
    }
  }

  String label() {
    switch (type) {
      case DashboardRangeType.overall:
        return 'Overall';
      case DashboardRangeType.monthly:
        return DateFormat('MMMM yyyy').format(anchor!);
      case DashboardRangeType.weekly:
        final start = anchor!;
        final end = start.add(const Duration(days: 6));
        return '${DateFormat('d MMM').format(start)} - '
            '${DateFormat('d MMM yyyy').format(end)}';
      case DashboardRangeType.today:
        return 'Today';
    }
  }

  static List<DateTime> availableMonths(
    Iterable<DateTime> dates,
    DateTime now,
  ) {
    final months = {
      DateTime(now.year, now.month),
      for (final date in dates) DateTime(date.year, date.month),
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    return months;
  }

  static List<DateTime> availableWeeks(
    Iterable<DateTime> dates,
    DateTime now,
  ) {
    final weeks = {
      weekStart(now),
      for (final date in dates) weekStart(date),
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    return weeks;
  }

  static DateTime weekStart(DateTime date) => DateTime(
      date.year, date.month, date.day - date.weekday + DateTime.monday);
}
