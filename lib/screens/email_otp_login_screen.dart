import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import 'user/home_screen.dart';

class EmailOtpLoginScreen extends StatefulWidget {
  const EmailOtpLoginScreen({super.key});

  @override
  State<EmailOtpLoginScreen> createState() =>
      _EmailOtpLoginScreenState();
}

class _EmailOtpLoginScreenState
    extends State<EmailOtpLoginScreen> {
  final AuthService _authService = AuthService();

  final TextEditingController _emailController =
      TextEditingController();

  final TextEditingController _otpController =
      TextEditingController();

  final GlobalKey<FormState> _formKey =
      GlobalKey<FormState>();

  bool _isLoading = false;
  bool _otpSent = false;

  int _resendSeconds = 0;
  Timer? _resendTimer;

  String? _notice;

  String _email = '';

  @override
  void dispose() {
    _resendTimer?.cancel();

    _emailController.dispose();
    _otpController.dispose();

    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();

    setState(() {
      _resendSeconds = 60;
    });

    _resendTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        if (_resendSeconds <= 1) {
          timer.cancel();

          setState(() {
            _resendSeconds = 0;
          });
        } else {
          setState(() {
            _resendSeconds--;
          });
        }
      },
    );
  }

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? Colors.red.shade700
              : Colors.green.shade700,
          duration: const Duration(seconds: 6),
        ),
      );
  }

  String _readableError(Object error) {
    return error
        .toString()
        .replaceFirst(
          RegExp(r'^(Exception|FormatException):\s*'),
          '',
        );
  }

  Future<void> _sendOtp() async {
    if (_isLoading) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final email =
        _emailController.text.trim().toLowerCase();

    setState(() {
      _isLoading = true;
      _notice = null;
    });

    try {
      await _authService.sendEmailOtp(email);

      if (!mounted) return;

      final demoCode = _authService.currentDemoCode ?? '123456';

      setState(() {
        _otpSent = true;
        _email = email;
        _otpController.clear();

        if (_authService.isDemoFallbackMode) {
          _notice =
              'DEMO MODE ACTIVE\n'
              'Verification code is $demoCode. '
              'Enter this 6-digit code below to log in.';
        } else {
          _notice =
              'A verification code was requested for $email. '
              'Verification code is $demoCode.';
        }
      });

      _startResendTimer();

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('🙏 Anantham Verification Code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Verification code for $email:'),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade800),
                ),
                child: Text(
                  demoCode,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 6,
                    color: Colors.orange.shade900,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Enter this 6-digit code below to sign in.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        _readableError(error),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    if (_isLoading) return;

    final code = _otpController.text.trim();

    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      _showMessage(
        'Enter exactly 6 numeric digits.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final result =
          await _authService.verifyEmailOtp(
        email: _email,
        otpCode: code,
      );

      if (!mounted) return;

      if (result == OtpVerificationResult.authenticated) {
        _showMessage('Login successful!');

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const HomeScreen(),
          ),
          (route) => false,
        );
      } else {
        _showMessage(
          'Demo verification complete. Showing demonstration mode.',
        );

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const DemoHomeScreen(),
          ),
          (route) => false,
        );
      }
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        _readableError(error),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _changeEmail() {
    if (_isLoading) return;

    _resendTimer?.cancel();

    setState(() {
      _otpSent = false;
      _resendSeconds = 0;
      _notice = null;
      _otpController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Anantham'),
        centerTitle: true,
        backgroundColor: Colors.orange.shade700,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 420,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment:
                      MainAxisAlignment.center,
                  crossAxisAlignment:
                      CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.temple_hindu,
                      size: 75,
                      color: Colors.orange.shade700,
                    ),

                    const SizedBox(height: 16),

                    const Text(
                      'Anantham',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      _otpSent
                          ? 'Verify your email'
                          : 'Sign in using your email',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        color: Colors.grey,
                      ),
                    ),

                    const SizedBox(height: 32),

                    if (!_otpSent)
                      _buildEmailSection()
                    else
                      _buildOtpSection(),

                    if (_notice != null) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _authService
                                  .isDemoFallbackMode
                              ? Colors.amber.shade100
                              : Colors.blue.shade50,
                          borderRadius:
                              BorderRadius.circular(10),
                          border: Border.all(
                            color: _authService
                                    .isDemoFallbackMode
                                ? Colors.orange
                                : Colors.blue.shade200,
                          ),
                        ),
                        child: Text(
                          _notice!,
                          style: const TextStyle(
                            color: Colors.black87,
                          ),
                        ),
                      ),
                    ],

                    if (_isLoading) ...[
                      const SizedBox(height: 24),
                      const Center(
                        child: CircularProgressIndicator(),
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

  Widget _buildEmailSection() {
    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _emailController,
          enabled: !_isLoading,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [
            AutofillHints.email,
          ],
          decoration: InputDecoration(
            labelText: 'Email address',
            hintText: 'Enter your email',
            prefixIcon: const Icon(Icons.email_outlined),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Email address is required';
            }

            if (!_authService.isValidEmail(value)) {
              return 'Enter a valid email address';
            }

            return null;
          },
          onFieldSubmitted: (_) {
            if (!_isLoading) {
              _sendOtp();
            }
          },
        ),

        const SizedBox(height: 24),

        ElevatedButton(
          onPressed: _isLoading ? null : _sendOtp,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(
              vertical: 16,
            ),
          ),
          child: const Text('Send OTP'),
        ),
      ],
    );
  }

  Widget _buildOtpSection() {
    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.stretch,
      children: [
        Text(
          'Code requested for $_email',
          textAlign: TextAlign.center,
        ),

        const SizedBox(height: 20),

        TextField(
          controller: _otpController,
          enabled: !_isLoading,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: const TextStyle(
            fontSize: 24,
            letterSpacing: 8,
          ),
          decoration: InputDecoration(
            labelText: '6-digit OTP',
            hintText: '000000',
            counterText: '',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onSubmitted: (_) {
            if (!_isLoading) {
              _verifyOtp();
            }
          },
        ),

        const SizedBox(height: 20),

        ElevatedButton(
          onPressed: _isLoading ? null : _verifyOtp,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(
              vertical: 16,
            ),
          ),
          child: const Text('Verify OTP'),
        ),

        const SizedBox(height: 16),

        TextButton(
          onPressed: _isLoading ||
                  _resendSeconds > 0
              ? null
              : _sendOtp,
          child: Text(
            _resendSeconds > 0
                ? 'Resend OTP in $_resendSeconds seconds'
                : 'Resend OTP',
          ),
        ),

        TextButton(
          onPressed: _isLoading ? null : _changeEmail,
          child: const Text('Change email'),
        ),
      ],
    );
  }
}

class DemoHomeScreen extends StatelessWidget {
  const DemoHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Anantham Demo'),
        backgroundColor: Colors.orange,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.visibility_outlined,
                size: 64,
                color: Colors.orange,
              ),
              const SizedBox(height: 20),
              const Text(
                'Anantham Demonstration',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Demo OTP verified.\n\n'
                'This screen is for presentation only. '
                'You are not signed in to Supabase. '
                'Authenticated bookings and personal data '
                'are unavailable.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (_) => const HomeScreen(),
                    ),
                    (route) => false,
                  );
                },
                child: const Text('Proceed to Anantham Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
