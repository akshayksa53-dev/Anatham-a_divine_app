import 'package:flutter/material.dart';
import '../core/config/app_config.dart';
import '../core/services/supabase_service.dart';
import '../models/app_models.dart';

class AuthProvider extends ChangeNotifier {
  AppUser? _currentUser;
  PanditModel? _unlockedPandit;
  bool _isLoading = false;
  bool _isDarkMode = false;
  String? _error;
  String _apiBaseUrl = AppConfig.defaultApiBaseUrl;

  AppUser? get currentUser => _currentUser;
  PanditModel? get unlockedPandit => _unlockedPandit;
  bool get isLoading => _isLoading;
  bool get isDarkMode => _isDarkMode;
  String? get error => _error;
  String get apiBaseUrl => _apiBaseUrl;
  bool get isAuthenticated => _currentUser != null || _unlockedPandit != null;

  void toggleTheme() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
  }

  Future<void> updateApiBaseUrl(String nextUrl) async {
    await AppConfig.setApiBaseUrl(nextUrl);
    _apiBaseUrl = await AppConfig.getApiBaseUrl();
    notifyListeners();
  }

  Future<void> bootstrap() async {
    _isLoading = true;
    notifyListeners();
    try {
      _apiBaseUrl = await AppConfig.getApiBaseUrl();
      _currentUser = await SupabaseService.loadActiveUserLocally();
      final pid = await SupabaseService.loadUnlockedPanditIdLocally();
      if (pid != null && pid.isNotEmpty) {
        _unlockedPandit = await SupabaseService.loadPanditById(pid);
        if (_unlockedPandit == null) {
          await SupabaseService.saveUnlockedPanditLocally(null);
        }
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> loginClientPassword(String emailOrPhone, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _currentUser =
          await SupabaseService.signInWithPassword(emailOrPhone, password);
      _unlockedPandit = null;
      await SupabaseService.saveUnlockedPanditLocally(null);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Called by EmailOtpScreen after Supabase `verifyOTP` already succeeded
  /// (real session exists) - loads/creates the app profile for [email].
  Future<bool> completeOtpSignIn(String email) async {
    try {
      _currentUser = await SupabaseService.signInAfterOtp(email);
      _unlockedPandit = null;
      await SupabaseService.saveUnlockedPanditLocally(null);
      _error = null;
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      notifyListeners();
    }
  }

  /// Demo-only sign in (live SMTP unavailable). In-memory, plain 'user' role,
  /// never persisted and never elevated to admin/pandit.
  void signInDemoUser(String email) {
    final clean = email.trim().toLowerCase();
    _currentUser = AppUser(
      id: SupabaseService.ensureValidUuid(clean),
      name: clean.split('@').first,
      email: clean,
      mobile: '',
      address: '',
      role: 'user',
    );
    _unlockedPandit = null;
    _error = null;
    notifyListeners();
  }

  Future<bool> verifyClientOtpAndSignIn(String email, String code) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await SupabaseService.verifyEmailOtp(email, code);
      _currentUser = await SupabaseService.signInAfterOtp(email);
      _unlockedPandit = null;
      await SupabaseService.saveUnlockedPanditLocally(null);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> completeRegistration({
    required String name,
    required String dob,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await SupabaseService.startDevoteeRegistration(
        name: name,
        dob: dob,
        email: email,
        password: password,
      );
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> verifyRegistrationOtp({
    required String name,
    required String dob,
    required String email,
    required String code,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _currentUser = await SupabaseService.verifyDevoteeRegistrationOtp(
        name: name,
        dob: dob,
        email: email,
        code: code,
      );
      _unlockedPandit = null;
      await SupabaseService.saveUnlockedPanditLocally(null);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> resendRegistrationOtp(String email) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await SupabaseService.resendDevoteeRegistrationOtp(email);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> loginPanditWithCode(String code) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final result = await SupabaseService.signInPanditWithCode(code);
      if (result is AppUser && result.role == 'admin') {
        _currentUser = result;
        _unlockedPandit = null;
      } else if (result is PanditModel) {
        _unlockedPandit = result;
        _currentUser = null;
      }
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> loginAdminWithCode(String code) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _currentUser = await SupabaseService.signInAdminWithCode(code);
      _unlockedPandit = null;
      await SupabaseService.saveUnlockedPanditLocally(null);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> setupAdminCode(String code) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await SupabaseService.setupAdminCode(code);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateClientProfile({
    required String name,
    required String mobile,
    required String address,
    required String dob,
  }) async {
    final user = _currentUser;
    if (user == null || user.role != 'user') {
      throw StateError('A client profile is not currently signed in.');
    }

    final updatedUser = AppUser(
      id: user.id,
      name: name,
      email: user.email,
      mobile: mobile,
      dob: dob,
      address: address,
      role: user.role,
      favoritePanditIds: user.favoritePanditIds,
    );
    await SupabaseService.saveClientProfile(updatedUser);
    _currentUser = updatedUser;
    notifyListeners();
  }

  Future<void> toggleFavoritePandit(String panditId) async {
    final user = _currentUser;
    if (user == null) return;
    final nextFavs = List<String>.from(user.favoritePanditIds);
    if (nextFavs.contains(panditId)) {
      nextFavs.remove(panditId);
    } else {
      nextFavs.add(panditId);
    }
    _currentUser = AppUser(
      id: user.id,
      name: user.name,
      email: user.email,
      mobile: user.mobile,
      dob: user.dob,
      address: user.address,
      role: user.role,
      favoritePanditIds: nextFavs,
    );
    notifyListeners();
    await SupabaseService.saveActiveUserLocally(_currentUser);
    try {
      await SupabaseService.backendPost('/api/devotees/${user.id}/favorites', {
        'purohitId': panditId,
      });
    } catch (_) {}
  }

  Future<void> logout() async {
    await SupabaseService.signOut();
    _currentUser = null;
    _unlockedPandit = null;
    notifyListeners();
  }
}
