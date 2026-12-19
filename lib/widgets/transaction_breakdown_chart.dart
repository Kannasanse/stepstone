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
    super.key,
  });

  final List<FinanceTransaction> transactions;
  final List<FinanceCategory> categories;
  final String Function(double) currency;

  @override
  State<TransactionBreakdownChart> createState() =>
      _TransactionBreakdownChartState();
}

class _TransactionBreakdownChartState extends State<TransactionBreakdownChart> {
  String? _selectedCategoryId;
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
          color: palette[index % palette.length],
        ),
    ];
    final total = categorySlices.fold<double>(
      0,
      (sum, slice) => sum + slice.amount,
    );
    final selectedCategory = _findSlice(categorySlices, _selectedCategoryId);
    final subcategorySlices = selectedCategory == null
        ? <_BreakdownSlice>[]
        : _subcategorySlices(
            selectedCategory.id,
            categoriesById[selectedCategory.id]!,
            palette,
          );
    final subcategoryTotal = subcategorySlices.fold<double>(
      0,
      (sum, slice) => sum + slice.amount,
    );
    final selectedSubcategory = _findSlice(
      subcategorySlices,
      _selectedSubcategory,
    );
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
          const Text(
            'Transactions by category',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'Tap a slice to see its amount, share, and subcategories.',
            style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12),
          ),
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
              child: _InteractivePieChart(
                key: const ValueKey('category-pie-chart'),
                slices: categorySlices,
                selectedIndex: _indexOf(categorySlices, _selectedCategoryId),
                onSliceSelected: (index) {
                  setState(() {
                    _selectedCategoryId = categorySlices[index].id;
                    _selectedSubcategory = null;
                  });
                },
              ),
            ),
            const SizedBox(height: 12),
            _SliceLegend(
              slices: categorySlices,
              selectedId: _selectedCategoryId,
              keyPrefix: 'category-slice',
              onSelected: (slice) {
                setState(() {
                  _selectedCategoryId = slice.id;
                  _selectedSubcategory = null;
                });
              },
            ),
            if (selectedCategory != null) ...[
              const SizedBox(height: 12),
              _SelectionSummary(
                key: const ValueKey('category-selection-detail'),
                label: selectedCategory.label,
                amount: selectedCategory.amount,
                percentage: selectedCategory.amount / total,
                currency: widget.currency,
              ),
              if (subcategorySlices.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'By subcategory',
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: _InteractivePieChart(
                    key: const ValueKey('subcategory-pie-chart'),
                    slices: subcategorySlices,
                    selectedIndex: _indexOf(
                      subcategorySlices,
                      _selectedSubcategory,
                    ),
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
        ],
      ),
    );
  }

  List<_BreakdownSlice> _subcategorySlices(
    String categoryId,
    FinanceCategory category,
    List<Color> palette,
  ) {
    final amounts = <String, double>{};
    for (final transaction in widget.transactions) {
      if (transaction.categoryId != categoryId) continue;
      amounts.update(
        transaction.subcategory,
        (amount) => amount + transaction.amount,
        ifAbsent: () => transaction.amount,
      );
    }
    final entries = amounts.entries.toList()
      ..sort((first, second) => second.value.compareTo(first.value));
    return [
      for (var index = 0; index < entries.length; index++)
        _BreakdownSlice(
          id: entries[index].key,
          label: entries[index].key,
          amount: entries[index].value,
          iconKey: category.iconKeyForSubcategory(entries[index].key),
          color: palette[index % palette.length],
        ),
    ];
  }
}

String _categoryLabel(FinanceCategory category, Set<String> duplicateNames) =>
    duplicateNames.contains(category.name.toLowerCase())
        ? '${category.name} (${category.kind.label})'
        : category.name;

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
      colors.primary,
      colors.tertiary,
      colors.secondary,
      colors.error,
      const Color(0xFF0277BD),
      const Color(0xFF8E24AA),
      const Color(0xFF00897B),
      const Color(0xFFEF6C00),
    ];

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

class _InteractivePieChart extends StatelessWidget {
  const _InteractivePieChart({
    required this.slices,
    required this.selectedIndex,
    required this.onSliceSelected,
    super.key,
  });

  final List<_BreakdownSlice> slices;
  final int? selectedIndex;
  final ValueChanged<int> onSliceSelected;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) => _selectSlice(details.localPosition),
        child: CustomPaint(
          size: const Size.square(204),
          painter: _PieChartPainter(
            slices: slices,
            selectedIndex: selectedIndex,
            separatorColor: Theme.of(context).colorScheme.surface,
            selectionColor: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      );

  void _selectSlice(Offset position) {
    const diameter = 204.0;
    const center = Offset(diameter / 2, diameter / 2);
    const radius = diameter / 2;
    final delta = position - center;
    if (delta.distance > radius) return;

    final fullCircle = 2 * math.pi;
    final angle = (math.atan2(delta.dy, delta.dx) + math.pi / 2 + fullCircle) %
        fullCircle;
    final total = slices.fold<double>(0, (sum, slice) => sum + slice.amount);
    var start = 0.0;
    for (var index = 0; index < slices.length; index++) {
      final sweep = fullCircle * slices[index].amount / total;
      if (angle >= start && angle < start + sweep) {
        onSliceSelected(index);
        return;
      }
      start += sweep;
    }
    if (slices.isNotEmpty) onSliceSelected(slices.length - 1);
  }
}

class _PieChartPainter extends CustomPainter {
  const _PieChartPainter({
    required this.slices,
    required this.selectedIndex,
    required this.separatorColor,
    required this.selectionColor,
  });

  final List<_BreakdownSlice> slices;
  final int? selectedIndex;
  final Color separatorColor;
  final Color selectionColor;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<double>(0, (sum, slice) => sum + slice.amount);
    if (total <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final bounds = Rect.fromCircle(center: center, radius: radius - 2);
    final separator = Paint()
      ..color = separatorColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    var start = -math.pi / 2;
    for (var index = 0; index < slices.length; index++) {
      final slice = slices[index];
      final sweep = 2 * math.pi * slice.amount / total;
      canvas.drawArc(
        bounds,
        start,
        sweep,
        true,
        Paint()
          ..color = slice.color
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
      final boundary = Offset(
        center.dx + math.cos(start) * bounds.width / 2,
        center.dy + math.sin(start) * bounds.height / 2,
      );
      canvas.drawLine(center, boundary, separator);
      if (selectedIndex == index) {
        canvas.drawArc(
          bounds,
          start,
          sweep,
          false,
          Paint()
            ..color = selectionColor
            ..strokeWidth = 3
            ..style = PaintingStyle.stroke
            ..isAntiAlias = true,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _PieChartPainter oldDelegate) => true;
}
