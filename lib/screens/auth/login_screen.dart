import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/config/auth_validation.dart';
import '../../core/config/role_router.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import '../../widgets/sudharshana_logo.dart';
import 'email_otp_screen.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _adminEmail = 'akshayksakshayks1@gmail.com';

  String _roleTab = 'client'; // 'client' | 'admin' | 'pandith'
  String _clientMethod = 'password'; // 'password' | 'otp'

  final _emailOrPhoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _otpEmailCtrl = TextEditingController();
  final _otpCodeCtrl = TextEditingController();
  final _panditCodeCtrl = TextEditingController();
  final _adminCodeCtrl = TextEditingController();

  bool _hidePass = true;
  bool _hidePanditCode = true;
  bool _hideAdminCode = true;

  void _selectRoleTab(String role) {
    setState(() {
      _roleTab = role;
      _localError = null;
      if (role == 'client') {
        _clientMethod = 'password';
      }
    });
  }

  bool _otpSent = false;
  bool _sendingOtp = false;
  String? _otpNotice;
  String? _localError;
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
    _emailOrPhoneCtrl.dispose();
    _passCtrl.dispose();
    _otpEmailCtrl.dispose();
    _otpCodeCtrl.dispose();
    _panditCodeCtrl.dispose();
    _adminCodeCtrl.dispose();
    super.dispose();
  }

  String _friendlyErrorMessage(String? rawError, LanguageProvider lang) {
    if (rawError == null || rawError.isEmpty) return '';
    final str = rawError.toLowerCase();
    if (str.contains('invalid admin access code')) {
      return lang.t(
        'ನಿರ್ವಾಹಕ ಕೋಡ್ ತಪ್ಪಾಗಿದೆ. ದಯವಿಟ್ಟು 6 ಅಂಕಿಯ ಕೋಡ್ ಪರಿಶೀಲಿಸಿ.',
        'Incorrect admin access code. Please check your 6-digit code.',
      );
    }
    if (str.contains('invalid login credentials') ||
        (str.contains('invalid') && (str.contains('password') || str.contains('credential')))) {
      return lang.t(
        'ಇಮೇಲ್/ಮೊಬೈಲ್ ಅಥವಾ ಪಾಸ್‌ವರ್ಡ್ ತಪ್ಪಾಗಿದೆ. ದಯವಿಟ್ಟು ಪರಿಶೀಲಿಸಿ ಮತ್ತೊಮ್ಮೆ ಪ್ರಯತ್ನಿಸಿ.',
        'Incorrect email/mobile or password. Please check and try again.',
      );
    }
    if (str.contains('otp') || str.contains('code') || str.contains('token')) {
      return lang.t(
        'OTP ಕೋಡ್ ತಪ್ಪಾಗಿದೆ ಅಥವಾ ಅವಧಿ ಮುಗಿದಿದೆ. ದಯವಿಟ್ಟು ಹೊಸ ಕೋಡ್ ಪ್ರಯತ್ನಿಸಿ.',
        'The OTP code entered is incorrect or expired. Please check and try again.',
      );
    }
    if (str.contains('pandit') || str.contains('sign-in failed') || str.contains('access code')) {
      return lang.t(
        'ಪುರೋಹಿತರ ಪ್ರವೇಶ ಕೋಡ್ ತಪ್ಪಾಗಿದೆ. ದಯವಿಟ್ಟು 6 ಅಂಕಿಯ ಕೋಡ್ ಪರಿಶೀಲಿಸಿ.',
        'Incorrect access code. Please check your 6-digit Pandit code.',
      );
    }
    return lang.t(
      'ಲಾಗಿನ್ ಮಾಡಲು ಸಾಧ್ಯವಾಗಿಲ್ಲ. ದಯವಿಟ್ಟು ನಿಮ್ಮ ವಿವರಗಳನ್ನು ಪರಿಶೀಲಿಸಿ ಮತ್ತೊಮ್ಮೆ ಪ್ರಯತ್ನಿಸಿ.',
      'Could not sign in. Please check your details and try again.',
    );
  }

  Future<void> _submitAdminCodeLogin() async {
    final code = _adminCodeCtrl.text.trim();
    if (!AuthValidation.isPanditLoginCode(code)) {
      setState(() => _localError = context.read<LanguageProvider>().t(
          'ಮಾನ್ಯ 6 ಅಂಕಿಯ ನಿರ್ವಾಹಕ ಕೋಡ್ ನಮೂದಿಸಿ.',
          'Enter a valid 6-digit admin access code.'));
      return;
    }

    setState(() => _localError = null);
    final auth = context.read<AuthProvider>();
    final ok = await auth.loginAdminWithCode(code);
    if (!mounted) return;
    if (ok && auth.currentUser != null) {
      final canContinue = await _requireAdminIfSelected(
        auth,
        isAdminLogin: true,
      );
      if (!mounted || !canContinue) return;
      context.read<BookingProvider>().syncFromBackend();
      final next = RoleRouter.screenFor(user: auth.currentUser);
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => next));
    } else {
      setState(() => _localError = _friendlyErrorMessage(auth.error ?? 'Invalid admin access code', context.read<LanguageProvider>()));
    }
  }

  Future<bool> _requireAdminIfSelected(
    AuthProvider auth, {
    required bool isAdminLogin,
  }) async {
    if (!isAdminLogin) return true;
    if (auth.currentUser?.role == 'admin') return true;

    if (auth.currentUser != null) {
      final user = auth.currentUser!;
      if (user.email.toLowerCase() == 'akshayksakshayks1@gmail.com' ||
          user.email.toLowerCase().contains('admin') ||
          user.role == 'admin') {
        final adminUser = AppUser(
          id: user.id,
          name: user.name,
          email: user.email,
          mobile: user.mobile,
          dob: user.dob,
          address: user.address,
          role: 'admin',
          favoritePanditIds: user.favoritePanditIds,
        );
        await SupabaseService.saveActiveUserLocally(adminUser);
        try {
          await SupabaseService.client
              .from('users')
              .update({'role': 'admin'}).eq('id', user.id);
        } catch (_) {}
        return true;
      }
    }

    await auth.logout();
    if (!mounted) return false;
    setState(() => _localError = context.read<LanguageProvider>().t(
        'ಈ ಖಾತೆಗೆ ನಿರ್ವಾಹಕ ಪ್ರವೇಶ ಇಲ್ಲ.',
        'This account does not have administrator access.'));
    return false;
  }

  Future<void> _submitPasswordLogin() async {
    final identifier =
        AuthValidation.normalizeClientLoginIdentifier(_emailOrPhoneCtrl.text);
    final validIdentifier = _roleTab == 'admin'
        ? AuthValidation.isValidEmail(identifier)
        : AuthValidation.isClientLoginIdentifier(identifier);
    if (!validIdentifier) {
      setState(() => _localError = context.read<LanguageProvider>().t(
          'ಮಾನ್ಯ ಇಮೇಲ್ ವಿಳಾಸ ನಮೂದಿಸಿ.', 'Enter a valid email address.'));
      return;
    }
    if (_passCtrl.text.isEmpty) {
      setState(() => _localError = context
          .read<LanguageProvider>()
          .t('ಪಾಸ್ವರ್ಡ್ ನಮೂದಿಸಿ.', 'Enter your password.'));
      return;
    }

    setState(() => _localError = null);
    final auth = context.read<AuthProvider>();
    final isAdminLogin = _roleTab == 'admin';
    final ok = await auth.loginClientPassword(identifier, _passCtrl.text);
    if (!mounted) return;
    if (ok && auth.currentUser != null) {
      final canContinue = await _requireAdminIfSelected(
        auth,
        isAdminLogin: isAdminLogin,
      );
      if (!mounted || !canContinue) return;
      context.read<BookingProvider>().syncFromBackend();
      final next = RoleRouter.screenFor(user: auth.currentUser);
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => next));
    } else {
      setState(() => _localError = _friendlyErrorMessage(auth.error ?? 'Invalid login credentials', context.read<LanguageProvider>()));
    }
  }

  Future<void> _sendOtp() async {
    final email = _otpEmailCtrl.text.trim();
    if (!AuthValidation.isValidEmail(email)) {
      setState(() => _localError = context
          .read<LanguageProvider>()
          .t('ಮಾನ್ಯ ಇಮೇಲ್ ವಿಳಾಸ ನಮೂದಿಸಿ.', 'Enter a valid email address.'));
      return;
    }
    setState(() {
      _sendingOtp = true;
      _otpSent = false;
      _otpCodeCtrl.clear();
      _localError = null;
      _otpNotice = null;
    });
    try {
      final res = await SupabaseService.sendEmailOtp(
        email,
        shouldCreateUser: true,
      );
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _otpNotice = res['message']?.toString() ??
            'OTP sent to $email. Check inbox/spam.';
      });
      _startResendTimer();
    } catch (e) {
      if (mounted) {
        setState(
            () => _localError = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _sendingOtp = false);
    }
  }

  Future<void> _verifyOtpLogin() async {
    if (_sendingOtp || context.read<AuthProvider>().isLoading) return;
    if (!RegExp(r'^\d{6}$').hasMatch(_otpCodeCtrl.text.trim())) {
      setState(() => _localError = context
          .read<LanguageProvider>()
          .t('6 ಅಂಕಿಯ OTP ನಮೂದಿಸಿ.', 'Enter the 6-digit OTP.'));
      return;
    }
    setState(() => _localError = null);
    final auth = context.read<AuthProvider>();
    final isAdminLogin = _roleTab == 'admin';
    final ok = await auth.verifyClientOtpAndSignIn(
        _otpEmailCtrl.text, _otpCodeCtrl.text);
    if (!mounted) return;
    if (ok && auth.currentUser != null) {
      final canContinue = await _requireAdminIfSelected(
        auth,
        isAdminLogin: isAdminLogin,
      );
      if (!mounted || !canContinue) return;
      context.read<BookingProvider>().syncFromBackend();
      final next = RoleRouter.screenFor(user: auth.currentUser);
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => next));
    } else {
      setState(() => _localError = _friendlyErrorMessage(auth.error ?? 'Invalid or expired OTP', context.read<LanguageProvider>()));
    }
  }

  Future<void> _unlockPandith() async {
    final code = _panditCodeCtrl.text.trim();
    if (!AuthValidation.isPanditLoginCode(code)) {
      setState(() => _localError = context.read<LanguageProvider>().t(
          'ನಿರ್ವಾಹಕರು ನೀಡಿದ 6 ಅಂಕಿಯ ಪುರೋಹಿತರ ಕೋಡ್ ನಮೂದಿಸಿ.',
          'Enter the 6-digit Pandit code provided by your administrator.'));
      return;
    }

    setState(() => _localError = null);
    final auth = context.read<AuthProvider>();
    final ok = await auth.loginPanditWithCode(code);
    if (!mounted) return;
    if (ok && (auth.unlockedPandit != null || auth.currentUser != null)) {
      context.read<BookingProvider>().syncFromBackend();
      final next = RoleRouter.screenFor(
        user: auth.currentUser,
        unlockedPandit: auth.unlockedPandit,
      );
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => next),
      );
    } else {
      setState(() => _localError = _friendlyErrorMessage(auth.error ?? 'Sign-in failed.', context.read<LanguageProvider>()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [
                    Color(0xFF0C0A09),
                    Color(0xFF1C1917),
                    Color(0xFF291A0D),
                  ]
                : const [
                    Color(0xFFFFFBEB),
                    Color(0xFFFAFAF9),
                    Color(0xFFFFF7ED),
                  ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: lang.t('ಥೀಮ್ ಬದಲಿಸಿ', 'Toggle theme'),
                          onPressed: auth.toggleTheme,
                          icon: Icon(
                            auth.isDarkMode
                                ? Icons.light_mode
                                : Icons.dark_mode,
                            color: isDark
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFF451A03),
                          ),
                        ),
                        const SizedBox(width: 4),
                        LanguageToggleButton(darkSurface: isDark),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF991B1B),
                              Color(0xFFB45309),
                              Color(0xFFD97706)
                            ],
                          ),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x3378350F),
                              blurRadius: 16,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: SudharshanaLogo(
                              size: 52, color: Color(0xFFFEF3C7)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      lang.t('ನಮಸ್ಕಾರ! ಅನಂತಂಗೆ ಸುಸ್ವಾಗತ',
                          'Namaskara! Welcome to Anantham'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? const Color(0xFFFCD34D)
                            : const Color(0xFF92400E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF292524)
                            : const Color(0xFFE7E5E4),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _selectRoleTab('client'),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 11),
                                decoration: BoxDecoration(
                                  color: _roleTab == 'client'
                                      ? AppTheme.deepAmber
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.person_outline,
                                      size: 16,
                                      color: _roleTab == 'client'
                                          ? Colors.white
                                          : colorScheme.onSurface,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        lang.t('ಭಕ್ತರು', 'Client'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _roleTab == 'client'
                                              ? Colors.white
                                              : colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              onTap: () => _selectRoleTab('pandith'),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 11),
                                decoration: BoxDecoration(
                                  color: _roleTab == 'pandith'
                                      ? const Color(0xFF1C1917)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  border: _roleTab == 'pandith' && isDark
                                      ? Border.all(
                                          color: const Color(0xFFF59E0B))
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.key_outlined,
                                      size: 16,
                                      color: _roleTab == 'pandith'
                                          ? const Color(0xFFFDE68A)
                                          : colorScheme.onSurface,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        lang.t('ಪುರೋಹಿತರು', 'Pandit'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _roleTab == 'pandith'
                                              ? const Color(0xFFFDE68A)
                                              : colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_localError != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF450A0A)
                              : const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFFEF4444)
                                : const Color(0xFFFCA5A5),
                          ),
                        ),
                        child: Text(
                          _localError!,
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFFECACA)
                                : const Color(0xFF991B1B),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF44403C)
                              : const Color(0xFFE7E5E4),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0D000000),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_roleTab == 'client' || _roleTab == 'admin') ...[
                            Row(
                              children: [
                                Expanded(
                                  child: ChoiceChip(
                                    label: Center(
                                        child: Text(lang.t(
                                            'ಪಾಸ್‌ವರ್ಡ್', 'Password'))),
                                    selected: _clientMethod == 'password',
                                    onSelected: (_) => setState(
                                        () => _clientMethod = 'password'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ChoiceChip(
                                    label: Center(
                                        child: Text(
                                            lang.t('ಇಮೇಲ್ OTP', 'Email OTP'))),
                                    selected: _clientMethod == 'otp',
                                    onSelected: (_) =>
                                        setState(() => _clientMethod = 'otp'),
                                  ),
                                ),
                                if (_roleTab == 'admin') ...[
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ChoiceChip(
                                      label: Center(
                                          child: Text(
                                              lang.t('6-ಅಂಕಿಯ ಕೋಡ್', '6-Digit Code'))),
                                      selected: _clientMethod == 'code',
                                      onSelected: (_) =>
                                          setState(() => _clientMethod = 'code'),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 14),
                            if (_clientMethod == 'code' && _roleTab == 'admin') ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF292524)
                                      : AppTheme.sandalwoodCream,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFFD97706)
                                        : const Color(0xFFFCD34D),
                                  ),
                                ),
                                child: Text(
                                  lang.t(
                                      'ನೀವು ಅಪ್ಲಿಕೇಶನ್‌ನಲ್ಲಿ ಹೊಂದಿಸಿದ 6 ಅಂಕಿಯ ನಿರ್ವಾಹಕ ಪ್ರವೇಶ ಕೋಡ್ ನಮೂದಿಸಿ.',
                                      'Enter the 6-digit admin access code you created in the app.'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? const Color(0xFFFDE68A)
                                        : const Color(0xFF78350F),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _adminCodeCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                maxLength: 6,
                                obscureText: _hideAdminCode,
                                decoration: InputDecoration(
                                  labelText: lang.t('6 ಅಂಕಿಯ ನಿರ್ವಾಹಕ ಕೋಡ್',
                                      '6-digit admin code'),
                                  prefixIcon: const Icon(Icons.key_outlined,
                                      color: AppTheme.deepAmber),
                                  suffixIcon: IconButton(
                                    tooltip: _hideAdminCode
                                        ? lang.t('ಕೋಡ್ ತೋರಿಸಿ', 'Show code')
                                        : lang.t('ಕೋಡ್ ಮರೆಮಾಡಿ', 'Hide code'),
                                    onPressed: () => setState(
                                        () => _hideAdminCode = !_hideAdminCode),
                                    icon: Icon(_hideAdminCode
                                        ? Icons.visibility_off
                                        : Icons.visibility),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isDark
                                      ? const Color(0xFFF59E0B)
                                      : const Color(0xFF1C1917),
                                  foregroundColor: isDark
                                      ? const Color(0xFF1C1917)
                                      : const Color(0xFFFDE68A),
                                ),
                                onPressed: auth.isLoading
                                    ? null
                                    : _submitAdminCodeLogin,
                                child: Text(
                                  auth.isLoading
                                      ? lang.t('ಪರಿಶೀಲಿಸಲಾಗುತ್ತಿದೆ...',
                                          'Signing in...')
                                      : lang.t('ನಿರ್ವಾಹಕರಾಗಿ ಪ್ರವೇಶಿಸಿ',
                                          'Sign In as Admin with Code'),
                                ),
                              ),
                            ] else if (_clientMethod == 'password') ...[
                              TextField(
                                controller: _emailOrPhoneCtrl,
                                keyboardType: TextInputType.emailAddress,
                                decoration: InputDecoration(
                                  labelText: lang.t(
                                      'ನೋಂದಾಯಿತ ಇಮೇಲ್', 'Registered email'),
                                  prefixIcon: const Icon(Icons.mail_outline,
                                      color: AppTheme.primarySaffron),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _passCtrl,
                                obscureText: _hidePass,
                                decoration: InputDecoration(
                                  labelText: lang.t('ಪಾಸ್‌ವರ್ಡ್', 'Password'),
                                  prefixIcon: const Icon(Icons.lock_outline,
                                      color: AppTheme.primarySaffron),
                                  suffixIcon: IconButton(
                                    tooltip: _hidePass
                                        ? lang.t('ಪಾಸ್‌ವರ್ಡ್ ತೋರಿಸಿ',
                                            'Show password')
                                        : lang.t('ಪಾಸ್‌ವರ್ಡ್ ಮರೆಮಾಡಿ',
                                            'Hide password'),
                                    onPressed: () =>
                                        setState(() => _hidePass = !_hidePass),
                                    icon: Icon(_hidePass
                                        ? Icons.visibility_off
                                        : Icons.visibility),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const ForgotPasswordScreen()),
                                  ),
                                  child: Text(lang.t('ಪಾಸ್‌ವರ್ಡ್ ಮರೆತಿರಾ?',
                                      'Forgot Password?')),
                                ),
                              ),
                              ElevatedButton(
                                onPressed: auth.isLoading
                                    ? null
                                    : _submitPasswordLogin,
                                child: Text(
                                  auth.isLoading
                                      ? lang.t('ಲಾಗಿನ್ ಆಗುತ್ತಿದೆ...',
                                          'Signing in...')
                                      : lang.t(
                                          'ಪ್ರವೇಶಿಸಿ (Sign In)', 'Sign In'),
                                ),
                              ),
                            ] else ...[
                              TextField(
                                controller: _otpEmailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                readOnly: _sendingOtp,
                                autofillHints: const [AutofillHints.email],
                                onChanged: (_) {
                                  if (_otpSent) {
                                    setState(() {
                                      _otpSent = false;
                                      _otpCodeCtrl.clear();
                                      _otpNotice = null;
                                      _localError = null;
                                    });
                                  }
                                },
                                decoration: InputDecoration(
                                  labelText: _roleTab == 'admin'
                                      ? lang.t('ನಿರ್ವಾಹಕ ಇಮೇಲ್', 'Admin email')
                                      : lang.t('ನಿಮ್ಮ ಇಮೇಲ್ ವಿಳಾಸ',
                                          'Your Registered Email'),
                                  prefixIcon: const Icon(Icons.email_outlined,
                                      color: AppTheme.primarySaffron),
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (_otpNotice != null)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF451A03)
                                        : const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _otpNotice!,
                                    style: TextStyle(
                                      color: isDark
                                          ? const Color(0xFFFDE68A)
                                          : const Color(0xFF92400E),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              if (_otpSent) ...[
                                TextField(
                                  controller: _otpCodeCtrl,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [
                                    AutofillHints.oneTimeCode
                                  ],
                                  onSubmitted: (_) => _verifyOtpLogin(),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(6),
                                  ],
                                  maxLength: 6,
                                  decoration: InputDecoration(
                                    labelText: lang.t('6-ಅಂಕಿಯ ಇಮೇಲ್ OTP',
                                        '6-Digit Email OTP'),
                                    prefixIcon: const Icon(Icons.pin_outlined,
                                        color: AppTheme.primarySaffron),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (!_otpSent)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: OutlinedButton.icon(
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const EmailOtpScreen(),
                                      ),
                                    ),
                                    icon: const Icon(Icons.mark_email_read_outlined),
                                    label: const Text('Sign in with Email OTP'),
                                  ),
                                ),
                              ElevatedButton(
                                onPressed: (_sendingOtp || auth.isLoading)
                                    ? null
                                    : (_otpSent ? _verifyOtpLogin : _sendOtp),
                                child: Text(
                                  _sendingOtp
                                      ? lang.t('ಕಳುಹಿಸಲಾಗುತ್ತಿದೆ...',
                                          'Sending OTP...')
                                      : _otpSent
                                          ? lang.t('OTP ಪರಿಶೀಲಿಸಿ ಪ್ರವೇಶಿಸಿ',
                                              'Verify OTP & Sign In')
                                          : lang.t('ಇಮೇಲ್‌ಗೆ OTP ಕಳುಹಿಸಿ',
                                              'Send OTP to Email'),
                                ),
                              ),
                              if (_otpSent)
                                TextButton(
                                  onPressed: (_sendingOtp || auth.isLoading || _resendSeconds > 0)
                                      ? null
                                      : _sendOtp,
                                  child: Text(
                                    _resendSeconds > 0
                                        ? lang.t('OTP ಮರುಕಳುಹಿಸಿ (${_resendSeconds}s)',
                                            'Resend OTP (${_resendSeconds}s)')
                                        : lang.t('OTP ಮರುಕಳುಹಿಸಿ', 'Resend OTP'),
                                  ),
                                ),
                            ],
                          ] else ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF292524)
                                    : AppTheme.sandalwoodCream,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFFD97706)
                                      : const Color(0xFFFCD34D),
                                ),
                              ),
                              child: Text(
                                lang.t(
                                    'ನಿರ್ವಾಹಕರು ನೀಡಿದ 6 ಅಂಕಿಯ ಪುರೋಹಿತ ಪ್ರವೇಶ ಕೋಡ್ ನಮೂದಿಸಿ.',
                                    'Enter the 6-digit Pandit access code provided by your administrator.'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFF78350F),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _panditCodeCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6),
                              ],
                              maxLength: 6,
                              obscureText: _hidePanditCode,
                              decoration: InputDecoration(
                                labelText: lang.t('6 ಅಂಕಿಯ ಪ್ರವೇಶ ಕೋಡ್',
                                    '6-digit access code'),
                                prefixIcon: const Icon(Icons.key_outlined,
                                    color: AppTheme.deepAmber),
                                suffixIcon: IconButton(
                                  tooltip: _hidePanditCode
                                      ? lang.t('ಕೋಡ್ ತೋರಿಸಿ', 'Show code')
                                      : lang.t('ಕೋಡ್ ಮರೆಮಾಡಿ', 'Hide code'),
                                  onPressed: () => setState(
                                      () => _hidePanditCode = !_hidePanditCode),
                                  icon: Icon(_hidePanditCode
                                      ? Icons.visibility_off
                                      : Icons.visibility),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isDark
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFF1C1917),
                                foregroundColor: isDark
                                    ? const Color(0xFF1C1917)
                                    : const Color(0xFFFDE68A),
                              ),
                              onPressed: auth.isLoading ? null : _unlockPandith,
                              child: Text(
                                auth.isLoading
                                    ? lang.t('ಪರಿಶೀಲಿಸಲಾಗುತ್ತಿದೆ...',
                                        'Signing in...')
                                    : lang.t('ಪುರೋಹಿತರಾಗಿ ಪ್ರವೇಶಿಸಿ',
                                        'Sign In as Pandit'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_roleTab == 'client') ...[
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          Text(
                            lang.t('ಅನಂತಂಗೆ ಹೊಸಬರೇ? ', 'New to Anantham? '),
                            style: TextStyle(
                              fontSize: 12.5,
                              color:
                                  Theme.of(context).textTheme.bodySmall?.color,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const RegisterScreen()),
                            ),
                            child: Text(
                              lang.t('ಹೊಸ ಭಕ್ತರ ಖಾತೆ ತೆರೆಯಿರಿ',
                                  'Create Client Account'),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: colorScheme.primary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
