import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/finance_data.dart';
import 'category_icon_pack.dart';

class TransactionBreakdownChart extends StatefulWidget {
  const TransactionBreakdownChart({
    required this.transactions,
    required this.categories,
    required this.currency,
    required this.selectedCategoryIds,
    required this.onCategoryToggled,
    this.availableCategoryIds,
    this.dragHandle,
    super.key,
  });

  final List<FinanceTransaction> transactions;
  final List<FinanceCategory> categories;
  final String Function(double) currency;
  final Set<String> selectedCategoryIds;
  final ValueChanged<String> onCategoryToggled;
  final Set<String>? availableCategoryIds;
  final Widget? dragHandle;

  @override
  State<TransactionBreakdownChart> createState() =>
      _TransactionBreakdownChartState();
}

class _TransactionBreakdownChartState extends State<TransactionBreakdownChart> {
  String? _selectedSubcategory;

  @override
  Widget build(BuildContext context) {
    final categoriesById = {
      for (final category in widget.categories) category.id: category,
    };
    final categoryAmounts = <String, double>{};
    for (final transaction in widget.transactions) {
      categoryAmounts.update(
        transaction.categoryId,
        (amount) => amount + transaction.amount,
        ifAbsent: () => transaction.amount,
      );
    }

    final duplicateNames = <String>{};
    final nameCounts = <String, int>{};
    for (final category in widget.categories) {
      final normalized = category.name.toLowerCase();
      nameCounts.update(normalized, (count) => count + 1, ifAbsent: () => 1);
    }
    for (final entry in nameCounts.entries) {
      if (entry.value > 1) duplicateNames.add(entry.key);
    }

    final palette = _chartPalette(Theme.of(context).colorScheme);
    final categoryColors = {
      for (var index = 0; index < widget.categories.length; index++)
        widget.categories[index].id: _categoryColor(index),
    };
    final categoryEntries = categoryAmounts.entries
        .where(
          (entry) => entry.value > 0 && categoriesById.containsKey(entry.key),
        )
        .toList()
      ..sort((first, second) => second.value.compareTo(first.value));
    final categorySlices = [
      for (var index = 0; index < categoryEntries.length; index++)
        _BreakdownSlice(
          id: categoryEntries[index].key,
          label: _categoryLabel(
            categoriesById[categoryEntries[index].key]!,
            duplicateNames,
          ),
          amount: categoryEntries[index].value,
          iconKey: categoriesById[categoryEntries[index].key]!.iconKey,
          color: categoryColors[categoryEntries[index].key]!,
        ),
    ];
    final total = categorySlices.fold<double>(
      0,
      (sum, slice) => sum + slice.amount,
    );
    final subcategorySlices =
        _subcategorySlices(categoriesById, duplicateNames, palette);
    final subcategoryTotal = subcategorySlices.fold<double>(
      0,
      (sum, slice) => sum + slice.amount,
    );
    final selectedSubcategory =
        _findSlice(subcategorySlices, _selectedSubcategory);
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      key: const ValueKey('transaction-breakdown-chart'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Transactions by category',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              if (widget.dragHandle != null) widget.dragHandle!,
            ],
          ),
          const SizedBox(height: 12),
          _CategoryFilters(
            categories: widget.categories,
            availableCategoryIds:
                widget.availableCategoryIds ?? categoryAmounts.keys.toSet(),
            categoryColors: categoryColors,
            selectedCategoryIds: widget.selectedCategoryIds,
            onCategoryToggled: widget.onCategoryToggled,
          ),
          const SizedBox(height: 14),
          if (categorySlices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'Add transactions to see a category breakdown.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
            )
          else ...[
            const SizedBox(height: 14),
            Center(
              child: _InteractiveDoughnutChart(
                key: const ValueKey('category-doughnut-chart'),
                slices: categorySlices,
                selectedIndex: widget.selectedCategoryIds.length == 1
                    ? _indexOf(
                        categorySlices,
                        widget.selectedCategoryIds.single,
                      )
                    : null,
                total: total,
                selectedSlice: null,
                currency: widget.currency,
                onSliceSelected: (index) =>
                    widget.onCategoryToggled(categorySlices[index].id),
              ),
            ),
            if (subcategorySlices.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'Transactions by subcategory',
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: _InteractiveDoughnutChart(
                  key: const ValueKey('subcategory-doughnut-chart'),
                  slices: subcategorySlices,
                  selectedIndex: _indexOf(
                    subcategorySlices,
                    _selectedSubcategory,
                  ),
                  total: subcategoryTotal,
                  selectedSlice: selectedSubcategory,
                  currency: widget.currency,
                  onSliceSelected: (index) => setState(
                    () => _selectedSubcategory = subcategorySlices[index].id,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _SliceLegend(
                slices: subcategorySlices,
                selectedId: _selectedSubcategory,
                keyPrefix: 'subcategory-slice',
                onSelected: (slice) =>
                    setState(() => _selectedSubcategory = slice.id),
              ),
              if (selectedSubcategory != null) ...[
                const SizedBox(height: 12),
                _SelectionSummary(
                  key: const ValueKey('subcategory-selection-detail'),
                  label: selectedSubcategory.label,
                  amount: selectedSubcategory.amount,
                  percentage: selectedSubcategory.amount / subcategoryTotal,
                  currency: widget.currency,
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }

  List<_BreakdownSlice> _subcategorySlices(
    Map<String, FinanceCategory> categoriesById,
    Set<String> duplicateCategoryNames,
    List<Color> palette,
  ) {
    final amounts = <String, double>{};
    final subcategoryNames = <String, String>{};
    for (final transaction in widget.transactions) {
      final category = categoriesById[transaction.categoryId];
      if (category == null) continue;
      final id = '${category.id}::${transaction.subcategory}';
      amounts.update(
        id,
        (amount) => amount + transaction.amount,
        ifAbsent: () => transaction.amount,
      );
      subcategoryNames[id] = transaction.subcategory;
    }
    final entries = amounts.entries.toList()
      ..sort((first, second) => second.value.compareTo(first.value));
    final subcategoryCounts = <String, int>{};
    for (final subcategory in subcategoryNames.values.toSet()) {
      subcategoryCounts.update(
        subcategory,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final slices = <_BreakdownSlice>[];
    for (var index = 0; index < entries.length; index++) {
      final entry = entries[index];
      final separatorIndex = entry.key.indexOf('::');
      final categoryId = entry.key.substring(0, separatorIndex);
      final category = categoriesById[categoryId]!;
      final subcategory = subcategoryNames[entry.key]!;
      final categoryLabel = _categoryLabel(
        category,
        duplicateCategoryNames,
      );
      slices.add(
        _BreakdownSlice(
          id: entry.key,
          label: subcategoryCounts[subcategory]! > 1
              ? '$categoryLabel · $subcategory'
              : subcategory,
          amount: entry.value,
          iconKey: category.iconKeyForSubcategory(subcategory),
          color: palette[index % palette.length],
        ),
      );
    }
    return slices;
  }
}

String _categoryLabel(FinanceCategory category, Set<String> duplicateNames) =>
    duplicateNames.contains(category.name.toLowerCase())
        ? '${category.name} (${category.kind.label})'
        : category.name;

class _CategoryFilters extends StatelessWidget {
  const _CategoryFilters({
    required this.categories,
    required this.availableCategoryIds,
    required this.categoryColors,
    required this.selectedCategoryIds,
    required this.onCategoryToggled,
  });

  final List<FinanceCategory> categories;
  final Set<String> availableCategoryIds;
  final Map<String, Color> categoryColors;
  final Set<String> selectedCategoryIds;
  final ValueChanged<String> onCategoryToggled;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final category in categories) {
      final name = category.name.toLowerCase();
      counts.update(name, (count) => count + 1, ifAbsent: () => 1);
    }
    final duplicates = {
      for (final entry in counts.entries)
        if (entry.value > 1) entry.key,
    };
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final category in categories)
          if (availableCategoryIds.contains(category.id))
            FilterChip(
              key: ValueKey('category-filter-${category.id}'),
              selected: selectedCategoryIds.contains(category.id),
              showCheckmark: false,
              avatar: CircleAvatar(
                radius: 6,
                backgroundColor: categoryColors[category.id],
              ),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CategoryIconView(iconKey: category.iconKey, size: 16),
                  const SizedBox(width: 6),
                  Text(_categoryLabel(category, duplicates)),
                ],
              ),
              onSelected: (_) => onCategoryToggled(category.id),
            ),
      ],
    );
  }
}

