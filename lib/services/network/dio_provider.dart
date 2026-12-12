import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/auth/auth_model.dart';
import '../../providers/auth/auth_notifier.dart';
import '../auth/access_coordinator.dart';
import '../auth/auth_service.dart';
import '../auth/session_guard.dart';

/// The transport itself belongs to one generation. An old service reference
/// (including multipart preparation and pagination) can never borrow B's JWT.
final dioProvider = Provider<Dio>((ref) {
  ref.watch(accountEpochProvider);
  final guard = ref.read(sessionGuardProvider);
  final snapshot = guard.snapshot;
  final coordinator = ref.read(accessCoordinatorProvider);
  final dio = createAuthTransport();
  bool current() => snapshot != null && guard.matches(snapshot);
  DioException stale(RequestOptions options) => DioException(
      requestOptions: options, type: DioExceptionType.cancel, message: 'Inactive session');
  void expire() {
    if (!current()) return;
    unawaited(Future<void>.microtask(() async {
      try {
        if (current()) await ref.read(authNotifierProvider.notifier).logoutIfCurrent(snapshot!);
      } catch (_) { /* a disposed app scope cannot be logged out again */ }
    }));
  }
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      if (!current() || options.uri.origin != Uri.parse(dio.options.baseUrl).origin) {
        return handler.reject(stale(options));
      }
      options.followRedirects = false;
      options.cancelToken = guard.cancelToken;
      try {
        final token = await coordinator.token(snapshot!);
        if (!current()) return handler.reject(stale(options));
        options.headers.removeWhere((key, _) => key.toLowerCase() == 'authorization');
        options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      } on InvalidSession {
        expire();
        handler.reject(stale(options));
      } catch (_) {
        handler.reject(DioException(requestOptions: options, message: 'Authentication temporarily unavailable'));
      }
    },
    onResponse: (response, handler) {
      if (!current()) return handler.reject(stale(response.requestOptions));
      handler.next(response);
    },
    onError: (error, handler) async {
      final options = error.requestOptions;
      if (!current()) return handler.reject(stale(options));
      if (error.response?.statusCode != 401) return handler.next(error);
      if (options.extra['sessionRetried'] == true) {
        expire();
        return handler.reject(error);
      }
      try {
        final header = options.headers['Authorization']?.toString();
        await coordinator.token(snapshot!, rejectedToken: header?.replaceFirst('Bearer ', ''));
        if (!current()) return handler.reject(stale(options));
        if (options.data is FormData || options.data is Stream) return handler.reject(error);
        options.extra['sessionRetried'] = true;
        final result = await dio.fetch<dynamic>(options);
        if (!current()) return handler.reject(stale(options));
        handler.resolve(result);
      } on InvalidSession {
        expire();
        handler.reject(stale(options));
      } on DioException catch (e) {
        if (!current()) return handler.reject(stale(options));
        handler.reject(DioException(requestOptions: options, type: e.type,
          response: e.response == null ? null : Response(requestOptions: options, statusCode: e.response?.statusCode),
          message: 'Request could not be completed'));
      } catch (_) {
        handler.reject(DioException(requestOptions: options, message: 'Authentication temporarily unavailable'));
      }
    },
  ));
  ref.onDispose(() => dio.close(force: true));
  return dio;
});
