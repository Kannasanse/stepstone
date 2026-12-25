// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/dashboard_range.dart';

class DashboardRangePicker extends StatefulWidget {
  const DashboardRangePicker({
    required this.initialRange,
    required this.transactionDates,
    required this.now,
    super.key,
  });

  final DashboardRange initialRange;
  final List<DateTime> transactionDates;
  final DateTime now;

  @override
  State<DashboardRangePicker> createState() => _DashboardRangePickerState();
}

class _DashboardRangePickerState extends State<DashboardRangePicker> {
  late DashboardRangeType _type;
  late DateTime _month;
  late DateTime _week;

  List<DateTime> get _months =>
      DashboardRange.availableMonths(widget.transactionDates, widget.now);

  List<DateTime> get _weeks =>
      DashboardRange.availableWeeks(widget.transactionDates, widget.now);

  @override
  void initState() {
    super.initState();
    _type = widget.initialRange.type;
    _month = widget.initialRange.type == DashboardRangeType.monthly
        ? widget.initialRange.anchor!
        : DateTime(widget.now.year, widget.now.month);
    _week = widget.initialRange.type == DashboardRangeType.weekly
        ? widget.initialRange.anchor!
        : DashboardRange.weekStart(widget.now);
    if (!_months.contains(_month)) {
      _month = DateTime(widget.now.year, widget.now.month);
    }
    if (!_weeks.contains(_week)) {
      _week = DashboardRange.weekStart(widget.now);
    }
  }

  String _weekLabel(DateTime start) {
    final end = start.add(const Duration(days: 6));
    final isCurrent = start == DashboardRange.weekStart(widget.now);
    return '${DateFormat('d MMM yyyy').format(start)} - '
        '${DateFormat('d MMM yyyy').format(end)}'
        '${isCurrent ? ' (Current week)' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dashboard time range',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final entry in const [
                  (DashboardRangeType.overall, 'Overall'),
                  (DashboardRangeType.monthly, 'Monthly'),
                  (DashboardRangeType.weekly, 'Weekly'),
                  (DashboardRangeType.today, 'Today'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2),
                    selected: _type == entry.$1,
                    onSelected: (_) => setState(() => _type = entry.$1),
                  ),
              ],
            ),
            if (_type == DashboardRangeType.monthly) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<DateTime>(
                key: const ValueKey('dashboard-month'),
                initialValue: _month,
                decoration: const InputDecoration(labelText: 'Calendar month'),
                items: [
                  for (final month in _months)
                    DropdownMenuItem(
                      value: month,
                      child: Text(
                        '${DateFormat('MMMM yyyy').format(month)}'
                        '${month.year == widget.now.year && month.month == widget.now.month ? ' (Current month)' : ''}',
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _month = value);
                },
              ),
            ],
            if (_type == DashboardRangeType.weekly) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<DateTime>(
                key: const ValueKey('dashboard-week'),
                initialValue: _week,
                decoration: const InputDecoration(labelText: 'Week'),
                items: [
                  for (final week in _weeks)
                    DropdownMenuItem(
                      value: week,
                      child: Text(_weekLabel(week)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _week = value);
                },
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final range = switch (_type) {
                    DashboardRangeType.overall =>
                      const DashboardRange.overall(),
                    DashboardRangeType.monthly =>
                      DashboardRange.monthly(_month),
                    DashboardRangeType.weekly => DashboardRange.weekly(_week),
                    DashboardRangeType.today => const DashboardRange.today(),
                  };
                  Navigator.of(context).pop(range);
                },
                child: const Text('Apply range'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
