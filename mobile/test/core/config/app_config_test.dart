import 'package:flutter_test/flutter_test.dart';
import 'package:garage_mobile/core/config/app_config.dart';

void main() {
  test('uses the USB endpoint by default and honors an explicit API URL', () {
    const expected = String.fromEnvironment(
      'EXPECTED_API_BASE_URL',
      defaultValue: 'http://127.0.0.1:8080/api',
    );
    expect(AppConfig.apiBaseUrl, expected);
  });
}
