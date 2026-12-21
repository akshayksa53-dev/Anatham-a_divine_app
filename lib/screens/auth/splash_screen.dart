import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/config/role_router.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../../widgets/sudharshana_logo.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _navigationTimer = Timer(const Duration(milliseconds: 1100), _navigate);
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    super.dispose();
  }

  Future<void> _navigate() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    if (auth.isLoading) {
      await Future.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
    }

    final target = RoleRouter.screenFor(
      user: auth.currentUser,
      unlockedPandit: auth.unlockedPandit,
    );
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => target));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.headerDarkStart, AppTheme.headerDarkAmber],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SudharshanaLogo(size: 82, color: Color(0xFFFBBF24)),
              const SizedBox(height: 20),
              Text(
                lang.t('ಅನಂತಂ', 'ANANTHAM'),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                lang.t('ವೈದಿಕ ಪೂಜಾ ಸೇವೆಗಳ ಸ್ಮಾರ್ಟ್ ವೇದಿಕೆ',
                    'Smart Digital Assistant for Pooja Services'),
                style: const TextStyle(fontSize: 12, color: Color(0xFFFDE68A)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
