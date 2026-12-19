import 'dart:convert';

import 'package:finance_tracker/main.dart';
import 'package:finance_tracker/models/finance_data.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('opens the transaction list with an add action', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    expect(
      find.byKey(const ValueKey('finance-startup-skeleton')),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    expect(find.text('Talli'), findsOneWidget);
    expect(find.text('Your money, in perspective'), findsNothing);
    expect(find.text('Make your ledger yours'), findsNothing);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Add transaction'), findsWidgets);
  });

  testWidgets('transaction rows use the selected subcategory icon', (
    tester,
  ) async {
    final transaction = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 25,
      categoryId: 'expense_food',
      subcategory: 'Groceries',
      description: 'Market',
      occurredAt: DateTime(2026, 12, 19),
      attachments: const [],
    );
    final data = FinanceData(
      transactions: [transaction],
      categories: FinanceData.defaultCategories(),
    );
    SharedPreferences.setMockInitialValues({
      'finance_tracker_data_v1': jsonEncode(data.toJson()),
    });

    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('Market'), findsOneWidget);
    expect(find.byIcon(Icons.shopping_cart_outlined), findsOneWidget);
    expect(find.byIcon(Icons.north_east_rounded), findsNothing);
  });

  testWidgets('bottom navigation switches between all three tabs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    expect(find.text('Recent activity'), findsOneWidget);
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('All activity'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await _scrollSettings(tester);
    await tester.ensureVisible(find.text('Manage categories'));
    expect(find.text('Manage categories'), findsOneWidget);

    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    expect(find.text('Recent activity'), findsOneWidget);
  });

  testWidgets('theme selection updates the app appearance', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    await _scrollSettings(tester, distance: 1000);
    final themeSelector = find.byType(SegmentedButton<AppThemeMode>);
    await tester.ensureVisible(themeSelector);
    var selectorRect = tester.getRect(themeSelector);
    await tester.tapAt(
      Offset(
        selectorRect.left + selectorRect.width * 5 / 6,
        selectorRect.center.dy,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Appearance'))).brightness,
      Brightness.dark,
    );

    selectorRect = tester.getRect(themeSelector);
    await tester.tapAt(
      Offset(
        selectorRect.left + selectorRect.width / 2,
        selectorRect.center.dy,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Appearance'))).brightness,
      Brightness.light,
    );

    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    await tester.ensureVisible(themeSelector);
    selectorRect = tester.getRect(themeSelector);
    await tester.tapAt(
      Offset(
        selectorRect.left + selectorRect.width / 6,
        selectorRect.center.dy,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Appearance'))).brightness,
      Brightness.dark,
    );
    tester.binding.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  testWidgets('records a categorized expense from the transaction form', (
    tester,
  ) async {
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
    expect(find.text('Food & dining · Groceries'), findsOneWidget);
    expect(find.textContaining('Groceries'), findsOneWidget);
  });

  testWidgets('creates a loan with an estimated monthly EMI', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await _scrollSettings(tester, distance: 300);
    await tester.ensureVisible(find.text('Manage loans'));
    await tester.tap(find.text('Manage loans'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add loan'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('loan-principal')), '100000');
    await tester.enterText(
      find.byKey(const ValueKey('loan-interest-rate')),
      '12',
    );
    await tester.enterText(find.byKey(const ValueKey('loan-tenure')), '12');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();

    expect(find.textContaining('₹8,884.88'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save loan'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Loan 1'), findsOneWidget);
    expect(find.textContaining('12.0% p.a.'), findsOneWidget);
  });

  testWidgets('EMI drafts enter the ledger only after user confirmation', (
    tester,
  ) async {
    final today = DateTime.now();
    final loan = FinanceLoan(
      id: 'loan-current',
      principal: 12000,
      annualInterestRate: 0,
      tenureMonths: 12,
      startDate: DateTime(today.year, today.month, 1),
      firstEmiDate: DateTime(today.year, today.month, 1),
    );
    final data = FinanceData(
      transactions: const [],
      categories: FinanceData.defaultCategories(),
      loans: [loan],
    );
    SharedPreferences.setMockInitialValues({
      'finance_tracker_data_v1': jsonEncode(data.toJson()),
    });

    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    expect(find.text('EMI drafts to review'), findsOneWidget);
    expect(find.text('Loan EMI'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('EMI drafts to review'), findsNothing);
    expect(find.text('Loan EMI'), findsOneWidget);
  });

  testWidgets('income amounts are green and expense amounts are red', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '42.50');
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(_amountHasColor(tester, '42.50', const Color(0xFFC62828)), isTrue);

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income'));
    await tester.enterText(find.byType(TextFormField).first, '8.00');
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(_amountHasColor(tester, '8.00', const Color(0xFF1B7F45)), isTrue);
  });

  testWidgets('description is optional and empty entries use a useful title', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '15');
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();

    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Add a short description'), findsNothing);
  });

  testWidgets(
    'new transaction date and time default to the current device time',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final beforeOpening = DateTime.now();
      await tester.pumpWidget(const FinanceTrackerApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add transaction'));
      await tester.pumpAndSettle();
      final afterOpening = DateTime.now();

      expect(
        [
          _dateLabel(beforeOpening),
          _dateLabel(afterOpening),
        ].any((label) => find.text(label).evaluate().isNotEmpty),
        isTrue,
      );
      expect(
        [
          _timeLabel(beforeOpening),
          _timeLabel(afterOpening),
        ].any((label) => find.text(label).evaluate().isNotEmpty),
        isTrue,
      );

      await tester.tap(find.text(_timeLabel(afterOpening)));
      await tester.pumpAndSettle();
      expect(find.text('OK'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('changes the available subcategory with its category', (
    tester,
  ) async {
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
    await _scrollSettings(tester);
    await tester.ensureVisible(find.text('Manage categories'));
    await tester.tap(find.text('Manage categories'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Pets');
    await tester.enterText(find.byType(TextField).last, 'Supplies');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose category icon'));
    await tester.pumpAndSettle();
    expect(find.text('Choose an icon'), findsOneWidget);
    await tester.drag(find.byType(GridView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pets').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose subcategory icon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Pets'), findsOneWidget);
    expect(find.text('Supplies'), findsOneWidget);
    expect(find.byIcon(Icons.pets_outlined), findsOneWidget);
    expect(find.byIcon(Icons.restaurant_outlined), findsOneWidget);
    await tester.tap(find.byTooltip('Add subcategory').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Veterinary');
    await tester.ensureVisible(find.text('Subcategory icon'));
    await tester.tap(find.text('Subcategory icon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Veterinary'), findsOneWidget);
    expect(find.byIcon(Icons.restaurant_outlined), findsNWidgets(2));
  });

  testWidgets('categories accept emoji typed with the keyboard', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await _scrollSettings(tester);
    await tester.ensureVisible(find.text('Manage categories'));
    await tester.tap(find.text('Manage categories'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Garden');
    await tester.enterText(find.byType(TextField).last, 'Plants');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Choose category icon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-icon-emoji-input')),
      '🪴',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use emoji'));
    await tester.pumpAndSettle();
    expect(find.text('Choose an icon'), findsNothing);

    await tester.tap(find.byTooltip('Choose subcategory icon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-icon-emoji-input')),
      '🌱',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use emoji'));
    await tester.pumpAndSettle();
    expect(find.text('Choose an icon'), findsNothing);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Garden'), findsOneWidget);
    expect(find.text('🪴'), findsOneWidget);
    expect(find.text('🌱'), findsOneWidget);
  });
}

bool _amountHasColor(WidgetTester tester, String amount, Color color) => tester
    .widgetList<Text>(find.textContaining(amount))
    .any((text) => text.style?.color == color);

Future<void> _scrollSettings(
  WidgetTester tester, {
  double distance = 600,
}) async {
  await tester.drag(find.byType(ListView).last, Offset(0, -distance));
  await tester.pumpAndSettle();
}

String _dateLabel(DateTime date) =>
    '${date.day} ${_shortMonth(date.month)} ${date.year}';

String _timeLabel(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${date.hour < 12 ? 'AM' : 'PM'}';
}

String _shortMonth(int month) => const [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ][month - 1];