_BreakdownSlice? _findSlice(List<_BreakdownSlice> slices, String? id) {
  for (final slice in slices) {
    if (slice.id == id) return slice;
  }
  return null;
}

int? _indexOf(List<_BreakdownSlice> slices, String? id) {
  for (var index = 0; index < slices.length; index++) {
    if (slices[index].id == id) return index;
  }
  return null;
}

List<Color> _chartPalette(ColorScheme colors) => [
      const Color(0xFF00A896),
      const Color(0xFFFF9F1C),
      const Color(0xFF7B61FF),
      const Color(0xFFFF5A5F),
      const Color(0xFF2D9CDB),
      const Color(0xFFE84393),
      const Color(0xFF7CB342),
      const Color(0xFF5C6BC0),
      colors.primary,
      colors.tertiary,
    ];

Color _categoryColor(int index) => HSVColor.fromAHSV(
      1,
      (index * 137.508) % 360,
      .72,
      .82,
    ).toColor();

class _BreakdownSlice {
  const _BreakdownSlice({
    required this.id,
    required this.label,
    required this.amount,
    required this.iconKey,
    required this.color,
  });

  final String id;
  final String label;
  final double amount;
  final String iconKey;
  final Color color;
}

class _SliceLegend extends StatelessWidget {
  const _SliceLegend({
    required this.slices,
    required this.selectedId,
    required this.keyPrefix,
    required this.onSelected,
  });

