import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/screens/transaction_form_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('image attachment opens a full-screen preview without its name', (
    tester,
  ) async {
    const attachment = AttachmentRef(
      path: 'missing-receipt.png',
      name: 'receipt.png',
      isImage: true,
    );
    final transaction = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 10,
      categoryId: 'expense_food',
      subcategory: 'Groceries',
      description: '',
      occurredAt: DateTime(2026, 12, 19),
      attachments: const [attachment],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TransactionFormScreen(
          categories: FinanceData.defaultCategories(),
          existing: transaction,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('receipt.png'), findsNothing);
    final preview = find.byKey(
      const ValueKey('attachment-image-preview-missing-receipt.png'),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('close-image-preview')), findsOneWidget);
    expect(find.text('receipt.png'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('close-image-preview')));
    await tester.pumpAndSettle();
  });
}
