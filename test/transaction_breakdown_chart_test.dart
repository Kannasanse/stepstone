import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/widgets/transaction_breakdown_chart.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('category filters are multi-select toggles without checkmarks', (
    tester,
  ) async {
    final transactions = [
      _transaction(
        categoryId: 'expense_food',
        subcategory: 'Groceries',
        amount: 75,
      ),
      _transaction(
        categoryId: 'expense_food',
        subcategory: 'Coffee',
        amount: 25,
      ),
      _transaction(categoryId: 'expense_home', subcategory: 'Rent', amount: 50),
    ];
    final selected = <String>{};

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: SingleChildScrollView(
              child: TransactionBreakdownChart(
                transactions: transactions
                    .where(
                      (transaction) =>
                          selected.isEmpty ||
                          selected.contains(transaction.categoryId),
                    )
                    .toList(),
                categories: FinanceData.defaultCategories(),
                availableCategoryIds: {'expense_food', 'expense_home'},
                currency: (amount) => '₹${amount.toStringAsFixed(2)}',
                selectedCategoryIds: selected,
                onCategoryToggled: (id) {
                  setState(() {
                    if (!selected.add(id)) selected.remove(id);
                  });
                },
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('subcategory-doughnut-chart')),
        findsOneWidget);
    expect(find.text('Tap or drag across a ring'), findsNothing);

    final foodFilter = find.byKey(
      const ValueKey('category-filter-expense_food'),
    );
    expect(tester.widget<FilterChip>(foodFilter).showCheckmark, isFalse);
    await tester.tap(foodFilter);
    await tester.pumpAndSettle();
    expect(selected, {'expense_food'});
    expect(tester.widget<FilterChip>(foodFilter).selected, isTrue);

    final homeFilter = find.byKey(
      const ValueKey('category-filter-expense_home'),
    );
    await tester.tap(homeFilter);
    await tester.pumpAndSettle();
    expect(selected, {'expense_food', 'expense_home'});
    expect(tester.widget<FilterChip>(homeFilter).selected, isTrue);

    await tester.tap(foodFilter);
    await tester.pumpAndSettle();
    expect(selected, {'expense_home'});
    expect(tester.widget<FilterChip>(foodFilter).selected, isFalse);
  });

  testWidgets(
      'category filters hide unused categories and show distinct colors',
      (tester) async {
    final categories = FinanceData.defaultCategories();
    final availableCategoryIds = {'expense_food', 'expense_home'};

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TransactionBreakdownChart(
              transactions: [
                _transaction(
                  categoryId: 'expense_food',
                  subcategory: 'Groceries',
                  amount: 75,
                ),
                _transaction(
                  categoryId: 'expense_home',
                  subcategory: 'Rent',
                  amount: 50,
                ),
              ],
              categories: categories,
              availableCategoryIds: availableCategoryIds,
              currency: (amount) => '₹${amount.toStringAsFixed(2)}',
              selectedCategoryIds: const {},
              onCategoryToggled: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('category-filter-expense_transport')),
      findsNothing,
    );
    final foodAvatar = tester.widget<CircleAvatar>(
      find.descendant(
        of: find.byKey(const ValueKey('category-filter-expense_food')),
        matching: find.byType(CircleAvatar),
      ),
    );
    final homeAvatar = tester.widget<CircleAvatar>(
      find.descendant(
        of: find.byKey(const ValueKey('category-filter-expense_home')),
        matching: find.byType(CircleAvatar),
      ),
    );
    expect(foodAvatar.backgroundColor, isNot(homeAvatar.backgroundColor));
  });
}

FinanceTransaction _transaction({
  required String categoryId,
  required String subcategory,
  required double amount,
}) =>
    FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: amount,
      categoryId: categoryId,
      subcategory: subcategory,
      description: 'Test title',
      occurredAt: DateTime(2026, 12, 19),
      attachments: const [],
    );
