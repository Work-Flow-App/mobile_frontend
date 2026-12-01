import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';

import 'package:mobile_frontend/config/env.dart';
import 'package:mobile_frontend/models/auth/auth_state.dart';
import 'package:mobile_frontend/services/auth/auth_service.dart';
import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:mobile_frontend/services/storage/storage_service.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/services/notification/notification_runtime.dart';

final StateNotifierProvider<AuthNotifier, AuthState> authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
      return AuthNotifier(
        ref,
        ref.read(authServiceProvider),
        ref.read(storageServiceProvider),
      );
    });

class AuthNotifier extends StateNotifier<AuthState> {
  final Ref ref;
  final AuthService _authService;
  final StorageService _storage;

  // Prevent overlapping authentication operations.
  bool _isAuthOperationInProgress = false;

  AuthNotifier(this.ref, this._authService, this._storage)
    : super(const AuthState()) {
    checkAuthStatus();
  }

  SessionGuard get _sessionGuard => ref.read(sessionGuardProvider);

  // ============================================================
  // RESTORE EXISTING SESSION
  // ============================================================

  Future<void> checkAuthStatus() async {
    if (_isAuthOperationInProgress || state.status != AuthStatus.initial) {
      return;
    }

    _isAuthOperationInProgress = true;

    try {
      final token = await _storage.getAccessToken();
      final refreshToken = await _storage.getRefreshToken();

      // No complete authenticated session.
      if (token == null ||
          token.isEmpty ||
          refreshToken == null ||
          refreshToken.isEmpty) {
        await _performLogout(unregisterDevice: false);
        return;
      }

      // Preserve existing behavior for expired access tokens.
      if (JwtDecoder.isExpired(token)) {
        await _performLogout(unregisterDevice: true);
        return;
      }

      final decodedToken = JwtDecoder.decode(token);

      final username = decodedToken['sub'] as String?;
      final rawRole = decodedToken['role'] as String?;

      if (username == null ||
          username.isEmpty ||
          rawRole == null ||
          rawRole.isEmpty) {
        throw Exception('Invalid authentication token');
      }

      final normalizedRole = rawRole.replaceFirst('ROLE_', '');

      // Start restored session before updating the UI.
      _sessionGuard.startSession();

      state = AuthState(
        status: AuthStatus.authenticated,
        role: normalizedRole,
        username: username,
      );
    } catch (_) {
      // Invalid, corrupted or unreadable credentials.
      await _performLogout(unregisterDevice: false);
    } finally {
      _isAuthOperationInProgress = false;
    }
  }

  // ============================================================
  // LOGIN
  // ============================================================

  Future<void> login(String username, String password) async {
    if (_isAuthOperationInProgress ||
        state.status == AuthStatus.authenticated) {
      return;
    }

    _isAuthOperationInProgress = true;

    state = const AuthState(status: AuthStatus.loading);

    try {
      final response = await _authService.login(username, password);

      await _establishSession(
        accessToken: response.accessToken,
        refreshToken: response.refreshToken,
      );
    } catch (e) {
      await _handleAuthenticationFailure(e);
    } finally {
      _isAuthOperationInProgress = false;
    }
  }

  // ============================================================
  // SIGNUP
  // ============================================================

  Future<void> signup(
    String username,
    String email,
    String password,
    String role,
  ) async {
    if (_isAuthOperationInProgress ||
        state.status == AuthStatus.authenticated) {
      return;
    }

    _isAuthOperationInProgress = true;

    state = const AuthState(status: AuthStatus.loading);

    try {
      final response = await _authService.signup(username, email, password);

      // Use the role from the backend-issued JWT,
      // not the role selected by the user.
      await _establishSession(
        accessToken: response.accessToken,
        refreshToken: response.refreshToken,
      );
    } catch (e) {
      await _handleAuthenticationFailure(e);
    } finally {
      _isAuthOperationInProgress = false;
    }
  }

  // ============================================================
  // ESTABLISH AUTHENTICATED SESSION
  // ============================================================

  Future<void> _establishSession({
    required String accessToken,
    required String refreshToken,
  }) async {
    if (accessToken.isEmpty || refreshToken.isEmpty) {
      throw Exception('Missing authentication credentials');
    }

    if (JwtDecoder.isExpired(accessToken)) {
      throw Exception('Received an expired access token');
    }

    final decodedToken = JwtDecoder.decode(accessToken);

    final username = decodedToken['sub'] as String?;
    final rawRole = decodedToken['role'] as String?;

    if (username == null ||
        username.isEmpty ||
        rawRole == null ||
        rawRole.isEmpty) {
      throw Exception('Invalid authentication token');
    }

    final normalizedRole = rawRole.replaceFirst('ROLE_', '');

    // 1. Save credentials before activating the session.
    await _storage.saveAuthData(
      accessToken: accessToken,
      refreshToken: refreshToken,
      role: normalizedRole,
    );

    // 2. Clear previous user caches.
    _clearJobCache();
    ref.invalidate(notificationPreferencesProvider);

    // 3. Start the new session generation.
    _sessionGuard.startSession();

    // 4. Publish authenticated state.
    state = AuthState(
      status: AuthStatus.authenticated,
      role: normalizedRole,
      username: username,
    );
  }

