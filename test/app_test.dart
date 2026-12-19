import 'package:finance_tracker/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('opens the transaction list with an add action', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    expect(find.text('Pocket Ledger'), findsOneWidget);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Add transaction'), findsWidgets);
  });

  testWidgets('bottom navigation switches between all three tabs',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    expect(find.text('Recent activity'), findsOneWidget);
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('All activity'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Manage categories'), findsOneWidget);

    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    expect(find.text('Recent activity'), findsOneWidget);
  });

  testWidgets('records a categorized expense from the transaction form',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '42.50');
    await tester.enterText(find.byType(TextFormField).last, 'Lunch');
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();

    expect(find.text('Lunch'), findsOneWidget);
    expect(find.textContaining('Food & dining'), findsOneWidget);
    expect(find.textContaining('Groceries'), findsOneWidget);
  });

  testWidgets('changes the available subcategory with its category',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();

    expect(find.text('Rent'), findsOneWidget);
  });

  testWidgets('creates a custom category with a subcategory', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage categories'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Pets');
    await tester.enterText(find.byType(TextField).last, 'Supplies');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Pets'), findsOneWidget);
    expect(find.text('Supplies'), findsOneWidget);
    await tester.tap(find.byTooltip('Add subcategory').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Veterinary');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Veterinary'), findsOneWidget);
  });
}
