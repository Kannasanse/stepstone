import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:finance_tracker/models/upi_payment.dart';
import 'package:finance_tracker/services/upi_payment_store.dart';

void main() {
  group('UPI QR parsing', () {
    test('accepts scheme and fields without case sensitivity', () {
      final qr = UpiQrData.parse(
        'UPI://PAY?PA=shop%40upi&Pn=Corner%20Shop&AM=25.50&MC=123&TR=ref-1',
      );

      expect(qr.payeeVpa, 'shop@upi');
      expect(qr.payeeName, 'Corner Shop');
      expect(qr.amount, 25.5);
      expect(qr.merchantCode, '123');
      expect(qr.transactionReference, 'ref-1');
      expect(qr.hasAmountParameter, isTrue);
    });

    test('allows missing parameters and preserves the original QR string', () {
      const raw = 'upi://pay?pa=shop%40upi#tag';
      final qr = UpiQrData.parse(raw);

      expect(qr.raw, raw);
      expect(qr.payeeName, isNull);
      expect(qr.amount, isNull);
      expect(
          qr.uriForPayment(amount: 10), 'upi://pay?pa=shop%40upi&am=10.00#tag');
    });

    test('preserves the QR when it already contains an amount', () {
      final qr = UpiQrData.parse('upi://pay?pa=shop@upi&am=10');
      expect(qr.uriForPayment(amount: 12), qr.raw);
    });

    test('rejects non-UPI QR values', () {
      expect(
        () => UpiQrData.parse('https://example.com'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => UpiQrData.parse('upi://collect?pa=shop@upi'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('UPI response parsing', () {
    test('maps success, failure, and unclear responses', () {
      UpiNativeResult result(String? response) => UpiNativeResult(
            resultCode: -1,
            response: response,
            extras: const {},
          );

      expect(
        UpiResponseParser.parse(result('Status=SUCCESS&txnRef=txn-1')).status,
        UpiPaymentStatus.success,
      );
      final failed = UpiResponseParser.parse(result('Status=FAILURE'));
      expect(failed.status, UpiPaymentStatus.failed);
      expect(
        UpiResponseParser.parse(result('Status=SUBMITTED')).status,
        UpiPaymentStatus.pending,
      );
      expect(
        UpiResponseParser.parse(result(null)).status,
        UpiPaymentStatus.pending,
      );
      expect(failed.upiReference, isNull);
      expect(
        UpiResponseParser.parse(result('Status=SUCCESS&txnRef=txn-1'))
            .upiReference,
        'txn-1',
      );
    });

    test('serializes native binary extras for the response log', () {
      final result = UpiNativeResult(
        resultCode: 0,
        response: null,
        extras: {
          'payload': Uint8List.fromList([1, 2, 3])
        },
      );
      expect(result.fullRawResponse, contains('"payload":[1,2,3]'));
    });
  });

  test('memory store remembers vendor category and exports CSV fields',
      () async {
    final store = MemoryUpiPaymentStore();
    await store.initialize();
    await store.rememberVendorCategory('SHOP@UPI', 'food');
    expect(await store.categoryIdForVendor('shop@upi'), 'food');

    final attempt = UpiPaymentAttempt(
      id: 'attempt-1',
      createdAt: DateTime(2026, 1, 2),
      rawQr: 'upi://pay?pa=shop@upi',
      payeeVpa: 'shop@upi',
      payeeName: 'Corner "Shop"',
      merchantCode: '123',
      qrTransactionReference: 'ref-1',
      amount: 10,
      categoryId: 'food',
      category: 'Food',
      subcategory: 'Groceries',
      amountAppended: false,
      status: UpiPaymentStatus.pending,
    );
    await store.insert(attempt);
    final csv = await store.exportCsv();

    expect(csv, contains('qr_transaction_ref'));
    expect(csv, contains('"ref-1"'));
    expect(csv, contains('"Corner ""Shop"""'));
    expect(csv, contains('"PENDING"'));
  });
}
