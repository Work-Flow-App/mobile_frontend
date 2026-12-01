import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'package:mobile_frontend/models/auth/auth_state.dart';
import 'package:mobile_frontend/services/auth/auth_service.dart';
import 'package:mobile_frontend/services/storage/storage_service.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';
import 'package:mobile_frontend/services/notification/notification_runtime.dart';

// Explicit type definition to prevent circularity error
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
  bool _isLoggingOut = false;

  AuthNotifier(this.ref, this._authService, this._storage)
    : super(const AuthState()) {
    checkAuthStatus();
  }

  Future<void> checkAuthStatus() async {
    final token = await _storage.getAccessToken();
    final role = await _storage.getUserRole();

    if (token != null && token.isNotEmpty) {
      // Optional: Check if token is expired client-side
      if (JwtDecoder.isExpired(token)) {
        await logout();
        return;
      }

      Map<String, dynamic> decodedToken = JwtDecoder.decode(token);
      String username = decodedToken['sub'] ?? 'User';

      state = state.copyWith(
        status: AuthStatus.authenticated,
        role: role,
        username: username,
      );
    } else {
      state = state.copyWith(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login(String username, String password) async {
    state = state.copyWith(status: AuthStatus.loading);
    try {
      // 1. Call API
      final response = await _authService.login(username, password);

      // 2. Decode Token to get Role
      // The API returns "ROLE_WORKER" or "ROLE_ADMIN" inside the token
      Map<String, dynamic> decodedToken = JwtDecoder.decode(
        response.accessToken,
      );

      String rawRole = decodedToken['role'] ?? 'WORKER';

      // 3. Normalize Role (Remove 'ROLE_' prefix to match your app logic)
      // "ROLE_WORKER" -> "WORKER"
      // "ROLE_ADMIN"  -> "ADMIN"
      String normalizedRole = rawRole.replaceFirst('ROLE_', '');

      String tokenUsername = decodedToken['sub'] ?? username;

      // 4. Save to Secure Storage
      await _storage.saveAuthData(
        accessToken: response.accessToken,
        refreshToken: response.refreshToken,
        role: normalizedRole,
      );

      _clearJobCache();

      // 5. Update UI State
      state = state.copyWith(
        status: AuthStatus.authenticated,
        role: normalizedRole,
        username: tokenUsername,
      );
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: e.toString().replaceAll("Exception: ", ""),
      );
    }
  }

  Future<void> signup(
    String username,
    String email,
    String password,
    String role,
  ) async {
    state = state.copyWith(status: AuthStatus.loading);
    try {
      final response = await _authService.signup(username, email, password);

      await _storage.saveAuthData(
        accessToken: response.accessToken,
        refreshToken: response.refreshToken,
        role: role,
      );

      _clearJobCache();

      state = state.copyWith(
        status: AuthStatus.authenticated,
        role: role,
        username: username,
      );
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> logout({bool unregisterDevice = true}) async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;

    try {
      // 1. Deactivate notifications and unregister FCM token.
      try {
        await ref
            .read(notificationRuntimeProvider)
            .deactivate(unregister: unregisterDevice);
      } catch (_) {
        // Continue logout even if notification cleanup fails.
      }

      // 2. Revoke the backend refresh token on manual logout.
      if (unregisterDevice) {
        try {
          final accessToken = await _storage.getAccessToken();
          final refreshToken = await _storage.getRefreshToken();

          if (accessToken != null &&
              accessToken.isNotEmpty &&
              refreshToken != null &&
              refreshToken.isNotEmpty) {
            await _authService.logout(
              accessToken: accessToken,
              refreshToken: refreshToken,
            );
          }
        } catch (_) {
          // Backend logout may fail when offline or expired.
          // Local logout must still continue.
        }
      }
    } finally {
      try {
        // 3. Clear locally stored credentials.
        await _storage.clearAll();

        // 4. Clear cached user data.
        _clearJobCache();

        // 5. Reset authentication state.
        state = const AuthState(status: AuthStatus.unauthenticated);
      } finally {
        _isLoggingOut = false;
      }
    }
  }

  void _clearJobCache() {
    ref.invalidate(assignedStepsFutureProvider);
    ref.invalidate(stepTimelineProvider);
    ref.invalidate(stepWorkLogsProvider);
    ref.invalidate(filteredStepsProvider);
    ref.invalidate(selectedStepIdProvider);
  }
}
