import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const String supabaseUrl = 'https://yfbbnkfiqmmdmbfwghzn.supabase.co';
  static const String supabaseAnonKey =
      'sb_publishable_Va1za-SMbhfHb7KM84_9WA_TIQnZgbJ';
  static const String hostedSyncUrl =
      String.fromEnvironment('ANANTHAM_API_URL');
  static const String _developmentApiUrl =
      'https://ais-pre-d2q5ifmp4vrbll5wkmbk25-990398289115.asia-southeast1.run.app';

  static String get defaultApiBaseUrl => hostedSyncUrl.isNotEmpty
      ? hostedSyncUrl.replaceAll(RegExp(r'/+$'), '')
      : _developmentApiUrl;

  static const String _apiUrlPrefKey = 'anantham_api_base_url';

  static Future<String> getApiBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_apiUrlPrefKey)?.trim() ?? '';
    if (saved.isEmpty ||
        saved.contains('10.0.2.2') ||
        saved.contains('localhost') ||
        saved.startsWith('postgres://') ||
        saved.startsWith('postgresql://')) {
      await prefs.remove(_apiUrlPrefKey);
      return defaultApiBaseUrl;
    }
    final baseUrl = saved.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || uri.host.isEmpty) {
      return defaultApiBaseUrl;
    }
    return baseUrl;
  }

  static Future<void> setApiBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isEmpty) {
      await prefs.remove(_apiUrlPrefKey);
      return;
    }
    await prefs.setString(_apiUrlPrefKey, clean);
  }
}
