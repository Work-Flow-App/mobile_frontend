import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';

import 'package:mobile_frontend/services/storage/storage_service.dart';
import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:mobile_frontend/providers/auth/auth_notifier.dart';
import 'package:mobile_frontend/config/env.dart';

const _sessionGenerationKey = 'sessionGeneration';
const _retryKey = 'retry';

class _InvalidSessionException implements Exception {
  const _InvalidSessionException();
}

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: Env.baseUrl,
      /* baseUrl: 'https://api.dev2.workfloow.app/api/v1', */
      /* baseUrl: 'http://10.0.2.2:8080/api/v1', */
      /*  baseUrl: 'http://10.86.247.227:8080/api/v1', */
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {'Content-Type': 'application/json'},
    ),
  );

  final storage = ref.read(storageServiceProvider);
  final session = ref.read(sessionGuardProvider);

  // Only one refresh operation per session.
  Future<String>? refreshInFlight;
  int? refreshingGeneration;

  // ============================================================
  // PUBLIC AUTHENTICATION ENDPOINTS
  // ============================================================

  const publicEndpoints = <String>{
    '/auth/login',
    '/auth/refresh',
    '/auth/signup',
    '/auth/verify-email',
    '/auth/resend-verification',
    '/auth/forgot-password',
    '/auth/reset-password',
  };

  bool isPublicRequest(RequestOptions options) {
    return publicEndpoints.contains(options.path);
  }

  // ============================================================
  // SESSION HELPERS
  // ============================================================

  DioException staleSessionError(RequestOptions options) {
    return DioException(
      requestOptions: options,
      type: DioExceptionType.cancel,
      message: 'Session is no longer active',
    );
  }

  bool isCurrentRequest(RequestOptions options) {
    final generation = options.extra[_sessionGenerationKey];

    return generation is int && session.isCurrent(generation);
  }

  void ensureCurrentSession(int generation) {
    if (!session.isCurrent(generation)) {
      throw const _InvalidSessionException();
    }
  }

  // ============================================================
  // FORCE LOGOUT
  // ============================================================

  void forceLogoutIfCurrent(int generation) {
    if (!session.isCurrent(generation)) return;

    // Do not await logout inside the interceptor.
    // Notification cleanup may be waiting for this request.
    unawaited(
      Future<void>.microtask(() async {
        if (!session.isCurrent(generation)) return;

        try {
          await ref
              .read(authNotifierProvider.notifier)
              .logout(unregisterDevice: false);
        } catch (_) {
          debugPrint('Forced logout failed');
        }
      }),
    );
  }

  // ============================================================
  // PERFORM JWT REFRESH
  // ============================================================

  Future<String> performRefresh({
    required int generation,
    required String? failedAuthorization,
    required CancelToken cancelToken,
  }) async {
    ensureCurrentSession(generation);

    // Read a consistent set of stored credentials.
    final credentials = await session.withCredentialLock(() async {
      ensureCurrentSession(generation);

      final accessToken = await storage.getAccessToken();
      final refreshToken = await storage.getRefreshToken();

      ensureCurrentSession(generation);

      return (accessToken: accessToken, refreshToken: refreshToken);
    });

    ensureCurrentSession(generation);

    final currentAccessToken = credentials.accessToken;
    final refreshToken = credentials.refreshToken;

    if (currentAccessToken == null ||
        currentAccessToken.isEmpty ||
        refreshToken == null ||
        refreshToken.isEmpty) {
      throw const _InvalidSessionException();
    }

    // Another request may already have refreshed the token.
    // Avoid unnecessarily rotating it again.
    if (failedAuthorization != null &&
        failedAuthorization != 'Bearer $currentAccessToken' &&
        !JwtDecoder.isExpired(currentAccessToken)) {
      return currentAccessToken;
    }

    final refreshDio = Dio(
      BaseOptions(
        baseUrl: dio.options.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    try {
      // Check immediately before sending the refresh request.
      ensureCurrentSession(generation);

      final refreshResponse = await refreshDio.post(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
        cancelToken: cancelToken,
      );

      // The user may have logged out during the refresh.
      ensureCurrentSession(generation);

      final rawData = refreshResponse.data;

      final Map<String, dynamic> data = rawData is String
          ? Map<String, dynamic>.from(jsonDecode(rawData) as Map)
          : Map<String, dynamic>.from(rawData as Map);

      final newAccessToken = data['accessToken'];
      final newRefreshToken = data['refreshToken'];

      if (newAccessToken is! String ||
          newAccessToken.isEmpty ||
          newRefreshToken is! String ||
          newRefreshToken.isEmpty) {
        throw const _InvalidSessionException();
      }

      if (JwtDecoder.isExpired(newAccessToken)) {
        throw const _InvalidSessionException();
      }

      // Verify that the refreshed JWT belongs to the same user.
      final previousClaims = JwtDecoder.decode(currentAccessToken);

      final newClaims = JwtDecoder.decode(newAccessToken);

      final previousUsername = previousClaims['sub'];
      final newUsername = newClaims['sub'];

      if (previousUsername is! String ||
          previousUsername.isEmpty ||
          newUsername is! String ||
          previousUsername != newUsername) {
        throw const _InvalidSessionException();
      }

      final rawRole = newClaims['role'];

      if (rawRole is! String || rawRole.isEmpty) {
        throw const _InvalidSessionException();
      }

      final normalizedRole = rawRole.replaceFirst('ROLE_', '');

      // Serialize credential writes against logout.
      await session.withCredentialLock(() async {
        ensureCurrentSession(generation);

        await storage.saveAuthData(
          accessToken: newAccessToken,
          refreshToken: newRefreshToken,
          role: normalizedRole,
        );

        ensureCurrentSession(generation);
      });

      ensureCurrentSession(generation);

      return newAccessToken;
    } finally {
      refreshDio.close();
    }
  }

  // ============================================================
  // SINGLE-FLIGHT REFRESH
  // ============================================================

  Future<String> refreshAccessToken({
    required int generation,
    required String? failedAuthorization,
  }) async {
    ensureCurrentSession(generation);

    final existingRefresh = refreshInFlight;

    // Reuse an existing refresh for the same session.
    if (existingRefresh != null && refreshingGeneration == generation) {
      return await existingRefresh;
    }

    final task = performRefresh(
      generation: generation,
      failedAuthorization: failedAuthorization,
      cancelToken: session.cancelToken,
    );

    refreshInFlight = task;
    refreshingGeneration = generation;

    try {
      return await task;
    } finally {
      // Do not clear a newer session's refresh operation.
      if (identical(refreshInFlight, task)) {
        refreshInFlight = null;
        refreshingGeneration = null;
      }
    }
  }

  // ============================================================
  // SAFE DEBUG LOGGING
  // ============================================================

  if (kDebugMode) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          debugPrint('HTTP request: ${options.method}');
          handler.next(options);
        },
        onResponse: (response, handler) {
          debugPrint('HTTP response: ${response.statusCode}');
          handler.next(response);
        },
        onError: (error, handler) {
          debugPrint(
            'HTTP error: ${error.response?.statusCode ?? error.type.name}',
          );
          handler.next(error);
        },
      ),
    );
  }

  // ============================================================
  // SESSION-AWARE AUTHENTICATION INTERCEPTOR
  // ============================================================

  dio.interceptors.add(
    InterceptorsWrapper(
      // --------------------------------------------------------
      // ON REQUEST
      // --------------------------------------------------------

      onRequest: (options, handler) async {
        // Never attach application credentials to another origin.
        final apiUri = Uri.parse(dio.options.baseUrl);

        if (options.uri.origin != apiUri.origin) {
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.cancel,
              message: 'Untrusted API origin',
            ),
          );
        }

        // Login and refresh endpoints do not require an
        // existing authenticated session.
        if (isPublicRequest(options)) {
          options.headers.removeWhere(
            (key, _) => key.toLowerCase() == 'authorization',
          );

          return handler.next(options);
        }

        // Capture the session before the first await.
        // Preserve the original generation during retries.
        final generation = options.extra.putIfAbsent(
          _sessionGenerationKey,
          () => session.generation,
        );

        if (generation is! int || !session.isCurrent(generation)) {
          return handler.reject(staleSessionError(options));
        }

        // Associate the request with the current session.
        // Preserve explicitly supplied cancellation tokens.
        options.cancelToken ??= session.cancelToken;

        try {
          final token = await session.withCredentialLock(() async {
            ensureCurrentSession(generation);

            return await storage.getAccessToken();
          });

          // Check again after asynchronous storage access.
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          if (token == null || token.isEmpty) {
            forceLogoutIfCurrent(generation);

            return handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
                message: 'Authentication token unavailable',
              ),
            );
          }

          options.headers['Authorization'] = 'Bearer $token';

          return handler.next(options);
        } catch (_) {
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.unknown,
              message: 'Could not read authentication credentials',
            ),
          );
        }
      },

      // --------------------------------------------------------
      // ON RESPONSE
      // --------------------------------------------------------
      onResponse: (response, handler) {
        final options = response.requestOptions;

        if (isPublicRequest(options)) {
          return handler.next(response);
        }

        // A successful HTTP response may belong to an old user.
        if (!isCurrentRequest(options)) {
          return handler.reject(staleSessionError(options));
        }

        return handler.next(response);
      },

      // --------------------------------------------------------
      // ON ERROR
      // --------------------------------------------------------
      onError: (error, handler) async {
        final options = error.requestOptions;

        // Never refresh tokens because a login request failed.
        if (isPublicRequest(options)) {
          return handler.next(error);
        }

        if (error.type == DioExceptionType.cancel) {
          return handler.reject(error);
        }

        final generation = options.extra[_sessionGenerationKey];

        // Reject errors originating from obsolete sessions.
        if (generation is! int || !session.isCurrent(generation)) {
          return handler.reject(staleSessionError(options));
        }

        // Only HTTP 401 triggers token refresh.
        if (error.response?.statusCode != 401) {
          return handler.next(error);
        }

        // Prevent infinite refresh/retry loops.
        if (options.extra[_retryKey] == true) {
          forceLogoutIfCurrent(generation);

          return handler.reject(error);
        }

        String newAccessToken;

        // ------------------------------------------------------
        // REFRESH THE TOKEN
        // ------------------------------------------------------

        try {
          ensureCurrentSession(generation);

          newAccessToken = await refreshAccessToken(
            generation: generation,
            failedAuthorization: options.headers['Authorization']?.toString(),
          );

          ensureCurrentSession(generation);
        } on _InvalidSessionException {
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          forceLogoutIfCurrent(generation);

          return handler.reject(error);
        } on DioException catch (refreshError) {
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          final status = refreshError.response?.statusCode;

          // Invalid or revoked refresh token.
          if (status == 401 || status == 403) {
            forceLogoutIfCurrent(generation);
          }

          // Network failures and server errors should not
          // automatically log out the current user.
          return handler.reject(
            DioException(
              requestOptions: options,
              type: refreshError.type,
              message: 'Token refresh failed',
            ),
          );
        } catch (_) {
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          forceLogoutIfCurrent(generation);

          return handler.reject(error);
        }

        // ------------------------------------------------------
        // RETRY ORIGINAL REQUEST
        // ------------------------------------------------------

        if (!session.isCurrent(generation)) {
          return handler.reject(staleSessionError(options));
        }

        // Multipart uploads and streams may not be reusable.
        // Refresh credentials but require the caller to retry
        // the upload with a newly constructed request body.
        if (options.data is FormData || options.data is Stream) {
          return handler.reject(error);
        }

        options.headers['Authorization'] = 'Bearer $newAccessToken';

        options.extra[_retryKey] = true;

        // Keep the original generation.
        options.extra[_sessionGenerationKey] = generation;

        try {
          final response = await dio.fetch(options);

          // Check again after the retried HTTP request.
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          return handler.resolve(response);
        } on DioException catch (retryError) {
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          return handler.reject(retryError);
        } catch (_) {
          if (!session.isCurrent(generation)) {
            return handler.reject(staleSessionError(options));
          }

          return handler.reject(error);
        }
      },
    ),
  );

  ref.onDispose(() {
    dio.close(force: true);
  });

  return dio;
});
