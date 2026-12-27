import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class Accounts {
  Future<String?> restore();
  Future<String> authenticate(
    String email,
    String password, {
    String? fullName,
  });
  Future<bool> logout();
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
}

class AuthApi implements Accounts {
  static const endpoint = String.fromEnvironment(
    'ROOMI_API_URL',
    defaultValue: kDebugMode
        ? 'http://127.0.0.1:8000'
        : 'https://personal-reminder-app-jxin.onrender.com',
  );
  static const storage = FlutterSecureStorage();
  static const key = 'roomi.account.v1';
  final Dio _client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 7),
      receiveTimeout: const Duration(seconds: 75),
      followRedirects: false,
    ),
  );

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> data, {
    String? token,
  }) async {
    final base = Uri.tryParse(endpoint);
    if (base == null ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        (base.scheme != 'https' &&
            !(kDebugMode &&
                base.scheme == 'http' &&
                ['127.0.0.1', '10.0.2.2', 'localhost'].contains(base.host)))) {
      throw const AuthFailure(
        'Configure a secure Roomi API address for this build.',
      );
    }
    final result = await _client.post<Object?>(
      base.resolve('/v1/auth/$path').toString(),
      data: data,
      options: Options(
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      ),
    );
    return path == 'logout' ? {} : result.data as Map<String, dynamic>;
  }

  Future<String> _save(Map<String, dynamic> payload, {int? deadline}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = payload['account_id'] as String;
    await storage.write(
      key: key,
      value: jsonEncode({
        'origin': endpoint,
        'id': id,
        'access': payload['access_token'] as String,
        'refresh': payload['refresh_token'] as String,
        'expires': now + (payload['expires_in'] as int) * 1000 - 30000,
        'deadline': deadline ?? now + const Duration(days: 30).inMilliseconds,
      }),
    );
    return id;
  }

  Future<Map<String, dynamic>?> _read() async {
    final raw = await storage.read(key: key);
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data['origin'] != endpoint) return null;
    return data;
  }

  @override
  Future<String> authenticate(
    String email,
    String password, {
    String? fullName,
  }) async {
    try {
      return await _save(
        await _post(fullName == null ? 'login' : 'signup', {
          'email': email.trim(),
          'password': password,
          if (fullName != null) 'full_name': fullName.trim(),
        }),
      );
    } on DioException catch (e) {
      throw AuthFailure(switch (e.response?.statusCode) {
        401 => 'Check your email and password.',
        409 => 'This email is already registered. Try logging in.',
        422 => 'Check your name, email and password.',
        429 => 'Too many attempts. Please try again later.',
        500 || 502 || 503 || 504 => 'Roomi’s account service is temporarily unavailable. Please try again later.',
        _ => 'Could not reach Roomi. Check your connection and try again.',
      });
    }
  }

  @override
  Future<String?> restore() async {
    final saved = await _read();
    if (saved == null) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (saved['deadline'] <= now) {
      await storage.delete(key: key);
      return null;
    }
    if (saved['expires'] > now) return saved['id'] as String;
    try {
      return await _save(
        await _post('refresh', {'refresh_token': saved['refresh']}),
        deadline: saved['deadline'],
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 || e.response?.statusCode == 422) {
        await storage.delete(key: key);
        return null;
      }
      // Offline access grants only the existing local workspace.
      return saved['id'] as String;
    }
  }

  @override
  Future<bool> logout() async {
    final saved = await _read();
    await storage.delete(key: key);
    if (saved == null) return true;
    try {
      var access = saved['access'] as String;
      if (saved['expires'] <= DateTime.now().millisecondsSinceEpoch) {
        final refreshed = await _post('refresh', {
          'refresh_token': saved['refresh'],
        });
        access = refreshed['access_token'] as String;
      }
      await _post('logout', {}, token: access);
      return true;
    } on DioException catch (e) {
      return e.response?.statusCode == 401;
    }
  }
}
