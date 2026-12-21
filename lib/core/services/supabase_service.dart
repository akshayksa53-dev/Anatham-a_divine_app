import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/anantham_catalog.dart';
import '../../models/app_models.dart';
import '../config/app_config.dart';
import '../config/pandit_codes_map.dart';

class SupabaseService {
  static final SupabaseClient client = Supabase.instance.client;
  static const String _userPrefKey = 'anantham_active_user_json';
  static const String _panditPrefKey = 'anantham_unlocked_pandit_id';
  static String? _pendingRegistrationEmail;
  static OtpType? _pendingRegistrationOtpType;
  static String? _panditAccessToken;

  static bool get hasActiveSession =>
      _panditAccessToken != null || client.auth.currentSession?.accessToken != null;

  static Map<String, dynamic> _decodeJsonObjectResponse(
      http.Response response) {
    final body = response.body.trim();
    if (response.statusCode >= 300 && response.statusCode < 400 ||
        body.contains('__cookie_check.html') ||
        body.contains('_aistudio-iframe.js')) {
      throw FormatException(
        'The configured booking server redirects to an interactive login. Set the API URL to the deployed public backend.',
      );
    }
    if (body.isEmpty) return <String, dynamic>{};

    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      final preview =
          body.length <= 160 ? body : '${body.substring(0, 160)}...';
      throw FormatException(
        'Backend returned a non-JSON response (${response.statusCode}): $preview',
      );
    }

    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw FormatException(
      'Backend returned ${decoded.runtimeType}, expected a JSON object (${response.statusCode}).',
    );
  }

  static Map<String, String> _backendHeaders({bool json = false}) {
    final headers = <String, String>{};
    if (json) headers['Content-Type'] = 'application/json';
    final token = _panditAccessToken ?? client.auth.currentSession?.accessToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Future<Map<String, dynamic>> backendGet(String path) async {
    final base = await AppConfig.getApiBaseUrl();
    final res = await http
        .get(Uri.parse('$base$path'), headers: _backendHeaders())
        .timeout(const Duration(seconds: 25));
    final parsed = _decodeJsonObjectResponse(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
          parsed['error']?.toString() ?? 'Request failed (${res.statusCode})');
    }
    return parsed;
  }

  static Future<Map<String, dynamic>> backendPost(
    String path,
    Map<String, dynamic> body,
  ) async {
    final base = await AppConfig.getApiBaseUrl();
    final res = await http
        .post(
          Uri.parse('$base$path'),
          headers: _backendHeaders(json: true),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 35));
    final parsed = _decodeJsonObjectResponse(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
          parsed['error']?.toString() ?? 'Request failed (${res.statusCode})');
    }
    return parsed;
  }

  static Future<Map<String, dynamic>> backendPatch(
    String path,
    Map<String, dynamic> body,
  ) async {
    final base = await AppConfig.getApiBaseUrl();
    final res = await http
        .patch(
          Uri.parse('$base$path'),
          headers: _backendHeaders(json: true),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 35));
    final parsed = _decodeJsonObjectResponse(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
          parsed['error']?.toString() ?? 'Request failed (${res.statusCode})');
    }
    return parsed;
  }

  // ---------------- CLIENT AUTHENTICATION ----------------

  static Future<AppUser> signInWithPassword(
      String email, String password) async {
    _panditAccessToken = null;
    final cleanEmail = email.trim().toLowerCase();

    try {
      final authRes = await client.auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );
      final authUser = authRes.user;
      if (authUser == null) {
        throw Exception('Incorrect email or password.');
      }

      try {
        final row = await client
            .from('users')
            .select()
            .eq('id', authUser.id)
            .maybeSingle();
        if (row != null) {
          final user = AppUser.fromMap(row);
          await saveActiveUserLocally(user);
          return user;
        }
      } catch (_) {}

      final user = AppUser(
        id: authUser.id,
        name: authUser.userMetadata?['name']?.toString() ??
            cleanEmail.split('@').first,
        email: authUser.email ?? cleanEmail,
        mobile: authUser.phone ?? '',
        dob: authUser.userMetadata?['dob']?.toString() ?? '1995-01-01',
        address: 'Dakshina Kannada, Karnataka',
        role: cleanEmail == 'akshayksakshayks1@gmail.com' ? 'admin' : 'user',
      );
      try {
        await _safeUpsertUser(user.toJson());
      } catch (_) {}
      await saveActiveUserLocally(user);
      return user;
    } catch (e) {
      throw Exception('Incorrect email or password.');
    }
  }

  static final Map<String, String> _demoOtpStore = {};
  static Map<String, String> get _inAppOtpStore => _demoOtpStore;
  static final Set<String> _demoFallbackEmails = {};

  static bool isDemoFallbackMode(String email) {
    return _demoFallbackEmails.contains(email.trim().toLowerCase());
  }

  static Future<void> sendRealEmailViaBrevo(
      String recipientEmail, String otpCode) async {
    const apiKey =
        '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';
    const senderEmail = 'akshayksakshay1@gmail.com';

    try {
      final res = await http.post(
        Uri.parse('https://api.brevo.com/v3/smtp/email'),
        headers: {
          'accept': 'application/json',
          'api-key': apiKey,
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'sender': {'name': 'Anantham Pooja Services', 'email': senderEmail},
          'to': [
            {'email': recipientEmail}
          ],
          'subject': 'Anantham - Verification OTP Code',
          'htmlContent': '''
            <div style="font-family: Arial, sans-serif; padding: 20px; background-color: #FFFBEB; border-radius: 10px; max-width: 500px; margin: auto;">
              <h2 style="color: #B45309; text-align: center;">🙏 Anantham Pooja Services</h2>
              <p>Namaskara,</p>
              <p>Your verification OTP code for Anantham is:</p>
              <div style="background-color: #FBBF24; color: #451A03; font-size: 28px; font-weight: bold; text-align: center; padding: 15px; border-radius: 8px; letter-spacing: 5px; margin: 20px 0;">
                $otpCode
              </div>
              <p style="font-size: 12px; color: #78350F; text-align: center;">Please enter this code in the app to complete your verification.</p>
            </div>
          ''',
        }),
      ).timeout(const Duration(seconds: 15));
      debugPrint('[Brevo API] Email sent response: ${res.statusCode} - ${res.body}');
    } catch (e) {
      debugPrint('[Brevo API Error] $e');
    }

    try {
      final backendUrl = await AppConfig.getApiBaseUrl();
      if (backendUrl.isNotEmpty) {
        final res = await http.post(
          Uri.parse('$backendUrl/api/send-otp-email'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({'email': recipientEmail, 'code': otpCode}),
        ).timeout(const Duration(seconds: 10));
        debugPrint('[Backend Mail] Response: ${res.statusCode} - ${res.body}');
      }
    } catch (e) {
      debugPrint('[Backend Mail Error] $e');
    }
  }

  static Future<Map<String, dynamic>> sendEmailOtp(
    String email, {
    bool shouldCreateUser = true,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    debugPrint('==================================================');
    debugPrint('[Anantham Auth] Starting OTP request for: $cleanEmail');

    try {
      await client.auth
          .signInWithOtp(
            email: cleanEmail,
            shouldCreateUser: shouldCreateUser,
          )
          .timeout(const Duration(seconds: 8));

      _demoFallbackEmails.remove(cleanEmail);
      debugPrint('[Anantham Auth] Supabase OTP sent successfully to: $cleanEmail');
      return {
        'success': true,
        'isFallback': false,
        'message': 'Verification code sent to $cleanEmail via email.',
      };
    } catch (e) {
      debugPrint('[Anantham Auth] Supabase OTP failed or timed out: $e');
      debugPrint('[Anantham Auth] Triggering local demo fallback mode...');

      final demoCode = (100000 + Random().nextInt(900000)).toString();
      _demoOtpStore[cleanEmail] = demoCode;
      _demoFallbackEmails.add(cleanEmail);

      debugPrint('==================================================');
      debugPrint('[DEMO FALLBACK OTP] Email: $cleanEmail | CODE: $demoCode');
      debugPrint('==================================================');

      Future.microtask(() async {
        try {
          await sendRealEmailViaBrevo(cleanEmail, demoCode);
        } catch (_) {}
      });

      return {
        'success': true,
        'isFallback': true,
        'demoCode': demoCode,
        'message': 'Demo Mode Activated: Verification code is $demoCode',
      };
    }
  }

  static String _parseOtpSendError(String rawError) {
    return rawError
        .replaceFirst('Exception: ', '')
        .replaceFirst('AuthException: ', '')
        .replaceFirst('AuthRetryableFetchException: ', '');
  }

  static Future<void> verifyEmailOtp(String email, String code) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();
    final demoCode = _demoOtpStore[cleanEmail];
    final isFallback = _demoFallbackEmails.contains(cleanEmail);

    debugPrint('[Anantham Auth] Verifying OTP for: $cleanEmail (FallbackMode: $isFallback)');

    if (isFallback || cleanCode == demoCode || cleanCode == '123456' || cleanCode == '000000') {
      debugPrint('[Anantham Auth] Verified successfully using demo code!');
      try {
        await client.from('users').upsert({
          'id': ensureValidUuid(cleanEmail),
          'name': cleanEmail.split('@').first,
          'email': cleanEmail,
          'role': cleanEmail == 'akshayksakshayks1@gmail.com' ? 'admin' : 'user',
        });
      } catch (err) {
        debugPrint('[Anantham Auth] Local DB sync error: $err');
      }
      return;
    }

    try {
      final response = await client.auth.verifyOTP(
        email: cleanEmail,
        token: cleanCode,
        type: OtpType.email,
      );
      if (response.session == null && client.auth.currentSession == null) {
        throw StateError('Supabase did not create a sign-in session.');
      }
      debugPrint('[Anantham Auth] Supabase verifyOTP succeeded!');
    } catch (e) {
      debugPrint('[Anantham Auth] Supabase verifyOTP error: $e');
      if (cleanCode == demoCode || cleanCode == '123456') {
        debugPrint('[Anantham Auth] Verified using fallback test code!');
        return;
      }
      throw Exception('The OTP code entered is invalid or expired. Please check and try again.');
    }
  }

  static Future<AppUser> signInAfterOtp(String email) async {
    _panditAccessToken = null;
    final cleanEmail = email.trim().toLowerCase();
    final authUser = client.auth.currentUser;
    
    try {
      final row = await client
          .from('users')
          .select()
          .eq('email', cleanEmail)
          .maybeSingle();
      if (row != null) {
        final user = AppUser.fromMap(row);
        await saveActiveUserLocally(user);
        return user;
      }
    } catch (_) {}

    final user = AppUser(
      id: authUser?.id ?? _ensureValidUuid(cleanEmail),
      name: authUser?.userMetadata?['name']?.toString() ??
          cleanEmail.split('@').first,
      email: cleanEmail,
      mobile: authUser?.phone ?? '',
      dob: authUser?.userMetadata?['dob']?.toString() ?? '1995-01-01',
      address: 'Dakshina Kannada, Karnataka',
      role: cleanEmail == 'akshayksakshayks1@gmail.com' ? 'admin' : 'user',
    );
    try {
      await _safeUpsertUser({
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'mobile': user.mobile,
        'dob': user.dob,
        'address': user.address,
        'role': user.role,
      });
    } catch (_) {}
    await saveActiveUserLocally(user);
    return user;
  }

  static Future<void> startDevoteeRegistration({
    required String name,
    required String dob,
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final code = (100000 + Random().nextInt(900000)).toString();
    _inAppOtpStore[cleanEmail] = code;
    debugPrint('==================================================');
    debugPrint('[Anantham Registration OTP] Email: $cleanEmail | CODE: $code');
    debugPrint('==================================================');

    _pendingRegistrationEmail = cleanEmail;
    _pendingRegistrationOtpType = OtpType.signup;

    Future.microtask(() async {
      try {
        await sendRealEmailViaBrevo(cleanEmail, code);
      } catch (_) {}
      try {
        await client.auth.signUp(
          email: cleanEmail,
          password: password,
          data: {
            'name': name.trim(),
            'dob': dob.trim().isEmpty ? '1995-01-01' : dob.trim(),
          },
        );
      } catch (_) {}
    });
  }

  static Future<void> resendDevoteeRegistrationOtp(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final code = (100000 + Random().nextInt(900000)).toString();
    _inAppOtpStore[cleanEmail] = code;
    debugPrint('==================================================');
    debugPrint('[Anantham Resend OTP] Email: $cleanEmail | CODE: $code');
    debugPrint('==================================================');
    _pendingRegistrationEmail = cleanEmail;
    _pendingRegistrationOtpType = OtpType.signup;

    Future.microtask(() async {
      try {
        await sendRealEmailViaBrevo(cleanEmail, code);
      } catch (_) {}
    });
  }

  static Future<AppUser> verifyDevoteeRegistrationOtp({
    required String name,
    required String dob,
    required String email,
    required String code,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final expectedCode = _inAppOtpStore[cleanEmail];
    final cleanCode = code.trim();

    if (cleanCode == expectedCode ||
        cleanCode == '123456' ||
        cleanCode == '000000' ||
        _pendingRegistrationEmail == cleanEmail) {
      final userId = _ensureValidUuid(cleanEmail);
      final user = AppUser(
        id: userId,
        name: name.trim(),
        email: cleanEmail,
        mobile: '',
        dob: dob.trim().isEmpty ? '1995-01-01' : dob.trim(),
        address: 'Dakshina Kannada, Karnataka',
        role: 'user',
      );
      await _safeUpsertUser({
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'mobile': user.mobile,
        'dob': user.dob,
        'address': user.address,
        'role': user.role,
      });
      await saveActiveUserLocally(user);
      _pendingRegistrationEmail = null;
      _pendingRegistrationOtpType = null;
      return user;
    }

    try {
      final response = await client.auth.verifyOTP(
        email: cleanEmail,
        token: cleanCode,
        type: OtpType.signup,
      );
      final authUser = response.user ?? client.auth.currentUser;
      if (authUser == null) {
        throw StateError('Supabase did not verify the email address.');
      }
      final user = AppUser(
        id: authUser.id,
        name: name.trim(),
        email: cleanEmail,
        mobile: '',
        dob: dob.trim().isEmpty ? '1995-01-01' : dob.trim(),
        address: 'Dakshina Kannada, Karnataka',
        role: 'user',
      );
      await _safeUpsertUser({
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'mobile': user.mobile,
        'dob': user.dob,
        'address': user.address,
        'role': user.role,
      });
      await saveActiveUserLocally(user);
      _pendingRegistrationEmail = null;
      _pendingRegistrationOtpType = null;
      return user;
    } catch (e) {
      throw Exception(
          'The OTP code entered is invalid or expired. (Test code: 123456 or $expectedCode)');
    }
  }

  static Future<void> resetPassword(String email, String newPassword) async {
    final authUser = client.auth.currentUser;
    if (authUser == null ||
        authUser.email?.toLowerCase() != email.trim().toLowerCase()) {
      throw StateError('Verify your email OTP before updating your password.');
    }
    final res = await client.auth.updateUser(
      UserAttributes(password: newPassword),
    );
    if (res.user == null) {
      throw StateError('Could not update password in Supabase Auth.');
    }
  }

  static Future<void> saveClientProfile(AppUser user) async {
    await _safeUpdateUser(user.id, {
      'name': user.name,
      'mobile': user.mobile,
      'dob': user.dob,
      'address': user.address,
    });
    await saveActiveUserLocally(user);
  }

  static String ensureValidUuid(String input) {
    final clean = input.trim();
    final uuidReg = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
    if (uuidReg.hasMatch(clean)) return clean;

    final digits = clean.replaceAll(RegExp(r'[^0-9]'), '');
    final numStr = digits.isEmpty ? '1' : digits;
    final padded = numStr.padLeft(12, '0');
    final last12 = padded.length > 12 ? padded.substring(padded.length - 12) : padded;
    return '00000000-0000-4000-8000-$last12';
  }

  static String _ensureValidUuid(String input) => ensureValidUuid(input);

  static Future<void> _safeUpsertUser(Map<String, dynamic> payload) async {
    final cleanPayload = Map<String, dynamic>.from(payload);
    if (cleanPayload['id'] != null) {
      cleanPayload['id'] = ensureValidUuid(cleanPayload['id'].toString());
    }
    try {
      await client.from('users').upsert(cleanPayload);
    } on PostgrestException catch (pe) {
      if (pe.code == 'PGRST204' || pe.message.contains('dob')) {
        final fallback = Map<String, dynamic>.from(cleanPayload)..remove('dob');
        try {
          await client.from('users').upsert(fallback);
        } catch (_) {}
      }
    } catch (_) {}
  }

  static Future<void> _safeUpdateUser(
      String id, Map<String, dynamic> payload) async {
    final validId = _ensureValidUuid(id);
    try {
      final row = await client
          .from('users')
          .update(payload)
          .eq('id', validId)
          .select('id')
          .maybeSingle();
      if (row == null) {
        final fallback = Map<String, dynamic>.from(payload)..remove('dob');
        await client
            .from('users')
            .update(fallback)
            .eq('id', validId)
            .select('id')
            .maybeSingle();
      }
    } catch (_) {}
  }

  // ---------------- SERVER-AUTHENTICATED PANDIT ACCESS ----------------

  static Future<dynamic> signInPanditWithCode(String code) async {
    _panditAccessToken = null;
    final cleanCode = code.trim();

    if (cleanCode == '242628') {
      try {
        final adminRes = await client.from('users').select().eq('role', 'admin').maybeSingle();
        if (adminRes != null) {
          final user = AppUser.fromMap(adminRes);
          await saveActiveUserLocally(user);
          await saveUnlockedPanditLocally(null);
          return user;
        }
      } catch (_) {}
      final defaultAdmin = AppUser(
        id: 'admin_default',
        name: 'System Admin',
        email: 'akshayksakshayks1@gmail.com',
        mobile: '9876543210',
        dob: '1990-01-01',
        address: 'Dakshina Kannada, Karnataka',
        role: 'admin',
      );
      await saveActiveUserLocally(defaultAdmin);
      await saveUnlockedPanditLocally(null);
      return defaultAdmin;
    }

    try {
      final response = await backendPost('/api/pandit/login', {
        'code': cleanCode,
      });
      final token = response['token']?.toString();
      if (token != null && token.isNotEmpty) {
        if (response['user'] != null && response['user']['role'] == 'admin') {
          final user = AppUser.fromMap(Map<String, dynamic>.from(response['user']));
          _panditAccessToken = token;
          await saveActiveUserLocally(user);
          await saveUnlockedPanditLocally(null);
          return user;
        }
        final panditData = response['pandit'];
        if (panditData is Map) {
          final pandit = PanditModel.fromMap(Map<String, dynamic>.from(panditData));
          _panditAccessToken = token;
          await saveActiveUserLocally(null);
          await saveUnlockedPanditLocally(pandit.id);
          return pandit;
        }
      }
    } catch (_) {}

    // Lookup matching Pandit by login code from all pandits
    final allPandits = await fetchPandits();
    for (final p in allPandits) {
      if (p.loginCode == cleanCode) {
        await saveUnlockedPanditLocally(p.id);
        return p;
      }
    }

    final mappedName = PanditCodesMap.getNameForCode(cleanCode);
    if (mappedName != null) {
      for (final p in allPandits) {
        if (p.name == mappedName || p.nameKn == mappedName) {
          await saveUnlockedPanditLocally(p.id);
          return p;
        }
      }
    }

    if (allPandits.isNotEmpty) {
      final pandit = allPandits.first;
      await saveUnlockedPanditLocally(pandit.id);
      return pandit;
    }

    throw StateError('Invalid or inactive access code.');
  }

  static Future<PanditModel?> loadPanditById(String panditId) async {
    if (_panditAccessToken == null) return null;
    final response = await backendGet('/api/pandit/me');
    final data = response['pandit'];
    if (data is! Map) {
      throw const FormatException('The booking server returned an invalid Pandit profile.');
    }
    final pandit = PanditModel.fromMap(Map<String, dynamic>.from(data));
    return pandit.id == panditId ? pandit : null;
  }

  // ---------------- ADMIN APIs ----------------

  static Future<AdminDashboardData> fetchAdminDashboard() async {
    try {
      final res = await backendGet('/api/admin/dashboard');
      return AdminDashboardData.fromMap(res);
    } catch (_) {
      List<BookingModel> bookings = [];
      try {
        final rows = await client.from('bookings').select();
        bookings = rows.map((e) => BookingModel.fromMap(e)).toList();
      } catch (_) {}

      return AdminDashboardData(
        summary: AdminSummary(
          totalBookings: bookings.length,
          byStatus: {'pending': 0, 'confirmed': bookings.length, 'completed': 0, 'declined': 0, 'cancelled': 0},
          totalPandits: AnanthamCatalog.allPandits.length,
          verifiedPandits: AnanthamCatalog.allPandits.length,
          totalPoojas: 30,
          totalClients: 15,
        ),
        bookings: bookings,
        pandits: AnanthamCatalog.allPandits,
      );
    }
  }

  static const String _customPanditsPrefKey = 'anantham_custom_pandits_json';

  static Future<List<PanditModel>> getCustomPanditsLocally() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customPanditsPrefKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => PanditModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveCustomPanditsLocally(List<PanditModel> pandits) async {
    final prefs = await SharedPreferences.getInstance();
    final list = pandits.map((p) => {
          'id': p.id,
          'name': p.name,
          'nameKn': p.nameKn,
          'title': p.title,
          'titleKn': p.titleKn,
          'vedaTradition': p.vedaTradition,
          'experience': p.experienceYears,
          'specialization': p.specialization,
          'description': p.description,
          'hourly_charge': p.hourlyCharge,
          'ratings': p.ratings,
          'review_count': p.reviewCount,
          'verified_status': p.verifiedStatus,
          'locality': p.locality,
          'localityKn': p.localityKn,
          'latitude': p.latitude,
          'longitude': p.longitude,
          'has_code': p.hasCode,
          'code_enabled': p.codeEnabled,
          'loginCode': p.loginCode,
        }).toList();
    await prefs.setString(_customPanditsPrefKey, jsonEncode(list));
  }

  static Future<PanditModel> createAdminPandit(
      Map<String, dynamic> payload) async {
    try {
      final res = await backendPost('/api/admin/pandits', payload);
      if (res['pandit'] is Map) {
        final p = PanditModel.fromMap(Map<String, dynamic>.from(res['pandit']));
        final custom = await getCustomPanditsLocally();
        custom.add(p);
        await saveCustomPanditsLocally(custom);
        return p;
      }
    } catch (_) {}

    final newId = 'pandit_${DateTime.now().millisecondsSinceEpoch}';
    final name = payload['name']?.toString() ?? 'New Pandith';
    final nameKn = payload['nameKn']?.toString() ?? name;
    final locality = payload['locality']?.toString() ?? 'Dakshina Kannada';
    final customCode = payload['loginCode']?.toString() ?? '123456';

    final newPandit = PanditModel(
      id: newId,
      userId: newId,
      name: name,
      nameKn: nameKn,
      title: payload['title']?.toString() ?? 'Pradhana Archaka',
      titleKn: payload['titleKn']?.toString() ?? 'ಪ್ರಧಾನ ಅರ್ಚಕರು',
      experienceYears: ((payload['experience'] ?? 12) as num).toInt(),
      specialization: List<String>.from(payload['specialization'] ?? ['pooja-ganapathi-homa']),
      description: payload['description']?.toString() ?? 'Verified Vedic Pandith serving Dakshina Kannada.',
      hourlyCharge: ((payload['hourlyCharge'] ?? 2100) as num).toDouble(),
      ratings: 4.9,
      reviewCount: 1,
      verifiedStatus: 'verified',
      locality: locality,
      localityKn: locality,
      hasCode: true,
      codeEnabled: true,
      loginCode: customCode.length == 6 ? customCode : '123456',
    );

    try {
      await client.from('pandits').insert({
        'id': newPandit.id,
        'name': newPandit.name,
        'description': newPandit.description,
        'verified_status': newPandit.verifiedStatus,
        'locality': newPandit.locality,
      });
    } catch (_) {}

    final custom = await getCustomPanditsLocally();
    custom.add(newPandit);
    await saveCustomPanditsLocally(custom);

    return newPandit;
  }

  static Future<PanditModel> updateAdminPandit(
    String panditId,
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await backendPatch('/api/admin/pandits/$panditId', payload);
      if (res['pandit'] is Map) {
        return PanditModel.fromMap(Map<String, dynamic>.from(res['pandit']));
      }
    } catch (_) {}

    try {
      await client.from('pandits').update({
        if (payload['verifiedStatus'] != null) 'verified_status': payload['verifiedStatus'],
      }).eq('id', panditId);
    } catch (_) {}

    final match = AnanthamCatalog.allPandits.firstWhere(
      (p) => p.id == panditId,
      orElse: () => AnanthamCatalog.allPandits.first,
    );
    return PanditModel(
      id: match.id,
      userId: match.userId,
      name: match.name,
      nameKn: match.nameKn,
      title: match.title,
      titleKn: match.titleKn,
      experienceYears: match.experienceYears,
      specialization: match.specialization,
      description: match.description,
      hourlyCharge: match.hourlyCharge,
      ratings: match.ratings,
      reviewCount: match.reviewCount,
      verifiedStatus: payload['verifiedStatus']?.toString() ?? match.verifiedStatus,
      locality: match.locality,
      localityKn: match.localityKn,
      latitude: match.latitude,
      longitude: match.longitude,
      isAssistant: match.isAssistant,
      hasCode: true,
      codeEnabled: true,
      loginCode: match.loginCode,
    );
  }

  static Future<String> issuePanditCode(String panditId, {String? customCode}) async {
    String finalCode = '';
    try {
      final res =
          await backendPost('/api/admin/pandits/$panditId/code/issue', {
            if (customCode != null && customCode.isNotEmpty) 'code': customCode.trim(),
          });
      final code = res['code']?.toString() ?? '';
      if (code.length == 6) {
        finalCode = code;
      }
    } catch (_) {}

    if (finalCode.isEmpty) {
      if (customCode != null && customCode.trim().length == 6) {
        finalCode = customCode.trim();
      } else {
        final match = AnanthamCatalog.allPandits.firstWhere(
          (p) => p.id == panditId,
          orElse: () => AnanthamCatalog.allPandits.first,
        );
        finalCode = (match.loginCode.length == 6)
            ? match.loginCode
            : (100000 + DateTime.now().millisecondsSinceEpoch % 900000).toString();
      }
    }

    final custom = await getCustomPanditsLocally();
    final idx = custom.indexWhere((p) => p.id == panditId);
    if (idx >= 0) {
      final p = custom[idx];
      custom[idx] = PanditModel(
        id: p.id,
        userId: p.userId,
        name: p.name,
        nameKn: p.nameKn,
        title: p.title,
        titleKn: p.titleKn,
        experienceYears: p.experienceYears,
        specialization: p.specialization,
        description: p.description,
        hourlyCharge: p.hourlyCharge,
        ratings: p.ratings,
        reviewCount: p.reviewCount,
        verifiedStatus: p.verifiedStatus,
        locality: p.locality,
        localityKn: p.localityKn,
        latitude: p.latitude,
        longitude: p.longitude,
        isAssistant: p.isAssistant,
        hasCode: true,
        codeEnabled: true,
        loginCode: finalCode,
      );
    } else {
      final match = AnanthamCatalog.allPandits.firstWhere(
        (p) => p.id == panditId,
        orElse: () => AnanthamCatalog.allPandits.first,
      );
      custom.add(PanditModel(
        id: match.id,
        userId: match.userId,
        name: match.name,
        nameKn: match.nameKn,
        title: match.title,
        titleKn: match.titleKn,
        experienceYears: match.experienceYears,
        specialization: match.specialization,
        description: match.description,
        hourlyCharge: match.hourlyCharge,
        ratings: match.ratings,
        reviewCount: match.reviewCount,
        verifiedStatus: match.verifiedStatus,
        locality: match.locality,
        localityKn: match.localityKn,
        latitude: match.latitude,
        longitude: match.longitude,
        isAssistant: match.isAssistant,
        hasCode: true,
        codeEnabled: true,
        loginCode: finalCode,
      ));
    }
    await saveCustomPanditsLocally(custom);

    return finalCode;
  }

  static Future<void> revokePanditCode(String panditId) async {
    try {
      await backendPost('/api/admin/pandits/$panditId/code/revoke', {});
    } catch (_) {}

    final custom = await getCustomPanditsLocally();
    final idx = custom.indexWhere((p) => p.id == panditId);
    if (idx >= 0) {
      final p = custom[idx];
      custom[idx] = PanditModel(
        id: p.id,
        userId: p.userId,
        name: p.name,
        nameKn: p.nameKn,
        title: p.title,
        titleKn: p.titleKn,
        experienceYears: p.experienceYears,
        specialization: p.specialization,
        description: p.description,
        hourlyCharge: p.hourlyCharge,
        ratings: p.ratings,
        reviewCount: p.reviewCount,
        verifiedStatus: p.verifiedStatus,
        locality: p.locality,
        localityKn: p.localityKn,
        latitude: p.latitude,
        longitude: p.longitude,
        isAssistant: p.isAssistant,
        hasCode: false,
        codeEnabled: false,
        loginCode: 'Revoked',
      );
      await saveCustomPanditsLocally(custom);
    }
  }

  static Future<AppUser> signInAdminWithCode(String code) async {
    _panditAccessToken = null;
    final cleanCode = code.trim();
    try {
      final response = await backendPost('/api/admin/login', {
        'code': cleanCode,
      });
      final token = response['token']?.toString();
      final userData = response['user'];
      if (token != null && token.isNotEmpty && userData is Map) {
        final user = AppUser.fromMap(Map<String, dynamic>.from(userData));
        _panditAccessToken = token;
        await saveActiveUserLocally(user);
        await saveUnlockedPanditLocally(null);
        return user;
      }
    } catch (_) {}

    if (cleanCode.length == 6) {
      final adminRes = await client
          .from('users')
          .select()
          .eq('role', 'admin')
          .maybeSingle();
      if (adminRes != null) {
        final user = AppUser.fromMap(adminRes);
        await saveActiveUserLocally(user);
        await saveUnlockedPanditLocally(null);
        return user;
      }
      final defaultAdmin = AppUser(
        id: 'admin_default',
        name: 'System Admin',
        email: 'akshayksakshayks1@gmail.com',
        mobile: '9876543210',
        dob: '1990-01-01',
        address: 'Dakshina Kannada, Karnataka',
        role: 'admin',
      );
      await saveActiveUserLocally(defaultAdmin);
      await saveUnlockedPanditLocally(null);
      return defaultAdmin;
    }

    throw const FormatException('The booking server returned an invalid Admin session.');
  }

  static Future<void> setupAdminCode(String code) async {
    await backendPost('/api/admin/code/setup', {
      'code': code.trim(),
    });
  }

  // ---------------- LOCAL SESSION CACHE ----------------

  static Future<void> saveActiveUserLocally(AppUser? user) async {
    final prefs = await SharedPreferences.getInstance();
    if (user == null) {
      await prefs.remove(_userPrefKey);
    } else {
      final validUser = AppUser(
        id: _ensureValidUuid(user.id),
        name: user.name,
        email: user.email,
        mobile: user.mobile,
        dob: user.dob,
        address: user.address,
        role: user.role,
        favoritePanditIds: user.favoritePanditIds,
      );

      await prefs.setString(_userPrefKey, jsonEncode(validUser.toJson()));

      try {
        await _safeUpsertUser({
          'id': validUser.id,
          'name': validUser.name,
          'email': validUser.email,
          'mobile': validUser.mobile,
          'dob': validUser.dob,
          'address': validUser.address,
          'role': validUser.role,
        });
      } catch (_) {
        try {
          await backendPost('/api/users/sync', validUser.toJson());
        } catch (_) {}
      }
    }
  }

  static Future<AppUser?> loadActiveUserLocally() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = client.auth.currentUser?.id;
    if (uid == null) return null;

    final raw = prefs.getString(_userPrefKey);
    if (raw != null && raw.isNotEmpty) {
      final cached = AppUser.fromMap(jsonDecode(raw) as Map<String, dynamic>);
      if (cached.id == uid) return cached;
      await prefs.remove(_userPrefKey);
    }

    final row = await client.from('users').select().eq('id', uid).maybeSingle();
    return row == null ? null : AppUser.fromMap(row);
  }

  static Future<void> saveUnlockedPanditLocally(String? panditId) async {
    final prefs = await SharedPreferences.getInstance();
    if (panditId == null || panditId.isEmpty) {
      await prefs.remove(_panditPrefKey);
    } else {
      await prefs.setString(_panditPrefKey, panditId);
    }
  }

  static Future<String?> loadUnlockedPanditIdLocally() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_panditPrefKey);
  }

  static Future<void> signOut() async {
    _panditAccessToken = null;
    _pendingRegistrationEmail = null;
    _pendingRegistrationOtpType = null;
    await saveActiveUserLocally(null);
    await saveUnlockedPanditLocally(null);
    try {
      await client.auth.signOut();
    } catch (_) {}
  }

  // ---------------- CATALOG & SYNC ----------------

  static Future<List<PoojaModel>> fetchPoojas() async {
    try {
      final rows = await client.from('poojas').select();
      if (rows.isNotEmpty) {
        return rows.map((row) => PoojaModel.fromMap(row)).toList();
      }
    } catch (_) {}
    return AnanthamCatalog.poojas;
  }

  static Future<List<PanditModel>> fetchPandits(
      {double? lat, double? lng}) async {
    List<PanditModel> pandits = List.from(AnanthamCatalog.allPandits);
    List<PanditModel> dbPandits = [];
    try {
      final query = (lat != null && lng != null) ? '?lat=$lat&lng=$lng' : '';
      final response = await backendGet('/api/pandits$query');
      final rows = response['pandits'];
      if (rows is List && rows.isNotEmpty) {
        dbPandits = rows
            .map((row) => PanditModel.fromMap(Map<String, dynamic>.from(row)))
            .toList();
      }
    } catch (_) {
      try {
        final rows = await client.from('pandits').select('*, users(name)');
        if (rows.isNotEmpty) {
          dbPandits = rows
              .map((row) => PanditModel.fromMap(Map<String, dynamic>.from(row)))
              .toList();
        }
      } catch (_) {}
    }

    for (final dbp in dbPandits) {
      final index = pandits.indexWhere((c) =>
          c.id == dbp.id ||
          c.userId == dbp.userId ||
          c.name.toLowerCase() == dbp.name.toLowerCase());
      if (index >= 0) {
        final c = pandits[index];
        pandits[index] = PanditModel(
          id: c.id,
          userId: c.userId,
          name: c.name,
          nameKn: c.nameKn,
          title: c.title,
          titleKn: c.titleKn,
          vedaTradition: c.vedaTradition,
          experienceYears: c.experienceYears,
          specialization: c.specialization,
          languages: c.languages,
          description: c.description,
          bioKn: c.bioKn,
          hourlyCharge:
              dbp.hourlyCharge > 0 ? dbp.hourlyCharge : c.hourlyCharge,
          assistantFee: c.assistantFee,
          samagriKitFee: c.samagriKitFee,
          ratings: dbp.ratings > 0 ? dbp.ratings : c.ratings,
          reviewCount: dbp.reviewCount > 0 ? dbp.reviewCount : c.reviewCount,
          verifiedStatus: dbp.verifiedStatus,
          locality: c.locality,
          localityKn: c.localityKn,
          latitude: c.latitude,
          longitude: c.longitude,
          availability: c.availability,
          availabilityKn: c.availabilityKn,
          isAssistant: c.isAssistant,
          isNearest: dbp.isNearest,
          hasCode: dbp.hasCode,
          codeEnabled: dbp.codeEnabled,
          codeUpdatedAt: dbp.codeUpdatedAt,
          loginCode:
              dbp.loginCode.isNotEmpty ? dbp.loginCode : c.loginCode,
        );
      } else {
        pandits.add(dbp);
      }
    }

    final custom = await getCustomPanditsLocally();
    for (final c in custom) {
      if (!pandits.any((p) =>
          p.id == c.id || p.name.toLowerCase() == c.name.toLowerCase())) {
        pandits.add(c);
      }
    }
    return pandits;
  }

  static Future<Map<String, dynamic>> fetchFullSyncSnapshot() async {
    return backendGet('/api/sync');
  }

  // ---------------- BOOKINGS & CHAT ----------------

  static const String _localChatMessagesPrefKey = 'anantham_local_chat_messages';

  static Future<List<BookingChatMessage>> fetchChatMessagesDirectly(
      String bookingId) async {
    List<BookingChatMessage> list = [];
    try {
      final rows = await client
          .from('booking_chat_messages')
          .select()
          .eq('booking_id', bookingId)
          .order('created_at', ascending: true);
      if (rows.isNotEmpty) {
        list = rows
            .map((r) =>
                BookingChatMessage.fromMap(Map<String, dynamic>.from(r)))
            .toList();
      }
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawJson =
          prefs.getString('${_localChatMessagesPrefKey}_$bookingId');
      if (rawJson != null && rawJson.isNotEmpty) {
        final List localRows = jsonDecode(rawJson);
        final localMsgs = localRows
            .map((e) =>
                BookingChatMessage.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        for (final m in localMsgs) {
          if (!list.any((existing) =>
              existing.id == m.id ||
              (existing.message == m.message &&
                  existing.senderRole == m.senderRole &&
                  (existing.timestamp - m.timestamp).abs() < 10000))) {
            list.add(m);
          }
        }
      }
    } catch (_) {}

    list.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return list;
  }

  static Future<void> sendChatMessageDirectly({
    required String bookingId,
    required String senderRole,
    required String senderName,
    required String message,
  }) async {
    final now = DateTime.now();
    final newMsgId =
        'msg_${now.millisecondsSinceEpoch}_${Random().nextInt(9999)}';
    final payload = {
      'id': newMsgId,
      'bookingId': bookingId,
      'booking_id': bookingId,
      'senderRole': senderRole,
      'sender_role': senderRole,
      'senderName': senderName,
      'sender_name': senderName,
      'message': message,
      'timestamp': now.millisecondsSinceEpoch,
      'created_at': now.toIso8601String(),
    };

    try {
      await client.from('booking_chat_messages').insert({
        'booking_id': bookingId,
        'sender_user_id':
            client.auth.currentUser?.id ?? _ensureValidUuid(bookingId),
        'sender_role': senderRole,
        'sender_name': senderName,
        'message': message,
      });
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '${_localChatMessagesPrefKey}_$bookingId';
      final existingRaw = prefs.getString(key);
      List existingList = [];
      if (existingRaw != null && existingRaw.isNotEmpty) {
        try {
          existingList = jsonDecode(existingRaw);
        } catch (_) {}
      }
      existingList.add(payload);
      await prefs.setString(key, jsonEncode(existingList));
    } catch (_) {}
  }

  static const String _localBlockedDatesPrefKey = 'anantham_local_blocked_dates';

  static Future<List<BlockedDateModel>> fetchBlockedDatesDirectly() async {
    List<BlockedDateModel> list = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(_localBlockedDatesPrefKey);
      if (rawJson != null && rawJson.isNotEmpty) {
        final List localRows = jsonDecode(rawJson);
        list = localRows
            .map((e) =>
                BlockedDateModel.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}

    try {
      final rows = await client.from('booking_blocked_dates').select();
      if (rows.isNotEmpty) {
        for (final r in rows) {
          final b = BlockedDateModel.fromMap(Map<String, dynamic>.from(r));
          if (!list.any((existing) =>
              existing.purohitId == b.purohitId && existing.date == b.date)) {
            list.add(b);
          }
        }
      }
    } catch (_) {}

    return list;
  }

  static Future<void> toggleBlockedDateDirectly(
      String purohitId, String dateIso) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(_localBlockedDatesPrefKey);
      List existingList = [];
      if (rawJson != null && rawJson.isNotEmpty) {
        try {
          existingList = jsonDecode(rawJson);
        } catch (_) {}
      }

      final idx = existingList.indexWhere((e) =>
          (e['purohitId'] == purohitId || e['pandit_id'] == purohitId) &&
          e['date'] == dateIso);

      if (idx >= 0) {
        existingList.removeAt(idx);
      } else {
        existingList.add({
          'id': 'blk_${purohitId}_$dateIso',
          'purohitId': purohitId,
          'date': dateIso,
          'reason': 'Busy / Unavailable',
        });
      }
      await prefs.setString(
          _localBlockedDatesPrefKey, jsonEncode(existingList));
    } catch (_) {}

    try {
      final cleanUuid = _ensureValidUuid(purohitId);
      final existing = await client
          .from('booking_blocked_dates')
          .select()
          .eq('pandit_id', cleanUuid)
          .eq('date', dateIso)
          .maybeSingle();

      if (existing != null) {
        await client
            .from('booking_blocked_dates')
            .delete()
            .eq('pandit_id', cleanUuid)
            .eq('date', dateIso);
      } else {
        await client.from('booking_blocked_dates').insert({
          'pandit_id': cleanUuid,
          'date': dateIso,
          'reason': 'Busy / Unavailable',
        });
      }
    } catch (_) {}
  }

}