  final List<_BreakdownSlice> slices;
  final String? selectedId;
  final String keyPrefix;
  final ValueChanged<_BreakdownSlice> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final slice in slices)
            ChoiceChip(
              key: ValueKey('$keyPrefix-${slice.id}'),
              selected: slice.id == selectedId,
              avatar: CategoryIconView(iconKey: slice.iconKey, size: 16),
              label: Text(slice.label),
              onSelected: (_) => onSelected(slice),
            ),
        ],
      );
}

class _SelectionSummary extends StatelessWidget {
  const _SelectionSummary({
    required this.label,
    required this.amount,
    required this.percentage,
    required this.currency,
    super.key,
  });

  final String label;
  final double amount;
  final double percentage;
  final String Function(double) currency;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          '$label · ${currency(amount)} · ${(percentage * 100).toStringAsFixed(1)}%',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSecondaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

class _InteractiveDoughnutChart extends StatelessWidget {
  const _InteractiveDoughnutChart({
    required this.slices,
    required this.selectedIndex,
    required this.total,
    required this.selectedSlice,
    required this.currency,
    required this.onSliceSelected,
    super.key,
  });

  final List<_BreakdownSlice> slices;
  final int? selectedIndex;
  final double total;
  final _BreakdownSlice? selectedSlice;
  final String Function(double) currency;
  final ValueChanged<int> onSliceSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final diameter = math.min(constraints.maxWidth, 264.0);
          final size = Size.square(diameter);
          return SizedBox.square(
            dimension: diameter,
            child: Stack(
              alignment: Alignment.center,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) =>
                      _selectSlice(details.localPosition, size),
                  onPanUpdate: (details) =>
                      _selectSlice(details.localPosition, size),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(
                      '${slices.map((slice) => '${slice.id}:${slice.amount}').join('|')}:$selectedIndex',
                    ),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, _) => CustomPaint(
                      size: size,
                      painter: _DoughnutChartPainter(
                        slices: slices,
                        selectedIndex: selectedIndex,
                        progress: progress,
                        trackColor:
                            Theme.of(context).colorScheme.surfaceContainerHigh,
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: _DoughnutCenterLabel(
                    label: selectedSlice?.label ?? 'Total',
                    amount: selectedSlice?.amount ?? total,
                    percentage: _selectedPercentage(selectedSlice, total),
                    currency: currency,
                  ),
                ),
              ],
            ),
          );
        },
      );

  void _selectSlice(Offset position, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final delta = position - center;
    final outerRadius = math.min(size.width, size.height) / 2 - 3;
    final innerRadius = outerRadius * (1 - .36) - 3;
    if (delta.distance > outerRadius || delta.distance < innerRadius) {
      return;
    }

    final fullCircle = 2 * math.pi;
    final angle = (math.atan2(delta.dy, delta.dx) + math.pi / 2 + fullCircle) %
        fullCircle;
    var start = 0.0;
    for (var index = 0; index < slices.length; index++) {
      final sweep = fullCircle * slices[index].amount / total;
      if (angle >= start && angle < start + sweep) {
        onSliceSelected(index);
        return;
      }
      start += sweep;
    }
  }
}

double? _selectedPercentage(_BreakdownSlice? slice, double total) =>
    slice == null || total == 0 ? null : slice.amount / total;

class _DoughnutCenterLabel extends StatelessWidget {
  const _DoughnutCenterLabel({
    required this.label,
    required this.amount,
    required this.percentage,
    required this.currency,
  });

  final String label;
  final double amount;
  final double? percentage;
  final String Function(double) currency;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 128,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                currency(amount),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (percentage != null) ...[
              const SizedBox(height: 3),
              Text(
                '${(percentage! * 100).toStringAsFixed(1)}%',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      );
}

class _DoughnutChartPainter extends CustomPainter {
  const _DoughnutChartPainter({
    required this.slices,
    required this.selectedIndex,
    required this.progress,
    required this.trackColor,
  });

  final List<_BreakdownSlice> slices;
  final int? selectedIndex;
  final double progress;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<double>(0, (sum, slice) => sum + slice.amount);
    if (total <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2 - 3;
    final strokeWidth = outerRadius * .36;
    final bounds = Rect.fromCircle(
      center: center,
      radius: outerRadius - strokeWidth / 2,
    );
    canvas.drawCircle(
      center,
      outerRadius - strokeWidth / 2,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    const fullCircle = 2 * math.pi;
    final gap = slices.length > 1
        ? math.min(.045, fullCircle / slices.length * .12)
        : 0.0;
    var start = -math.pi / 2;
    for (var index = 0; index < slices.length; index++) {
      final slice = slices[index];
      final sweep = 2 * math.pi * slice.amount / total;
      canvas.drawArc(
        bounds,
        start + gap / 2,
        math.max(0, sweep * progress - gap),
        false,
        Paint()
          ..color = slice.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth + (selectedIndex == index ? 5 : 0)
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DoughnutChartPainter oldDelegate) =>
      slices != oldDelegate.slices ||
      selectedIndex != oldDelegate.selectedIndex ||
      progress != oldDelegate.progress ||
      trackColor != oldDelegate.trackColor;
}
