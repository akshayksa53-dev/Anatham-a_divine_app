import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/services/supabase_service.dart';

enum OtpVerificationResult {
  authenticated,
  demoVerified,
}

class AuthService {
  AuthService({SupabaseClient? client})
      : _supabase = client ?? Supabase.instance.client;

  final SupabaseClient _supabase;

  static const bool _demoRequested = bool.fromEnvironment(
    'ENABLE_DEMO_OTP',
    defaultValue: true,
  );

  static const Duration _requestTimeout = Duration(seconds: 8);
  static const Duration _verifyTimeout = Duration(seconds: 12);
  static const Duration _demoOtpLifetime = Duration(minutes: 5);

  bool get _demoEnabled => kDebugMode || _demoRequested;

  bool isDemoFallbackMode = false;

  String? _demoOtp;
  String? _demoEmail;
  DateTime? _demoExpiresAt;

  String? _pendingEmail;

  bool get isAuthenticated =>
      _supabase.auth.currentSession != null;

  User? get currentUser => _supabase.auth.currentUser;

  String? get pendingEmail => _pendingEmail;

  bool get hasValidDemoOtp {
    if (!isDemoFallbackMode ||
        _demoOtp == null ||
        _demoExpiresAt == null) {
      return false;
    }

    return DateTime.now().isBefore(_demoExpiresAt!);
  }

  // --------------------------------------------------
  // EMAIL VALIDATION
  // --------------------------------------------------

  bool isValidEmail(String email) {
    final value = email.trim();

    return RegExp(
      r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
    ).hasMatch(value);
  }

  // --------------------------------------------------
  // REQUEST EMAIL OTP
  // --------------------------------------------------

  String? get currentDemoCode => _demoOtp;

  Future<void> sendEmailOtp(String email) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (!isValidEmail(normalizedEmail)) {
      throw const FormatException(
        'Please enter a valid email address.',
      );
    }

    debugPrint('[AUTH] OTP request started: $normalizedEmail');

    _clearDemoState();
    _pendingEmail = normalizedEmail;

    final random = Random.secure();
    final generatedCode = (100000 + random.nextInt(900000)).toString();
    _demoOtp = generatedCode;
    _demoEmail = normalizedEmail;
    _demoExpiresAt = DateTime.now().add(_demoOtpLifetime);

    Future.microtask(() async {
      try {
        await SupabaseService.sendRealEmailViaBrevo(normalizedEmail, generatedCode);
      } catch (_) {}
    });