  // ============================================================
  // PUBLIC LOGOUT
  // ============================================================

  Future<void> logout({bool unregisterDevice = true}) async {
    if (_isAuthOperationInProgress) return;

    _isAuthOperationInProgress = true;

    try {
      await _performLogout(unregisterDevice: unregisterDevice);
    } finally {
      _isAuthOperationInProgress = false;
    }
  }

  // ============================================================
  // INTERNAL LOGOUT
  // ============================================================

  Future<void> _performLogout({required bool unregisterDevice}) async {
    // 1. Immediately invalidate the current session.
    // Old API requests must no longer update this session.
    _sessionGuard.endSession();

    state = const AuthState(status: AuthStatus.loading);

    await _sessionGuard.waitForCredentialWrites();

    String? accessToken;
    String? refreshToken;

    try {
      // 2. Capture outgoing credentials before clearing storage.
      try {
        accessToken = await _storage.getAccessToken();
        refreshToken = await _storage.getRefreshToken();
      } catch (_) {
        debugPrint('Could not read outgoing credentials');
      }

      final outgoingAccessToken = accessToken;
      final outgoingRefreshToken = refreshToken;

      // 3. Deactivate notifications and unregister the device.
      try {
        await ref
            .read(notificationRuntimeProvider)
            .deactivate(
              unregister: unregisterDevice,
              unregisterWith: unregisterDevice
                  ? (String pushToken) async {
                      if (outgoingAccessToken == null ||
                          outgoingAccessToken.isEmpty) {
                        throw StateError('Outgoing access token unavailable');
                      }

                      await _unregisterDeviceWithoutRefresh(
                        accessToken: outgoingAccessToken,
                        pushToken: pushToken,
                      );
                    }
                  : null,
            );
      } catch (_) {
        debugPrint('Notification cleanup failed');
      }

      // 4. Revoke the backend refresh token.
      if (unregisterDevice &&
          outgoingAccessToken != null &&
          outgoingAccessToken.isNotEmpty &&
          outgoingRefreshToken != null &&
          outgoingRefreshToken.isNotEmpty) {
        try {
          await _authService.logout(
            accessToken: outgoingAccessToken,
            refreshToken: outgoingRefreshToken,
          );
        } catch (_) {
          // Local logout must continue even when offline.
          debugPrint('Backend logout failed');
        }
      }
    } finally {
      // 5. Clear authentication credentials.
      String? cleanupError;

      try {
        await _storage.clearAll();
      } catch (_) {
        cleanupError = 'Could not completely clear local credentials.';
        debugPrint('Secure storage cleanup failed');
      }

      // 6. Remove previous user state.
      state = AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: cleanupError,
      );

      // 7. Clear user-specific provider caches.
      _clearJobCache();
      ref.invalidate(notificationPreferencesProvider);
    }
  }

  // ============================================================
  // FCM UNREGISTRATION WITHOUT AUTOMATIC JWT REFRESH
  // ============================================================

  Future<void> _unregisterDeviceWithoutRefresh({
    required String accessToken,
    required String pushToken,
  }) async {
    final logoutDio = Dio(
      BaseOptions(
        baseUrl: Env.baseUrl,
        connectTimeout: const Duration(seconds: 5),
        sendTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
      ),
    );

    try {
      await logoutDio.delete<void>(
        '/notifications/device-tokens',
        data: {'pushToken': pushToken},
      );
    } finally {
      logoutDio.close();
    }
  }

  // ============================================================
  // AUTHENTICATION FAILURE
  // ============================================================

  Future<void> _handleAuthenticationFailure(Object error) async {
    _sessionGuard.endSession();

    await _sessionGuard.waitForCredentialWrites();

    try {
      await _storage.clearAll();
    } catch (_) {
      debugPrint('Could not clear failed authentication data');
    }

    state = AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: error.toString().replaceFirst('Exception: ', ''),
    );

    _clearJobCache();
    ref.invalidate(notificationPreferencesProvider);
  }

  // ============================================================
  // CLEAR USER-SPECIFIC CACHES
  // ============================================================

  void _clearJobCache() {
    ref.invalidate(assignedStepsFutureProvider);
    ref.invalidate(stepTimelineProvider);
    ref.invalidate(stepWorkLogsProvider);
    ref.invalidate(filteredStepsProvider);
    ref.invalidate(selectedStepIdProvider);
  }
}
