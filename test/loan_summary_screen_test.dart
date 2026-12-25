import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/screens/loan_summary_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

void main() {
  testWidgets('summary displays principal and interest for each EMI', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime.now();
    final loan = FinanceLoan(
      id: 'summary-loan',
      name: 'Summary loan',
      principal: 12000,
      annualInterestRate: 0,
      tenureMonths: 12,
      startDate: DateTime(now.year, now.month, 1),
      firstEmiDate: DateTime(now.year, now.month + 1, 1),
      preclosures: [
        LoanPreclosure(
          id: 'summary-preclosure',
          amount: 3000,
          date: DateTime(now.year, now.month, now.day),
          adjustment: PreclosureAdjustment.reduceEmi,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LoanSummaryScreen(loan: loan, transactions: const []),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Amortization schedule'), findsOneWidget);
    final firstEmi = find.text(
      'EMI 1 · ${DateFormat('d MMM yyyy').format(loan.firstEmiDate)}',
    );
    expect(firstEmi, findsOneWidget);
    final firstEmiCard = find.ancestor(
      of: firstEmi,
      matching: find.byType(Card),
    );
    expect(
      find.descendant(
        of: firstEmiCard.first,
        matching: find.textContaining('Principal ₹750.00 · Interest ₹0.00'),
      ),
      findsOneWidget,
    );
  });
}