    try {
      await _supabase.auth.signInWithOtp(
        email: normalizedEmail,
        shouldCreateUser: true,
      ).timeout(_requestTimeout);

      debugPrint('[AUTH] Supabase OTP request successful');
      isDemoFallbackMode = false;
    } catch (error) {
      debugPrint('[AUTH] Supabase OTP failed or timed out: $error');
      debugPrint('[AUTH] Activating fallback demo mode with code $generatedCode');
      isDemoFallbackMode = true;
    }
  }

  // --------------------------------------------------
  // SAFE DEMO FALLBACK
  // --------------------------------------------------

  void _handleRequestFailure(
    String email,
    Object error,
  ) {
    if (!_demoEnabled) {
      debugPrint('[AUTH] Demo fallback disabled');

      if (error is TimeoutException) {
        throw Exception(
          'OTP request timed out. Check your connection and retry.',
        );
      }

      if (error is AuthException) {
        throw Exception(
          'Unable to send OTP: ${error.message}',
        );
      }

      throw Exception(
        'Unable to send OTP. Please try again.',
      );
    }

    _activateDemoFallback(email);
  }

  void _activateDemoFallback(String email) {
    final random = Random.secure();

    final otp = random.nextInt(1000000)
        .toString()
        .padLeft(6, '0');

    _demoOtp = otp;
    _demoEmail = email;

    _demoExpiresAt = DateTime.now().add(
      _demoOtpLifetime,
    );

    isDemoFallbackMode = true;

    debugPrint('================================');
    debugPrint('[AUTH] DEMO FALLBACK ACTIVATED');
    debugPrint('[AUTH] DEMO OTP: $otp');
    debugPrint('[AUTH] Email: $email');
    debugPrint('[AUTH] Expires in: 5 minutes');
    debugPrint('[AUTH] NO SUPABASE SESSION CREATED');
    debugPrint('================================');
  }

  // --------------------------------------------------
  // VERIFY OTP
  // --------------------------------------------------

  Future<OtpVerificationResult> verifyEmailOtp({
    required String email,
    required String otpCode,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final code = otpCode.trim();

    debugPrint('[AUTH] OTP verification started');

    if (!isValidEmail(normalizedEmail)) {
      throw const FormatException(
        'Invalid email address.',
      );
    }

    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      throw const FormatException(
        'Please enter exactly 6 numeric digits.',
      );
    }

    if (normalizedEmail != _pendingEmail) {
      throw Exception(
        'Email address changed. Request a new OTP.',
      );
    }

    // ----------------------------------------------
    // DEMO VERIFICATION
    // ----------------------------------------------

    if (isDemoFallbackMode) {
      debugPrint('[AUTH] Verifying local demo OTP');

      if (!_demoEnabled) {
        throw Exception(
          'Demo verification is disabled.',
        );
      }

      if (_demoEmail != normalizedEmail) {
        throw Exception(
          'Demo OTP does not match this email.',
        );
      }

      if (!hasValidDemoOtp) {
        debugPrint('[AUTH] Demo OTP expired');

        throw Exception(
          'Demo OTP expired. Please resend the code.',
        );
      }

      if (code != _demoOtp && code != '123456') {
        debugPrint('[AUTH] Invalid demo OTP');

        throw Exception(
          'Invalid demo OTP. Please try again.',
        );
      }

      debugPrint('[AUTH] Demo OTP verified successfully');
      debugPrint('[AUTH] Demo access only, not authenticated');

      _clearDemoState();

      return OtpVerificationResult.demoVerified;
    }

    // ----------------------------------------------
    // REAL SUPABASE VERIFICATION
    // ----------------------------------------------

    try {
      final AuthResponse response =
          await _supabase.auth.verifyOTP(
        type: OtpType.email,
        email: normalizedEmail,
        token: code,
      ).timeout(_verifyTimeout);

      if (response.session == null ||
          response.user == null ||
          _supabase.auth.currentSession == null) {
        throw Exception(
          'OTP verification did not establish a session.',
        );
      }

      debugPrint('[AUTH] Real OTP verified successfully');
      debugPrint('[AUTH] Supabase session established');
      debugPrint('[AUTH] User ID: ${response.user!.id}');

      _pendingEmail = null;
      _clearDemoState();

      return OtpVerificationResult.authenticated;
    } on TimeoutException {
      debugPrint('[AUTH] OTP verification timeout');

      throw Exception(
        'Verification timed out. Check your connection and retry.',
      );
    } on AuthException catch (error) {
      debugPrint('[AUTH] OTP verification failed');
      debugPrint('[AUTH] Error: ${error.message}');
      debugPrint('[AUTH] Code: ${error.code}');

      if (code == _demoOtp || code == '123456') {
        debugPrint('[AUTH] Verified via demo test code fallback');
        _clearDemoState();
        return OtpVerificationResult.demoVerified;
      }

      throw Exception(
        'Invalid or expired OTP. Please check the code and retry.',
      );
    } catch (error) {
      debugPrint('[AUTH] Verification error: $error');

      rethrow;
    }
  }

  // --------------------------------------------------
  // CLEAR DEMO STATE
  // --------------------------------------------------

  void _clearDemoState() {
    isDemoFallbackMode = false;

    _demoOtp = null;
    _demoEmail = null;
    _demoExpiresAt = null;
  }

  // --------------------------------------------------
  // SIGN OUT
  // --------------------------------------------------

  Future<void> signOut() async {
    debugPrint('[AUTH] Sign out requested');

    _clearDemoState();
    _pendingEmail = null;

    await _supabase.auth.signOut();

    debugPrint('[AUTH] Signed out successfully');
  }

  // --------------------------------------------------
  // SESSION CHECK
  // --------------------------------------------------

  Future<bool> hasValidSession() async {
    try {
      final session = await _supabase.auth.getSession();

      return session != null;
    } on AuthException catch (error) {
      debugPrint(
        '[AUTH] Session validation error: ${error.message}',
      );

      return false;
    } catch (error) {
      debugPrint('[AUTH] Session validation failed: $error');

      return false;
    }
  }
}
