import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/env.dart';
import '../../models/auth/auth_model.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());

/// No account interceptor, no redirects carrying credentials to another host.
Dio createAuthTransport({Duration timeout = const Duration(seconds: 10)}) {
  final uri = Uri.parse(Env.baseUrl);
  if (uri.scheme != 'https' && !(kDebugMode && uri.scheme == 'http' &&
      ['localhost', '127.0.0.1', '10.0.2.2'].contains(uri.host))) {
    throw StateError('Secure API transport required');
  }
  return Dio(BaseOptions(baseUrl: Env.baseUrl, connectTimeout: timeout,
    receiveTimeout: timeout, sendTimeout: timeout, followRedirects: false,
    headers: {'Content-Type': 'application/json'}));
}

Map<String, dynamic> responseMap(Object? value) => Map<String, dynamic>.from(
    (value is String ? jsonDecode(value) : value) as Map);

class AuthService {
  Future<AuthResponse> login(String username, String password, InstallationCredentials? installation) async {
    final dio = createAuthTransport();
    try {
      final response = await dio.post('/auth/login',
        data: {'userName': username, 'password': password},
        options: Options(headers: {'X-Installation-Mode': 'v2',
          if (installation != null) 'X-Installation-Id': installation.id,
          if (installation != null) 'X-Installation-Proof': installation.proof}));
      return AuthResponse.fromJson(responseMap(response.data));
    } finally { dio.close(force: true); }
  }

  Future<AuthResponse> refresh(AuthResponse current, {CancelToken? cancelToken}) async {
    final dio = createAuthTransport();
    try {
      final response = await dio.post('/auth/refresh', data: {'refreshToken': current.refreshToken}, cancelToken: cancelToken);
      return current.rotated(AuthResponse.fromJson(responseMap(response.data)));
    } on DioException catch (e) {
      if ([400, 401, 403, 409].contains(e.response?.statusCode)) throw const InvalidSession();
      rethrow;
    } on InvalidSession { rethrow; } catch (_) { throw const InvalidSession(); }
    finally { dio.close(force: true); }
  }

  Future<void> revoke(String sid, String capability) async {
    final dio = createAuthTransport(timeout: const Duration(seconds: 4));
    try {
      await dio.post('/auth/session-revocations', data: {'sessionId': sid, 'revocationCapability': capability});
    } finally { dio.close(force: true); }
  }
}
