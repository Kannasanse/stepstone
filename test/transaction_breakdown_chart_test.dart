import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/widgets/transaction_breakdown_chart.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('selecting a category drills into subcategory totals', (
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
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TransactionBreakdownChart(
              transactions: transactions,
              categories: FinanceData.defaultCategories(),
              currency: (amount) => '₹${amount.toStringAsFixed(2)}',
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('category-doughnut-chart')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('subcategory-doughnut-chart')),
      findsNothing,
    );

    final pieRect = tester.getRect(
      find.byKey(const ValueKey('category-doughnut-chart')),
    );
    await tester.tapAt(pieRect.center);
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('category-selection-detail')), findsNothing);

    await tester.tapAt(Offset(pieRect.center.dx, pieRect.center.dy - 108));
    await tester.pumpAndSettle();

    expect(find.text('Food & dining · ₹100.00 · 66.7%'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('subcategory-doughnut-chart')),
      findsOneWidget,
    );

    final groceriesChip = find.byKey(
      const ValueKey('subcategory-slice-Groceries'),
    );
    await tester.ensureVisible(groceriesChip);
    await tester.tap(groceriesChip);
    await tester.pumpAndSettle();
    expect(find.text('Groceries · ₹75.00 · 75.0%'), findsOneWidget);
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
      description: '',
      occurredAt: DateTime(2026, 12, 19),
      attachments: const [],
    );
