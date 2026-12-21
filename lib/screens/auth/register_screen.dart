import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/config/auth_validation.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import '../user/home_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController(text: '1995-01-15');
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _hidePassword = true;
  bool _hideConfirmPassword = true;
  bool _otpSent = false;
  String? _error;
  String? _notice;
  Timer? _resendTimer;
  int _resendSeconds = 0;

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds > 1) {
        setState(() => _resendSeconds--);
      } else {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      }
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _nameCtrl.dispose();
    _dobCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  String _friendlyRegisterError(String? rawError, LanguageProvider lang) {
    if (rawError == null || rawError.isEmpty) return '';
    final str = rawError.toLowerCase();
    if (str.contains('name')) {
      return lang.t('ದಯವಿಟ್ಟು ನಿಮ್ಮ ಪೂರ್ಣ ಹೆಸರು ನಮೂದಿಸಿ.', 'Please enter your full name.');
    }
    if (str.contains('email')) {
      if (str.contains('already') || str.contains('exists') || str.contains('use')) {
        return lang.t(
          'ಈ ಇಮೇಲ್ ಐಡಿ ಈಗಾಗಲೇ ನೋಂದಾಯಿಸಲ್ಪಟ್ಟಿದೆ. ದಯವಿಟ್ಟು ಲಾಗಿನ್ ಆಗಿ.',
          'An account with this email already exists. Please sign in instead.',
        );
      }
      return lang.t('ದಯವಿಟ್ಟು ಮಾನ್ಯ ಇಮೇಲ್ ವಿಳಾಸ ನಮೂದಿಸಿ.', 'Please enter a valid email address.');
    }
    if (str.contains('password')) {
      if (str.contains('match')) {
        return lang.t(
          'ಪಾಸ್‌ವರ್ಡ್‌ಗಳು ಸರಿಹೊಂದುತ್ತಿಲ್ಲ. ಎರಡೂ ಕಡೆ ಒಂದೇ ಪಾಸ್‌ವರ್ಡ್ ನಮೂದಿಸಿ.',
          'Passwords do not match. Please enter the same password in both fields.',
        );
      }
      return lang.t('ಪಾಸ್‌ವರ್ಡ್ ಕನಿಷ್ಠ 8 ಅಕ್ಷರಗಳಿರಬೇಕು.', 'Password must be at least 8 characters long.');
    }
    if (str.contains('otp') || str.contains('code') || str.contains('verification')) {
      return lang.t(
        'ಪರಿಶೀಲನಾ OTP ಕೋಡ್ ತಪ್ಪಾಗಿದೆ. ದಯವಿಟ್ಟು ಸರಿಯಾದ 6 ಅಂಕಿಯ ಕೋಡ್ ನಮೂದಿಸಿ.',
        'Incorrect verification OTP. Please enter the correct 6-digit code.',
      );
    }
    return lang.t(
      'ಖಾತೆ ತೆರೆಯಲು ಸಾಧ್ಯವಾಗಿಲ್ಲ. ದಯವಿಟ್ಟು ನಿಮ್ಮ ವಿವರಗಳನ್ನು ಪರಿಶೀಲಿಸಿ ಮತ್ತೊಮ್ಮೆ ಪ್ರಯತ್ನಿಸಿ.',
      'Could not create account. Please check your details and try again.',
    );
  }

  Future<void> _pickDob() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(1995, 1, 15),
      firstDate: DateTime(1930),
      lastDate: DateTime.now().subtract(const Duration(days: 365 * 12)),
    );
    if (picked != null) {
      _dobCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
    }
  }

  Future<void> _submitRegistration() async {
    if (_otpSent) {
      await _verifyRegistrationOtp();
      return;
    }

    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text;
    final lang = context.read<LanguageProvider>();
    if (name.length < 2) {
      setState(() => _error = _friendlyRegisterError('name', lang));
      return;
    }
    if (!AuthValidation.isValidEmail(email)) {
      setState(() => _error = _friendlyRegisterError('email', lang));
      return;
    }
    if (password.length < 8) {
      setState(() => _error = _friendlyRegisterError('password', lang));
      return;
    }
    if (password != _confirmCtrl.text) {
      setState(() => _error = _friendlyRegisterError('password match', lang));
      return;
    }

    setState(() {
      _error = null;
      _notice = null;
    });
    final auth = context.read<AuthProvider>();
    final ok = await auth.completeRegistration(
      name: name,
      dob: _dobCtrl.text.trim(),
      email: email,
      password: password,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _otpSent = true;
        _notice = lang.t('ನಿಮ್ಮ ಇಮೇಲ್‌ಗೆ ಪರಿಶೀಲನಾ ಕೋಡ್ ಕಳುಹಿಸಲಾಗಿದೆ ($email).', 'A verification code was sent to $email.');
      });
      _startResendTimer();
    } else {
      setState(() => _error = _friendlyRegisterError(auth.error, lang));
    }
  }

  Future<void> _verifyRegistrationOtp() async {
    final lang = context.read<LanguageProvider>();
    if (!RegExp(r'^\d{6}$').hasMatch(_otpCtrl.text.trim())) {
      setState(() => _error = _friendlyRegisterError('otp', lang));
      return;
    }
    setState(() {
      _error = null;
      _notice = null;
    });
    final auth = context.read<AuthProvider>();
    final ok = await auth.verifyRegistrationOtp(
      name: _nameCtrl.text.trim(),
      dob: _dobCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      code: _otpCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      context.read<BookingProvider>().syncFromBackend();
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (_) => false,
      );
    } else {
      setState(() => _error = _friendlyRegisterError(auth.error, lang));
    }
  }

  Future<void> _resendRegistrationOtp() async {
    setState(() {
      _error = null;
      _notice = null;
      _otpCtrl.clear();
    });
    final auth = context.read<AuthProvider>();
    final ok = await auth.resendRegistrationOtp(_emailCtrl.text.trim());
    if (!mounted) return;
    if (ok) {
      setState(() => _notice = 'A new verification code was sent.');
    } else {
      setState(
          () => _error = auth.error ?? 'Could not resend verification code.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
          title: Text(lang.t('ಹೊಸ ಭಕ್ತರ ನೋಂದಣಿ', 'Create Devotee Account'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                lang.t('ಅನಂತಂ ಖಾತೆ ರಚಿಸಿ', 'Create your Anantham Account'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                lang.t(
                    'ನಿಮ್ಮ ವಿವರಗಳನ್ನು ನಮೂದಿಸಿ. ಇಮೇಲ್ OTP ದೃಢೀಕರಣದ ನಂತರ ಖಾತೆ ತೆರೆಯುತ್ತದೆ.',
                    'Enter your details. Your account will be created after email OTP verification.'),
                style: const TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              if (_notice != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF451A03)
                        : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _notice!,
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFF92400E),
                      fontSize: 12,
                    ),
                  ),
                ),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF450A0A)
                        : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFFFECACA)
                          : const Color(0xFF991B1B),
                      fontSize: 12,
                    ),
                  ),
                ),
              TextField(
                controller: _nameCtrl,
                readOnly: _otpSent,
                decoration: InputDecoration(
                    labelText: lang.t('ಪೂರ್ಣ ಹೆಸರು', 'Full Name')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dobCtrl,
                readOnly: true,
                onTap: _otpSent ? null : _pickDob,
                decoration: InputDecoration(
                  labelText: lang.t('ಜನ್ಮ ದಿನಾಂಕ', 'Date of Birth'),
                  suffixIcon: const Icon(Icons.calendar_today),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailCtrl,
                readOnly: _otpSent,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(
                  labelText: lang.t('ಇಮೇಲ್ ವಿಳಾಸ', 'Email Address'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passCtrl,
                readOnly: _otpSent,
                obscureText: _hidePassword,
                decoration: InputDecoration(
                  labelText: lang.t(
                      'ಪಾಸ್‌ವರ್ಡ್ (ಕನಿಷ್ಠ 8 ಅಕ್ಷರ)', 'Password (min 8 chars)'),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _hidePassword = !_hidePassword),
                    icon: Icon(_hidePassword
                        ? Icons.visibility_off
                        : Icons.visibility),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirmCtrl,
                readOnly: _otpSent,
                obscureText: _hideConfirmPassword,
                decoration: InputDecoration(
                  labelText: lang.t('ಪಾಸ್‌ವರ್ಡ್ ದೃಢೀಕರಿಸಿ', 'Confirm Password'),
                  suffixIcon: IconButton(
                    onPressed: () => setState(
                      () => _hideConfirmPassword = !_hideConfirmPassword,
                    ),
                    icon: Icon(_hideConfirmPassword
                        ? Icons.visibility_off
                        : Icons.visibility),
                  ),
                ),
              ),
              if (_otpSent) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  onSubmitted: (_) => _verifyRegistrationOtp(),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: lang.t('6-ಅಂಕಿಯ ಇಮೇಲ್ OTP', '6-Digit Email OTP'),
                  ),
                ),
                TextButton(
                  onPressed: auth.isLoading ? null : _resendRegistrationOtp,
                  child: Text(lang.t('OTP ಮರುಕಳುಹಿಸಿ', 'Resend code')),
                ),
              ],
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: auth.isLoading ? null : _submitRegistration,
                child: Text(
                  auth.isLoading
                      ? lang.t('ದಯವಿಟ್ಟು ನಿರೀಕ್ಷಿಸಿ...', 'Please wait...')
                      : _otpSent
                          ? lang.t('OTP ದೃಢೀಕರಿಸಿ ಖಾತೆ ತೆರೆಯಿರಿ',
                              'Verify OTP & Create Account')
                          : lang.t('OTP ಕಳುಹಿಸಿ ಮತ್ತು ಖಾತೆ ತೆರೆಯಿರಿ',
                              'Send OTP & Create Account'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
