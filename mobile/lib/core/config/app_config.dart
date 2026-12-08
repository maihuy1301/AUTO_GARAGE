import 'package:flutter/foundation.dart';

abstract final class AppConfig {
  static const _fromEnv = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_fromEnv.isNotEmpty) return _fromEnv;
    if (kIsWeb) return 'http://localhost:8080/api';
    // On Android, connect-usb.ps1 forwards this port to the development PC.
    return 'http://127.0.0.1:8080/api';
  }
}
