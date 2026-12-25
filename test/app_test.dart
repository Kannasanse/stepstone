import 'dart:convert';

import 'package:finance_tracker/main.dart';
import 'package:finance_tracker/models/finance_data.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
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

  testWidgets('dashboard range picker applies the selected month', (
    tester,
  ) async {
    final now = DateTime.now();
    final transaction = FinanceTransaction.create(
      kind: TransactionKind.income,
      amount: 125,
      categoryId: 'income_work',
      subcategory: 'Salary',
      description: 'Payday',
      occurredAt: now,
      attachments: const [],
    );
    final previousMonthTransaction = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 300,
      categoryId: 'expense_home',
      subcategory: 'Rent',
      description: 'Previous month rent',
      occurredAt: DateTime(now.year, now.month - 1, 15),
      attachments: const [],
    );
    final data = FinanceData(
      transactions: [transaction, previousMonthTransaction],
      categories: FinanceData.defaultCategories(),
    );
    SharedPreferences.setMockInitialValues({
      'finance_tracker_data_v1': jsonEncode(data.toJson()),
    });

    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose dashboard time range'));
    await tester.pumpAndSettle();

    expect(find.text('Overall'), findsWidgets);
    expect(find.text('Weekly'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Monthly'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dashboard-month')), findsOneWidget);
    await tester.tap(find.text('Apply range'));
    await tester.pumpAndSettle();

    expect(
      find.text(DateFormat('MMMM yyyy').format(now).toUpperCase()),
      findsOneWidget,
    );
    final categoryChart = find.byKey(
      const ValueKey('category-doughnut-chart'),
    );
    await tester.drag(
      find.byKey(const ValueKey('dashboard-list')),
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: categoryChart,
        matching: find.text('₹125.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: categoryChart,
        matching: find.text('₹300.00'),
      ),
      findsNothing,
    );
  });

  testWidgets('dashboard widgets reorder and save their layout',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    final handle = find.byKey(const ValueKey('dashboard-drag-handle-0'));
    final upcoming = find.byKey(
      const ValueKey('dashboard-widget-upcoming'),
    );
    expect(handle, findsOneWidget);
    expect(upcoming, findsOneWidget);
    await tester.drag(handle, const Offset(0, 500));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getStringList('dashboard_widget_order_v1'),
      ['budgets', 'upcoming', 'activity', 'overview', 'chart'],
    );
  });

  testWidgets('dashboard category filters also limit activity and balance', (
    tester,
  ) async {
    final today = DateTime.now();
    final data = FinanceData(
      transactions: [
        FinanceTransaction.create(
          kind: TransactionKind.expense,
          amount: 75,
          categoryId: 'expense_food',
          subcategory: 'Groceries',
          description: 'Market purchase',
          occurredAt: today,
          attachments: const [],
        ),
        FinanceTransaction.create(
          kind: TransactionKind.expense,
          amount: 25,
          categoryId: 'expense_home',
          subcategory: 'Rent',
          description: 'Apartment rent',
          occurredAt: today,
          attachments: const [],
        ),
      ],
      categories: FinanceData.defaultCategories(),
    );
    SharedPreferences.setMockInitialValues({
      'finance_tracker_data_v1': jsonEncode(data.toJson()),
    });

    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    final initialBalance = tester
        .widget<Text>(find.byKey(const ValueKey('dashboard-net-balance')))
        .data;
    final foodFilter = find.byKey(
      const ValueKey('category-filter-expense_food'),
    );
    await tester.drag(
      find.byKey(const ValueKey('dashboard-list')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(foodFilter);
    await tester.tap(foodFilter);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('dashboard-list')),
      const Offset(0, 1200),
    );
    await tester.pumpAndSettle();
    final filteredBalance = tester
        .widget<Text>(find.byKey(const ValueKey('dashboard-net-balance')))
        .data;

    expect(filteredBalance, isNot(initialBalance));
    await _scrollDashboardToText(tester, find.text('Market purchase'));
    expect(find.text('Market purchase'), findsOneWidget);
    expect(find.text('Apartment rent'), findsNothing);
  });

  testWidgets('dashboard shows the total and next five upcoming payments', (
    tester,
  ) async {
    final today = DateTime.now();
    final payments = [
      for (var index = 0; index < 6; index++)
        FinanceScheduledPayment(
          id: 'upcoming-$index',
          title: 'Payment $index',
          amount: (index + 10).toDouble(),
          categoryId: 'expense_home',
          subcategory: 'Utilities',
          recurrence: ScheduledPaymentRecurrence.oneTime,
          startDate: DateTime(today.year, today.month, today.day + index + 1),
          nextDueDate: DateTime(today.year, today.month, today.day + index + 1),
        ),
    ];
    final data = FinanceData(
      transactions: const [],
      categories: FinanceData.defaultCategories(),
      scheduledPayments: payments,
    );
    SharedPreferences.setMockInitialValues({
      'finance_tracker_data_v1': jsonEncode(data.toJson()),
    });

    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('dashboard-upcoming-total')))
          .data,
      '₹75.00',
    );
    final upcomingCard = find.byKey(
      const ValueKey('upcoming-payments-widget'),
    );
    await tester.drag(
      find.byKey(const ValueKey('dashboard-list')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: upcomingCard, matching: find.byType(ListTile)),
      findsNWidgets(5),
    );
    expect(
      find.byKey(const ValueKey('upcoming-payment-upcoming-5')),
      findsNothing,
    );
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
      occurredAt: DateTime.now(),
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

  testWidgets('paid upcoming transactions leave the upcoming list', (
    tester,
  ) async {
    final futureDate = DateTime.now().add(const Duration(days: 2));
    final transaction = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 42,
      categoryId: 'expense_food',
      subcategory: 'Groceries',
      description: 'Future groceries',
      occurredAt: futureDate,
      attachments: const [],
      isDraft: true,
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

    final upcomingKey =
        ValueKey('upcoming-payment-transaction-${transaction.id}');
    expect(find.byKey(upcomingKey), findsOneWidget);
    await _scrollUntilTouchable(
      tester,
      find.byKey(ValueKey('mark-upcoming-paid-${transaction.id}')),
      find.byKey(const ValueKey('dashboard-list')),
    );
    await tester.tap(
      find.byKey(ValueKey('mark-upcoming-paid-${transaction.id}')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(upcomingKey), findsNothing);
    final preferences = await SharedPreferences.getInstance();
    final saved = FinanceData.fromJson(
      jsonDecode(preferences.getString('finance_tracker_data_v1')!)
          as Map<String, dynamic>,
    );
    expect(saved.transactions.single.isDraft, isFalse);
  });

  testWidgets('duplicate copies a transaction and highlights the newest', (
    tester,
  ) async {
    final now = DateTime.now();
    final previous = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 10,
      categoryId: 'expense_food',
      subcategory: 'Groceries',
      description: 'Earlier purchase',
      occurredAt: now.subtract(const Duration(minutes: 1)),
      attachments: const [],
    );
    final latest = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 25,
      categoryId: 'expense_food',
      subcategory: 'Groceries',
      description: 'Latest purchase',
      occurredAt: now,
      attachments: const [],
    );
    final data = FinanceData(
      transactions: [previous, latest],
      categories: FinanceData.defaultCategories(),
    );
    SharedPreferences.setMockInitialValues({
      'finance_tracker_data_v1': jsonEncode(data.toJson()),
    });

    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();

    expect(find.text('LATEST'), findsOneWidget);
    await tester.tap(find.byTooltip('Transaction options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    final saved = FinanceData.fromJson(
      jsonDecode(preferences.getString('finance_tracker_data_v1')!)
          as Map<String, dynamic>,
    );
    expect(saved.transactions, hasLength(3));
    final duplicate = saved.transactions.last;
    expect(duplicate.description, latest.description);
    expect(duplicate.amount, latest.amount);
    expect(duplicate.categoryId, latest.categoryId);
    expect(duplicate.occurredAt.year, now.year);
    expect(duplicate.occurredAt.month, now.month);
    expect(duplicate.occurredAt.day, now.day);
    expect(find.text('LATEST'), findsOneWidget);
  });

  testWidgets('bottom navigation switches between all three tabs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await _scrollDashboardToText(tester, find.text('Recent activity'));
    expect(find.text('Recent activity'), findsOneWidget);
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('All activity'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await _scrollSettingsToText(tester, 'Account backup');
    expect(find.text('Google Drive backup'), findsOneWidget);
    await _scrollSettingsToText(tester, 'Manage categories');
    await tester.ensureVisible(find.text('Manage categories'));
    expect(find.text('Manage categories'), findsOneWidget);
    expect(find.text('Private by design'), findsNothing);

    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    await _scrollDashboardToText(tester, find.text('Recent activity'));
    expect(find.text('Recent activity'), findsOneWidget);
  });

  testWidgets('theme selection updates the app appearance', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    await _scrollSettingsToText(tester, 'Appearance');
    final themeSelector = find.byType(SegmentedButton<AppThemeMode>);
    await tester.drag(find.byType(ListView).last, const Offset(0, -250));
    await tester.pumpAndSettle();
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
    await tester.enterText(
      find.byKey(const ValueKey('transaction-amount')),
      '42.50',
    );
    await tester.enterText(
      find.byKey(const ValueKey('transaction-title')),
      'Lunch',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await _scrollToTransactionSave(tester);
    await tester.tap(find.byKey(const ValueKey('save-transaction-button')));
    await tester.pumpAndSettle();

    await _scrollDashboardToText(tester, find.text('Lunch'));
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Food & dining · Groceries'), findsOneWidget);
  });

  testWidgets('creates a loan with an estimated monthly EMI', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await _scrollSettingsToText(tester, 'Manage loans');
    await tester.tap(find.text('Manage loans'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add loan'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('loan-name')),
      'Home loan',
    );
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

    expect(find.textContaining('Home loan'), findsOneWidget);
    expect(find.textContaining('12.0% p.a.'), findsOneWidget);

    await tester.tap(find.textContaining('Home loan'));
    await tester.pumpAndSettle();
    expect(find.text('Loan summary'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit loan'));
    await tester.pumpAndSettle();
    expect(find.text('Edit loan'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('loan-name')),
      'Updated home loan',
    );
    await tester.enterText(
      find.byKey(const ValueKey('loan-description')),
      'Primary residence',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-loan')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Updated home loan'), findsOneWidget);
    expect(find.textContaining('Primary residence'), findsOneWidget);

    await tester.tap(find.textContaining('Updated home loan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit loan'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -1000));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-preclosure')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('preclosure-amount')),
      '10000',
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Reduce EMI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('EMI reduced by'), findsOneWidget);
    expect(find.textContaining('Total interest savings'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('save-preclosure')));
    await tester.pumpAndSettle();

    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-loan')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Updated home loan'));
    await tester.pumpAndSettle();
    expect(find.text('Loan summary'), findsOneWidget);
    expect(find.text('Preclosures'), findsOneWidget);
    expect(find.textContaining('₹90,000.00'), findsOneWidget);
  });

  testWidgets('scheduled payments are reviewed before becoming transactions',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await _scrollSettingsToText(tester, 'Scheduled payments');
    await tester.tap(find.text('Scheduled payments'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add payment'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('scheduled-payment-title')),
      'Internet service',
    );
    await tester.enterText(
      find.byKey(const ValueKey('scheduled-payment-amount')),
      '45',
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add scheduled payment'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('Scheduled payment drafts'), findsOneWidget);
    expect(find.text('Internet service'), findsOneWidget);
    await tester.tap(find.text('Review').first);
    await tester.pumpAndSettle();

    expect(find.text('Review payment'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Confirm payment'), findsOneWidget);
    await tester.tap(find.text('Confirm payment'));
    await tester.pumpAndSettle();

    expect(find.text('Scheduled payment drafts'), findsNothing);
    expect(find.text('Internet service'), findsOneWidget);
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
    expect(find.text('EMI drafts to review'), findsNothing);
    expect(find.text('Loan EMI'), findsNothing);

    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('EMI drafts to review'), findsOneWidget);
    expect(find.text('Loan EMI'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('transaction-period-month')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();

    expect(find.text('EMI drafts to review'), findsNothing);
    expect(find.text('Loan EMI'), findsOneWidget);
  });

  testWidgets('does not confirm an EMI that would overpay a preclosed loan', (
    tester,
  ) async {
    final loan = FinanceLoan(
      id: 'loan-with-preclosure',
      principal: 12000,
      annualInterestRate: 0,
      tenureMonths: 12,
      startDate: DateTime(2026, 1, 1),
      firstEmiDate: DateTime(2026, 2, 1),
      preclosures: [
        LoanPreclosure(
          id: 'preclosure-after-pending-emi',
          amount: 11500,
          date: DateTime(2026, 2, 15),
          adjustment: PreclosureAdjustment.reduceTenure,
        ),
      ],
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
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();

    expect(find.text('EMI drafts to review'), findsOneWidget);
    expect(find.textContaining('conflicts with a saved preclosure'),
        findsOneWidget);
  });

  testWidgets('income amounts are green and expense amounts are red', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('transaction-amount')),
      '42.50',
    );
    await tester.enterText(
      find.byKey(const ValueKey('transaction-title')),
      'Expense title',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await _scrollToTransactionSave(tester);
    await tester.tap(find.byKey(const ValueKey('save-transaction-button')));
    await tester.pumpAndSettle();
    await _scrollDashboardToText(tester, find.text('Expense title'));
    expect(_amountHasColor(tester, '42.50', const Color(0xFFC62828)), isTrue);

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income'));
    await tester.enterText(
      find.byKey(const ValueKey('transaction-amount')),
      '8.00',
    );
    await tester.enterText(
      find.byKey(const ValueKey('transaction-title')),
      'Income title',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await _scrollToTransactionSave(tester);
    await tester.tap(find.byKey(const ValueKey('save-transaction-button')));
    await tester.pumpAndSettle();
    await _scrollDashboardToText(tester, find.text('Income title'));
    expect(_amountHasColor(tester, '8.00', const Color(0xFF1B7F45)), isTrue);
  });

  testWidgets('transaction title is required before saving', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('transaction-amount')),
      '15',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await _scrollToTransactionSave(tester);
    await tester.tap(find.byKey(const ValueKey('save-transaction-button')));
    await tester.pumpAndSettle();

    expect(find.text('Enter a title'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('transaction-title')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('transaction-title')),
      'Weekly groceries',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await _scrollToTransactionSave(tester);
    await tester.tap(find.byKey(const ValueKey('save-transaction-button')));
    await tester.pumpAndSettle();

    await _scrollDashboardToText(tester, find.text('Weekly groceries'));
    expect(find.text('Weekly groceries'), findsOneWidget);
    expect(find.text('Food & dining · Groceries'), findsOneWidget);
  });

  testWidgets('new transaction shows amount and title before categories', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FinanceTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();

    final amountY = tester
        .getTopLeft(
          find.byKey(const ValueKey('transaction-amount')),
        )
        .dy;
    final titleY = tester
        .getTopLeft(
          find.byKey(const ValueKey('transaction-title')),
        )
        .dy;
    final categoryY = tester.getTopLeft(find.text('Category')).dy;
    expect(amountY, lessThan(titleY));
    expect(titleY, lessThan(categoryY));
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
    await _scrollSettingsToText(tester, 'Manage categories');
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
    await _scrollSettingsToText(tester, 'Manage categories');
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

Future<void> _scrollSettingsToText(WidgetTester tester, String text) async {
  final settingsList = find.byType(ListView).last;
  final target = find.text(text);
  final viewportHeight =
      tester.view.physicalSize.height / tester.view.devicePixelRatio;
  for (var attempt = 0; attempt < 80; attempt++) {
    if (target.evaluate().isNotEmpty) {
      final rect = tester.getRect(target);
      if (rect.top >= 0 && rect.bottom <= viewportHeight - 120) return;
    }
    await tester.drag(settingsList, const Offset(0, -100));
    await tester.pumpAndSettle();
  }
}

Future<void> _scrollToTransactionSave(WidgetTester tester) async {
  final saveButton = find.byKey(const ValueKey('save-transaction-button'));
  final formList = find.byType(ListView).last;
  final viewportHeight =
      tester.view.physicalSize.height / tester.view.devicePixelRatio;
  for (var attempt = 0; attempt < 8; attempt++) {
    if (saveButton.evaluate().isEmpty) {
      await tester.drag(formList, const Offset(0, -250));
      await tester.pumpAndSettle();
      continue;
    }
    final rect = tester.getRect(saveButton);
    if (rect.top >= 0 && rect.bottom <= viewportHeight - 40) return;
    await tester.drag(formList, const Offset(0, -250));
    await tester.pumpAndSettle();
  }
}

Future<void> _scrollUntilTouchable(
  WidgetTester tester,
  Finder target,
  Finder scrollable,
) async {
  final viewportHeight =
      tester.view.physicalSize.height / tester.view.devicePixelRatio;
  for (var attempt = 0; attempt < 8; attempt++) {
    if (target.evaluate().isEmpty) {
      await tester.drag(scrollable, const Offset(0, -120));
      await tester.pumpAndSettle();
      continue;
    }
    final rect = tester.getRect(target);
    if (rect.top >= 0 && rect.bottom <= viewportHeight - 180) return;
    await tester.drag(scrollable, const Offset(0, -120));
    await tester.pumpAndSettle();
  }
}

Future<void> _scrollDashboardToText(
  WidgetTester tester,
  Finder target,
) async {
  final dashboard = find.byKey(const ValueKey('dashboard-list'));
  for (var attempt = 0; attempt < 10 && target.evaluate().isEmpty; attempt++) {
    await tester.drag(dashboard, const Offset(0, -400));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(target);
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
