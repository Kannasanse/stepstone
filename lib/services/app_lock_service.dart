import 'package:local_auth/local_auth.dart';

abstract interface class DeviceAuthenticator {
  Future<bool> isDeviceSupported();
  Future<bool> authenticate();
}

class LocalDeviceAuthenticator implements DeviceAuthenticator {
  LocalDeviceAuthenticator({LocalAuthentication? authentication})
      : _authentication = authentication ?? LocalAuthentication();

  final LocalAuthentication _authentication;

  @override
  Future<bool> isDeviceSupported() => _authentication.isDeviceSupported();

  @override
  Future<bool> authenticate() => _authentication.authenticate(
        localizedReason: 'Unlock Talli to view your finances',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
}

class AppLockService {
  AppLockService({DeviceAuthenticator? authenticator})
      : _authenticator = authenticator ?? LocalDeviceAuthenticator();

  final DeviceAuthenticator _authenticator;

  Future<bool> isDeviceSupported() => _authenticator.isDeviceSupported();

  Future<bool> authenticate() => _authenticator.authenticate();
}
