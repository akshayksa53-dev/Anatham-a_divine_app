import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/config/auth_validation.dart';
import '../../core/services/supabase_service.dart';
import '../../providers/language_provider.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _otpSent = false;
  bool _busy = false;
  bool _hidePass = true;
  bool _hideConfirmPass = true;
  String? _notice;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (!AuthValidation.isValidEmail(_emailCtrl.text)) {
      setState(() => _error = context
          .read<LanguageProvider>()
          .t('ಮಾನ್ಯ ಇಮೇಲ್ ನಮೂದಿಸಿ.', 'Enter a valid email address.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await SupabaseService.sendEmailOtp(
        _emailCtrl.text.trim(),
        shouldCreateUser: false,
      );
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _notice = res['message']?.toString() ?? 'OTP dispatched to your email.';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (!AuthValidation.isValidEmail(_emailCtrl.text)) {
      setState(() => _error = context
          .read<LanguageProvider>()
          .t('ಮಾನ್ಯ ಇಮೇಲ್ ನಮೂದಿಸಿ.', 'Enter a valid email address.'));
      return;
    }
    if (_otpCtrl.text.trim().length < 6) {
      setState(() => _error = 'Enter the 6-digit verification code.');
      return;
    }
    if (_newPassCtrl.text.length < 8) {
      setState(() => _error = 'New password must be at least 8 characters.');
      return;
    }
    if (_newPassCtrl.text != _confirmPassCtrl.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SupabaseService.verifyEmailOtp(
        _emailCtrl.text.trim(),
        _otpCtrl.text.trim(),
      );
      await SupabaseService.resetPassword(
          _emailCtrl.text.trim(), _newPassCtrl.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated! You can sign in now.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
          title: Text(lang.t('ಪಾಸ್‌ವರ್ಡ್ ಮರುಹೊಂದಿಸಿ', 'Reset Password'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                lang.t(
                  'ನಿಮ್ಮ ನೋಂದಾಯಿತ ಇಮೇಲ್‌ಗೆ OTP ಕಳುಹಿಸಿ ಹೊಸ ಪಾಸ್‌ವರ್ಡ್ ಸೆಟ್ ಮಾಡಿ.',
                  'Verify your registered email with an OTP to set a new password.',
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF450A0A)
                        : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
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
              if (_notice != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF451A03)
                        : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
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
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                readOnly: _busy,
                onChanged: (_) {
                  if (_otpSent) {
                    setState(() {
                      _otpSent = false;
                      _otpCtrl.clear();
                      _notice = null;
                      _error = null;
                    });
                  }
                },
                decoration: InputDecoration(
                    labelText: lang.t('ಇಮೇಲ್ ವಿಳಾಸ', 'Registered Email')),
              ),
              const SizedBox(height: 12),
              if (!_otpSent)
                ElevatedButton(
                  onPressed: _busy ? null : _sendOtp,
                  child: Text(_busy
                      ? 'Sending...'
                      : lang.t('OTP ಕಳುಹಿಸಿ', 'Send Email OTP')),
                )
              else ...[
                TextField(
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  maxLength: 6,
                  decoration: InputDecoration(
                      labelText: lang.t('6-ಅಂಕಿಯ OTP', '6-Digit Email OTP')),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _newPassCtrl,
                  obscureText: _hidePass,
                  decoration: InputDecoration(
                    labelText: lang.t('ಹೊಸ ಪಾಸ್‌ವರ್ಡ್', 'New Password'),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidePass = !_hidePass),
                      icon: Icon(
                          _hidePass ? Icons.visibility_off : Icons.visibility),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmPassCtrl,
                  obscureText: _hideConfirmPass,
                  decoration: InputDecoration(
                    labelText:
                        lang.t('ಪಾಸ್‌ವರ್ಡ್ ದೃಢೀಕರಿಸಿ', 'Confirm Password'),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _hideConfirmPass = !_hideConfirmPass),
                      icon: Icon(_hideConfirmPass
                          ? Icons.visibility_off
                          : Icons.visibility),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _busy ? null : _reset,
                  child: Text(_busy
                      ? 'Updating...'
                      : lang.t('ಪಾಸ್‌ವರ್ಡ್ ಬದಲಾಯಿಸಿ',
                          'Verify OTP & Update Password')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
