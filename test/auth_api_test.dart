import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roomi/features/auth/auth_api.dart';

void main() {
  test('Flutter authenticates against disposable Roomi API', () async {
    expect(Uri.parse(AuthApi.endpoint).host, '127.0.0.1');
    FlutterSecureStorage.setMockInitialValues({});
    final api = AuthApi();
    const email = 'integration@example.com';
    const password = 'local-only-test-1234';
    final account = await api.authenticate(
      email,
      password,
      fullName: 'Roomi Test',
    );
    expect(await api.restore(), account);
    final raw = await AuthApi.storage.read(key: AuthApi.key);
    expect(raw, isNot(contains(password)));
    final data = jsonDecode(raw!);
    data['expires'] = 0;
    await AuthApi.storage.write(key: AuthApi.key, value: jsonEncode(data));
    expect(await api.restore(), account);
    expect(
      jsonDecode((await AuthApi.storage.read(key: AuthApi.key))!)['refresh'],
      isNot(data['refresh']),
    );
    expect(await api.logout(), isTrue);
    expect(await api.restore(), isNull);
    expect(await api.authenticate(email, password), account);
    await api.logout();
    await expectLater(
      api.authenticate(email, 'wrong-password-test'),
      throwsA(isA<AuthFailure>()),
    );
  }, skip: !const bool.fromEnvironment('ROOMI_LOCAL_TEST'));
}
