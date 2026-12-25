import 'package:finance_tracker/services/app_lock_service.dart';
import 'package:finance_tracker/widgets/app_lock_gate.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('keeps finance content hidden until device authentication',
      (tester) async {
    final authenticator = _FakeDeviceAuthenticator([false, true]);
    final service = AppLockService(authenticator: authenticator);

    await tester.pumpWidget(
      MaterialApp(
        home: AppLockGate(
          enabled: true,
          service: service,
          child: const Text('Private finance data'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Talli is locked'), findsOneWidget);
    expect(find.text('Private finance data'), findsNothing);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(authenticator.authenticateCount, 2);
    expect(find.text('Private finance data'), findsOneWidget);
  });
}

class _FakeDeviceAuthenticator implements DeviceAuthenticator {
  _FakeDeviceAuthenticator(this.results);

  final List<bool> results;
  int authenticateCount = 0;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate() async => results[authenticateCount++];
}
