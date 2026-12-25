import 'package:flutter/services.dart';

import '../models/upi_payment.dart';

class UpiPaymentLauncher {
  static const MethodChannel _channel = MethodChannel('talli/upi_payment');

  Future<UpiNativeResult> launch(String rawUri) async {
    final result = await _channel.invokeMapMethod<Object?, Object?>(
      'launchPayment',
      {'uri': rawUri},
    );
    if (result == null) {
      throw PlatformException(
        code: 'invalid_result',
        message: 'The UPI app did not return a payment result.',
      );
    }

    final extrasValue = result['extras'];
    final extras = <String, Object?>{};
    if (extrasValue is Map) {
      for (final entry in extrasValue.entries) {
        extras['${entry.key}'] = entry.value;
      }
    }
    final code = result['resultCode'];
    return UpiNativeResult(
      resultCode: code is num ? code.toInt() : null,
      response: result['response']?.toString(),
      extras: Map.unmodifiable(extras),
    );
  }
}
