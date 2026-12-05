import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/user_model.dart';
import '../utils/constants.dart';
import 'storage_service.dart';

/// Server qaytargan, foydalanuvchiga ko'rsatsa bo'ladigan xatolik.
class AuthException implements Exception {
  final String message;
  final int statusCode;
  final int? attemptsLeft;
  final int? resendIn;

  const AuthException(this.message, {this.statusCode = 0, this.attemptsLeft, this.resendIn});

  @override
  String toString() => message;
}

enum AuthStep { password, otp }

class OtpInfo {
  final int expiresIn;
  final int resendIn;

  /// Faqat DEV serverda (SMS o'chiq bo'lganda) keladi.
  final String? debugCode;

  const OtpInfo({required this.expiresIn, required this.resendIn, this.debugCode});

  factory OtpInfo.fromJson(Map<String, dynamic> json) => OtpInfo(
        expiresIn: (json['expires_in'] as num?)?.toInt() ?? 300,
        resendIn: (json['resend_in'] as num?)?.toInt() ?? 60,
        debugCode: json['debug_code'] as String?,
      );
}

class PhoneCheckResult {
  final AuthStep nextStep;
  final bool isRegistered;
  final OtpInfo? otp;

  const PhoneCheckResult({required this.nextStep, required this.isRegistered, this.otp});
}

class AuthSession {
  final UserModel user;
  final bool isNewUser;
  final bool canResetPassword;

  const AuthSession({required this.user, this.isNewUser = false, this.canResetPassword = false});
}

/// Telefon raqam orqali kirish: raqam -> (parol | SMS kod) -> token.
class AuthService {
  static const _timeout = Duration(seconds: 20);

  static const _headers = {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  Future<PhoneCheckResult> checkPhone(String phone) async {
    final data = await _post(ApiConstants.authPhoneUrl, {'phone': phone});
    final otp = data['otp'] as Map<String, dynamic>?;

    return PhoneCheckResult(
      nextStep: data['next_step'] == 'password' ? AuthStep.password : AuthStep.otp,
      isRegistered: data['is_registered'] as bool? ?? false,
      otp: otp != null ? OtpInfo.fromJson(otp) : null,
    );
  }

  Future<OtpInfo> sendOtp(String phone) async {
    final data = await _post(ApiConstants.otpSendUrl, {'phone': phone});
    return OtpInfo.fromJson(data['otp'] as Map<String, dynamic>);
  }

  Future<AuthSession> verifyOtp(String phone, String code) async {
    final data = await _post(ApiConstants.otpVerifyUrl, {'phone': phone, 'code': code});
    await StorageService.saveToken(data['token'] as String);

    return AuthSession(
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
      isNewUser: data['is_new_user'] as bool? ?? false,
      canResetPassword: data['can_reset_password'] as bool? ?? false,
    );
  }

  Future<AuthSession> loginWithPassword(String phone, String password) async {
    final data = await _post(ApiConstants.loginUrl, {'phone': phone, 'password': password});
    await StorageService.saveToken(data['token'] as String);

    return AuthSession(user: UserModel.fromJson(data['user'] as Map<String, dynamic>));
  }

  /// Parol o'rnatish/o'zgartirish. [currentPassword] parolsiz user uchun kerak emas.
  Future<UserModel?> setPassword({
    required String password,
    required String confirmation,
    String? currentPassword,
  }) async {
    final token = await StorageService.getToken();
    final data = await _send(
      () => http.put(
        Uri.parse(ApiConstants.changePasswordUrl),
        headers: {..._headers, if (token != null) 'Authorization': 'Bearer $token'},
        body: jsonEncode({
          if (currentPassword != null && currentPassword.isNotEmpty) 'current_password': currentPassword,
          'password': password,
          'password_confirmation': confirmation,
        }),
      ),
    );
    final user = data['user'];
    return user is Map<String, dynamic> ? UserModel.fromJson(user) : null;
  }

  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) {
    return _send(() => http.post(Uri.parse(url), headers: _headers, body: jsonEncode(body)));
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on SocketException {
      throw const AuthException("Internetga ulanib bo'lmadi. Tarmoqni tekshiring");
    } on TimeoutException {
      throw const AuthException('Server javob bermadi. Qayta urinib ko\'ring');
    } on http.ClientException {
      throw const AuthException("Serverga ulanib bo'lmadi");
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      data = const {};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) return data;

    throw AuthException(
      _errorMessage(data, response.statusCode),
      statusCode: response.statusCode,
      attemptsLeft: (data['attempts_left'] as num?)?.toInt(),
      resendIn: (data['resend_in'] as num?)?.toInt(),
    );
  }

  String _errorMessage(Map<String, dynamic> data, int status) {
    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty) return first.first.toString();
    }
    if (status == 429 && data['resend_in'] == null) {
      return "Juda ko'p urinish. Birozdan so'ng qayta urinib ko'ring";
    }
    return data['message']?.toString() ?? 'Xatolik yuz berdi ($status)';
  }
}
