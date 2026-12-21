import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageProvider extends ChangeNotifier {
  static const String _prefKey = 'anantham_language';
  String _language = 'en';

  String get language => _language;
  bool get isKn => _language == 'kn';

  String t(String kn, String en) => _language == 'kn' ? kn : en;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved == 'kn' || saved == 'en') {
      _language = saved!;
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    _language = _language == 'kn' ? 'en' : 'kn';
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, _language);
  }
}
