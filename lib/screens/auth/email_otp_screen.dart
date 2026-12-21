import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:provider/provider.dart';

import '../../core/config/role_router.dart';
import '../../providers/auth_provider.dart';
import '../user/home_screen.dart';

/// Email OTP authentication using Supabase Auth (Custom SMTP is configured in
/// the Supabase dashboard - no SMTP credentials live in the app).
class EmailOtpScreen extends StatefulWidget {
  const EmailOtpScreen({super.key});

  @override
  State<EmailOtpScreen> createState() => _EmailOtpScreenState();
}

class _EmailOtpScreenState extends State<EmailOtpScreen> {
  static const String _tag = '[EmailOtp]';
  static const String _demoCode = '123456';
  static const int _resendCooldownSeconds = 60;
  static const Duration _sendTimeout = Duration(seconds: 8);

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _emailFormKey = GlobalKey<FormState>();

  SupabaseClient get _supabase => Supabase.instance.client;

  Timer? _resendTimer;
  int _resendSeconds = 0;

  bool _isLoading = false;
  bool _otpSent = false;
  bool isDemoFallbackMode = false;
  String _email = '';

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static String? _validateEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Please enter your email';
    if (!email.contains('@') || !email.contains('.')) {
      return 'Enter a valid email address';
    }
    final at = email.indexOf('@');
    final lastDot = email.lastIndexOf('.');
    if (at < 1 || lastDot < at + 2 || lastDot >= email.length - 1) {
      return 'Enter a valid email address';
    }
    return null;
  }

  void _showSnack(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
  }

  void _showError(String message) => _showSnack(message, color: Colors.red.shade700);

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = _resendCooldownSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  bool _isRateLimit(AuthException e) =>
      e.statusCode == '429' ||
      (e.code ?? '').contains('rate_limit') ||
      e.message.toLowerCase().contains('rate limit') ||
      e.message.toLowerCase().contains('security purposes');

  /// Resets everything and returns to the email entry step.
  void _changeEmail() {
    debugPrint('$_tag Change email / reset state');
    _resendTimer?.cancel();
    _otpController.clear();
    setState(() {
      _otpSent = false;
      isDemoFallbackMode = false;
      _resendSeconds = 0;
      _isLoading = false;
    });
  }

  // ---------------------------------------------------------------------------
  // Send OTP
  // ---------------------------------------------------------------------------

  Future<void> _sendOtp() async {
    if (_isLoading) return;
    // Validate directly (the Form is not in the tree during the OTP step, so
    // this also makes "Resend code" work).
    final email = _emailController.text.trim();
    final validationError = _validateEmail(email);
    if (validationError != null) {
      debugPrint('$_tag Email validation failed: $validationError');
      _emailFormKey.currentState?.validate();
      return;
    }
    debugPrint('$_tag Sending OTP to $email ...');
    setState(() {
      _isLoading = true;
      isDemoFallbackMode = false;
    });

    try {
      await _supabase.auth
          .signInWithOtp(email: email, shouldCreateUser: true)
          .timeout(_sendTimeout);

      debugPrint('$_tag signInWithOtp SUCCESS for $email');
      if (!mounted) return;
      setState(() {
        _email = email;
        _otpSent = true;
        isDemoFallbackMode = false;
        _otpController.clear();
      });
      _startResendTimer();
      _showSnack('Verification code sent to $email',
          color: Colors.green.shade700);
    } on TimeoutException catch (e) {
      debugPrint('$_tag signInWithOtp TIMEOUT after ${_sendTimeout.inSeconds}s: $e');
      _activateDemoFallback(email, 'Live SMTP timed out after 8 seconds.');
    } on AuthException catch (e) {
      debugPrint('$_tag signInWithOtp AuthException '
          'status=${e.statusCode} code=${e.code} message=${e.message}');
      if (!mounted) return;
      if (_isRateLimit(e)) {
        // Do not fall back: the user must wait. Show the countdown if we
        // already had an OTP screen, else just inform them.
        _showError('Too many requests. Please wait a minute before '
            'requesting another code.');
      } else if ((int.tryParse(e.statusCode ?? '') ?? 500) >= 500 ||
          e.message.toLowerCase().contains('smtp') ||
          e.message.toLowerCase().contains('sending')) {
        _activateDemoFallback(email, 'SMTP/server error: ${e.message}');
      } else {
        _showError(e.message);
      }
    } on SocketException catch (e) {
      debugPrint('$_tag signInWithOtp SocketException (network): $e');
      _activateDemoFallback(email, 'Network error: no connection.');
    } on ClientException catch (e) {
      debugPrint('$_tag signInWithOtp client error: $e');
      _activateDemoFallback(email, 'Network error while contacting server.');
    } catch (e, st) {
      debugPrint('$_tag signInWithOtp UNEXPECTED error: $e\n$st');
      _activateDemoFallback(email, 'Unexpected error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _activateDemoFallback(String email, String reason) {
    debugPrint('$_tag Activating DEMO FALLBACK. Reason: $reason');
    if (!mounted) return;
    setState(() {
      _email = email;
      _otpSent = true;
      isDemoFallbackMode = true;
      _otpController.clear();
    });
    _startResendTimer();
    _showSnack(
      'Live SMTP timed out / unavailable. Demo mode enabled - '
      'use test code $_demoCode.',
      color: Colors.orange.shade800,
    );
  }

  // ---------------------------------------------------------------------------
  // Verify OTP
  // ---------------------------------------------------------------------------

  Future<void> _verifyOtp() async {
    if (_isLoading) return;
    final token = _otpController.text.trim();
    if (token.length != 6) {
      _showError('Please enter the 6-digit code');
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (isDemoFallbackMode) {
        debugPrint('$_tag Verifying in DEMO mode');
        if (token != _demoCode) {
          debugPrint('$_tag Demo code mismatch');
          _showError('Invalid demo code. Use $_demoCode.');
          return;
        }
        debugPrint('$_tag Demo verification OK -> HomeScreen');
        context.read<AuthProvider>().signInDemoUser(_email);
        _goHome(demo: true);
        return;
      }

      debugPrint('$_tag verifyOTP for $_email ...');
      final res = await _supabase.auth.verifyOTP(
        email: _email,
        token: token,
        type: OtpType.email,
      );

      debugPrint('$_tag verifyOTP result: session=${res.session != null} '
          'user=${res.user?.id}');
      if (!mounted) return;

      if (res.session != null && res.user != null) {
        final auth = context.read<AuthProvider>();
        final ok = await auth.completeOtpSignIn(_email);
        if (!mounted) return;
        if (!ok) {
          debugPrint('$_tag completeOtpSignIn failed: ${auth.error}');
          _showError(auth.error ?? 'Could not load your profile.');
          return;
        }
        _goHome();
      } else {
        _showError('Verification failed. Please try again.');
      }
    } on AuthException catch (e) {
      debugPrint('$_tag verifyOTP AuthException '
          'status=${e.statusCode} code=${e.code} message=${e.message}');
      if (_isRateLimit(e)) {
        _showError('Too many attempts. Please wait a minute and try again.');
      } else if ((e.code ?? '') == 'otp_expired' ||
          e.message.toLowerCase().contains('expired') ||
          e.message.toLowerCase().contains('invalid')) {
        _showError('Invalid or expired code. Please check it or request a new one.');
      } else {
        _showError(e.message);
      }
    } on TimeoutException catch (e) {
      debugPrint('$_tag verifyOTP TIMEOUT: $e');
      _showError('Request timed out. Check your connection and retry.');
    } on SocketException catch (e) {
      debugPrint('$_tag verifyOTP SocketException: $e');
      _showError('No internet connection. Please try again.');
    } catch (e, st) {
      debugPrint('$_tag verifyOTP UNEXPECTED error: $e\n$st');
      _showError('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goHome({bool demo = false}) {
    if (!mounted) return;
    // Demo users are always plain 'user' -> HomeScreen. Real users are routed
    // by role (user -> HomeScreen, admin/pandit -> their dashboards).
    final next = demo
        ? const HomeScreen()
        : RoleRouter.screenFor(
            user: context.read<AuthProvider>().currentUser,
          );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => next),
    );
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in with Email')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              24,
              24,
              24,
              24 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.mark_email_read_outlined,
                      size: 64, color: theme.colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    _otpSent ? 'Enter verification code' : 'Welcome to Anantham',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _otpSent
                        ? 'We sent a 6-digit code to $_email'
                        : 'Enter your email and we will send you a one-time code.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  if (_otpSent && isDemoFallbackMode) _buildDemoBanner(),
                  if (_otpSent) _buildOtpStep() else _buildEmailStep(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDemoBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        border: Border.all(color: Colors.orange.shade800),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Live SMTP timed out. DEMO MODE is active - '
              'enter the test code $_demoCode to continue.',
              style: TextStyle(
                color: Colors.orange.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadingChild(String label) {
    if (!_isLoading) return Text(label);
    return const SizedBox(
      height: 22,
      width: 22,
      child: CircularProgressIndicator(strokeWidth: 2.5),
    );
  }

  Widget _buildEmailStep() {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _emailController,
            enabled: !_isLoading,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            validator: _validateEmail,
            onFieldSubmitted: (_) => _sendOtp(),
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'you@example.com',
              prefixIcon: Icon(Icons.email_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _isLoading ? null : _sendOtp,
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52)),
            child: _loadingChild('Send OTP'),
          ),
        ],
      ),
    );
  }

  Widget _buildOtpStep() {
    final canResend = _resendSeconds == 0 && !_isLoading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _otpController,
          enabled: !_isLoading,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          style: const TextStyle(
            fontSize: 26,
            letterSpacing: 10,
            fontWeight: FontWeight.bold,
          ),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) {
            if (v.length == 6) _verifyOtp();
          },
          decoration: const InputDecoration(
            labelText: '6-digit code',
            counterText: '',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _isLoading ? null : _verifyOtp,
          style:
              FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: _loadingChild('Verify & Continue'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: canResend ? _sendOtp : null,
          child: Text(_resendSeconds > 0
              ? 'Resend code in ${_resendSeconds}s'
              : 'Resend code'),
        ),
        TextButton(
          onPressed: _isLoading ? null : _changeEmail,
          child: const Text('Change Email'),
        ),
      ],
    );
  }
}
