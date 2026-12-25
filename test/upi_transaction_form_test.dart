import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/models/upi_payment.dart';
import 'package:finance_tracker/screens/transaction_form_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('QR-provided amount is prefilled and read-only', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TransactionFormScreen(
          categories: FinanceData.defaultCategories(),
          upiQr: UpiQrData.parse(
            'upi://pay?pa=shop@upi&pn=Corner%20Shop&am=25.50',
          ),
          onUpiPay: (transaction) async {
            expect(transaction.amount, 25.5);
            return false;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final amountField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('transaction-amount')),
    );
    final amountTextField = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('transaction-amount')),
        matching: find.byType(TextField),
      ),
    );
    expect(amountField.controller!.text, '25.5');
    expect(amountTextField.readOnly, isTrue);
    expect(
      find.text('This amount will be prefilled in your UPI app.'),
      findsNothing,
    );
  });

  testWidgets('UPI form passes entered amount to the payment handler',
      (tester) async {
    final qr = UpiQrData.parse('upi://pay?pa=shop@upi&pn=Corner%20Shop');
    FinanceTransaction? submitted;

    await tester.pumpWidget(
      MaterialApp(
        home: TransactionFormScreen(
          categories: FinanceData.defaultCategories(),
          upiQr: qr,
          onUpiPay: (transaction) async {
            submitted = transaction;
            return false;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final title = tester.widget<TextFormField>(
      find.byKey(const ValueKey('transaction-title')),
    );
    expect(title.controller!.text, 'Corner Shop');
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('transaction-amount')),
          )
          .controller!
          .text,
      isEmpty,
    );
    expect(
      find.text('This amount will be prefilled in your UPI app.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('transaction-amount')),
      '42.50',
    );
    await tester.dragUntilVisible(
      find.text('Pay with UPI'),
      find.byType(ListView),
      const Offset(0, -250),
    );
    await tester.tap(find.text('Pay with UPI'));
    await tester.pumpAndSettle();

    expect(submitted?.amount, 42.5);
    expect(submitted?.description, 'Corner Shop');
    expect(submitted?.kind, TransactionKind.expense);
  });
}
