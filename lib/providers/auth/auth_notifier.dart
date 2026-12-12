import 'dart:async';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import '../../models/auth/auth_model.dart';
import '../../models/auth/auth_state.dart';
import '../../services/auth/auth_service.dart';
import '../../services/auth/session_guard.dart';
import '../../services/storage/storage_service.dart';
import '../../services/storage/session_files.dart';
import '../job/job_provider.dart';
import '../job/map_provider.dart';
import '../form/form_provider.dart';
import '../asset/asset_provider.dart';
import '../notification/notification_provider.dart';
import '../../services/notification/notification_runtime.dart';

final authNotifierProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) =>
    AuthNotifier(ref, ref.read(authServiceProvider), ref.read(storageServiceProvider)));

class AuthNotifier extends StateNotifier<AuthState> {
  final Ref ref;
  final AuthService _auth;
  final StorageService _storage;
  SessionGuard get _guard => ref.read(sessionGuardProvider);
  bool _busy = false, _restorePending = false, _cleanupBlocked = false;
  bool _logoutRequested = false, _restoring = true;
  bool get canRestoreTap => !_logoutRequested && (_restoring || _guard.active);
  Future<void>? _transition, _revocationFlight, _cleanupFlight;
  Timer? _retryTimer;
  AuthNotifier(this.ref, this._auth, this._storage) : super(const AuthState()) {
    // Avoid re-entering a provider while it is being constructed.
    scheduleMicrotask(checkAuthStatus);
  }

  void _publish(AuthResponse auth) {
    _guard.startSession(auth);
    ref.read(accountEpochProvider.notifier).state = _guard.generation;
    state = AuthState(status: AuthStatus.authenticated, role: auth.role,
      username: auth.username, userId: auth.userId, sessionId: auth.sessionId,
      installationId: auth.installationId);
  }
  void _hideAccount() {
    _guard.endSession();
    state = const AuthState(status: AuthStatus.loading);
    ref.read(accountEpochProvider.notifier).state = _guard.generation;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    ref.read(notificationRuntimeProvider).suspend();
    // Remove old family entries as well as preventing reuse by a new epoch.
    ref.invalidate(assignedStepsFutureProvider);
    ref.invalidate(stepTimelineProvider);
    ref.invalidate(stepWorkLogsProvider);
    ref.invalidate(assignedFormsProvider);
    ref.invalidate(assignedAssetsProvider);
    ref.invalidate(notificationPreferencesProvider);
    ref.invalidate(mapMarkersProvider);
    ref.invalidate(workerNotificationsProvider);
  }
  void _signedOut([String? error]) {
    state = AuthState(status: AuthStatus.unauthenticated, errorMessage: error);
  }

  Future<void> checkAuthStatus() async {
    if (_busy || _guard.active || (!_restorePending && state.status != AuthStatus.initial)) return;
    _busy = true;
    _restoring = true;
    _restorePending = false;
    state = const AuthState(status: AuthStatus.loading);
    final task = _restore();
    _transition = task;
    try { await task; } finally { _busy = false; _transition = null; _restoring = false; }
    unawaited(retryRevocations());
  }
  Future<void> _restore() async {
    try {
      await ref.read(sessionFilesProvider).clear();
      final account = await _guard.withCredentialLock(() async {
        await _storage.eraseLegacy();
        if (await _storage.hasLogoutMarker()) await _storage.logout();
        return _storage.account(await _storage.read());
      });
      if (account == null) {
        unawaited(_finishLocalCleanup().catchError((Object _) {}));
        _signedOut();
        return;
      }
      // Even an unexpired access JWT is not proof of an active server session.
      // Refresh validates the installation and session before any UI is restored.
      final next = await _auth.refresh(account);
      await _guard.withCredentialLock(() => _storage.replaceCredentials(next));
      if (!_logoutRequested) _publish(next);
    } on DioException {
      // Network/5xx: retain credentials, but expose no authenticated UI.
      _restorePending = true;
      _signedOut('Session could not be verified. Reconnect and retry, or sign in again.');
    } catch (_) {
      await _discardAccount('Session expired or could not be restored. Please sign in again.');
    }
  }

  Future<void> login(String username, String password) async {
    if (_busy || _guard.active || _logoutRequested) return;
    _busy = true;
    _restoring = false;
    state = const AuthState(status: AuthStatus.loading);
    final task = _login(username, password);
    _transition = task;
    try { await task; } finally { _busy = false; _transition = null; }
    unawaited(retryRevocations());
  }
  Future<void> _login(String username, String password) async {
    try {
      // Recovery or switching after a failed offline restoration: discard old
      // credentials before sending a new login. No old bearer survives logout.
      if (_restorePending || _cleanupBlocked || await _storage.hasLogoutMarker() ||
          await _guard.withCredentialLock(() async => (await _storage.read())['account'] != null)) {
        await _guard.withCredentialLock(_storage.logout);
        _restorePending = false;
        _cleanupBlocked = false;
      }
      // A wait timeout aborts *login*, never releases a running native delete.
      // Retry sign-in after the native operation finishes; B cannot race A.
      await _finishLocalCleanup().timeout(const Duration(seconds: 12));
      await ref.read(sessionFilesProvider).clear();
      if (_logoutRequested) return;
      final install = await _guard.withCredentialLock(() async => _storage.installation(await _storage.read()));
      final response = await _auth.login(username, password, install);
      if (!isSessionSecret(response.revocationCapability) || JwtDecoder.isExpired(response.accessToken)) throw const InvalidSession();
      final nextInstall = install ?? InstallationCredentials(response.installationId, response.installationProof ?? '');
      if (nextInstall.id != response.installationId || (install != null && response.installationProof != null)) throw const InvalidSession();
      try {
        await _guard.withCredentialLock(() => _storage.establish(response, nextInstall));
      } catch (_) {
        // If secure persistence fails, do not activate the issued session.
        try { await _auth.revoke(response.sessionId, response.revocationCapability!); } catch (_) {}
        rethrow;
      }
      if (!_logoutRequested) _publish(response);
    } on TimeoutException {
      _signedOut('Device notification cleanup is still running. Please retry sign-in when it finishes.');
    } catch (_) {
      await _discardAccount('Sign-in failed. Check your credentials, connection and secure storage.');
    }
  }

  // Original signup was a mock; do not manufacture a session or use an
  // unconfirmed tenant registration contract.
  Future<void> signup(String username, String email, String password, String role) async {
    if (!_busy && !_guard.active) _signedOut('Contact your administrator to create a worker account.');
  }

  Future<void> logoutIfCurrent(SessionSnapshot snapshot) async {
    if (_guard.matches(snapshot)) await logout(unregisterDevice: false);
  }
  Future<void> logout({bool unregisterDevice = true}) async {
    // unregisterDevice is retained for existing callers; local privacy cleanup
    // and scoped revocation apply to manual and forced logout alike.
    if (_logoutRequested) return;
    _logoutRequested = true;
    _hideAccount();
    final prior = _transition;
    try {
      // Persist the privacy barrier even if a login/restore request is in flight.
      try { await _guard.withCredentialLock(_storage.markLogout); } catch (_) {}
      if (prior != null) await prior;
      _busy = true;
      await _discardAccount(null);
    } finally {
      _busy = false;
      _logoutRequested = false;
      unawaited(retryRevocations());
    }
  }
  Future<void> _discardAccount(String? message) async {
    if (_guard.active) _hideAccount();
    else ref.read(notificationRuntimeProvider).suspend();
    _restorePending = false;
    // Commit local logout BEFORE waiting for native/network work.
    try {
      await _guard.withCredentialLock(_storage.logout);
      _cleanupBlocked = false;
    } catch (_) {
      _cleanupBlocked = true;
      message = 'Secure logout could not be saved. Do not share this device until storage is repaired.';
    }
    unawaited(retryRevocations());
    try { await ref.read(sessionFilesProvider).clear(); } catch (_) {
      message ??= 'Private file cleanup failed. Sign-in requires successful local cleanup.';
    }
    // Local logout is complete after the durable tombstone and UI reset. Remote
    // revocation and offline Firebase deletion cannot hold the UI hostage.
    unawaited(_finishLocalCleanup().catchError((Object _) {}));
    _signedOut(message);
  }
  Future<void> _finishLocalCleanup() {
    final existing = _cleanupFlight;
    if (existing != null) return existing;
    final task = _cleanupNative();
    _cleanupFlight = task;
    return task.whenComplete(() { if (identical(_cleanupFlight, task)) _cleanupFlight = null; });
  }
  Future<void> _cleanupNative() async {
    if (_guard.active) return;
    bool needsCleanup = _cleanupBlocked;
    try {
      final data = await _guard.withCredentialLock(_storage.read);
      needsCleanup = needsCleanup || data['firebaseCleanup'] == true;
    } catch (_) { needsCleanup = true; }
    if (needsCleanup && !_guard.active) {
      final cleaned = await ref.read(notificationRuntimeProvider).deactivate();
      if (cleaned && !_cleanupBlocked) await _guard.withCredentialLock(_storage.firebaseCleaned);
    }
  }

  Future<void> onResume() async {
    if (_restorePending && !_busy && !_logoutRequested) await checkAuthStatus();
    if (!_guard.active && !_busy && !_logoutRequested && !_restorePending) {
      unawaited(_finishLocalCleanup().catchError((Object _) {}));
    }
    unawaited(retryRevocations());
  }

  /// Old sid/capability only. No account transport or Firebase operation here.
  Future<void> retryRevocations() {
    final existing = _revocationFlight;
    if (existing != null) return existing;
    final task = _drainRevocations();
    _revocationFlight = task;
    return task.whenComplete(() { if (identical(_revocationFlight, task)) _revocationFlight = null; });
  }
  Future<void> _drainRevocations() async {
    _retryTimer?.cancel();
    try {
      final entries = await _guard.withCredentialLock(() async => List<dynamic>.from((await _storage.read())['revocations'] as List));
      for (final raw in entries.take(32)) {
        if (raw is! Map || !isOpaqueId(raw['sessionId']) || !isSessionSecret(raw['revocationCapability'])) continue;
        final sid = raw['sessionId'] as String;
        final cap = raw['revocationCapability'] as String;
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final attempts = raw['attempts'] as int? ?? 0;
        final created = raw['createdAt'] as int? ?? 0;
        final expired = now - created >= const Duration(days: 30).inMilliseconds || attempts >= 20;
        if (!expired && (raw['nextAt'] as int? ?? 0) > now) continue;
        var remove = expired;
        if (!expired) {
          try { await _auth.revoke(sid, cap); remove = true; } catch (_) {}
        }
        await _guard.withCredentialLock(() async {
          final data = await _storage.read();
          final queue = List<dynamic>.from(data['revocations'] as List);
          final index = queue.indexWhere((e) => e is Map && e['sessionId'] == sid && e['revocationCapability'] == cap);
          if (index < 0) return;
          if (remove) { queue.removeAt(index); }
          else {
            final seconds = min(3600, 5 * (1 << min(attempts, 10))) + Random().nextInt(5);
            queue[index] = {...Map<String, dynamic>.from(raw), 'attempts': attempts + 1, 'nextAt': now + seconds * 1000};
          }
          data['revocations'] = queue;
          await _storage.write(data);
        });
      }
      final remaining = await _guard.withCredentialLock(() async => (await _storage.read())['revocations'] as List);
      if (remaining.isNotEmpty && mounted) _retryTimer = Timer(const Duration(seconds: 30), () => unawaited(retryRevocations()));
    } catch (_) {
      if (mounted) _retryTimer = Timer(const Duration(minutes: 1), () => unawaited(retryRevocations()));
    }
  }
  @override
  void dispose() { _retryTimer?.cancel(); super.dispose(); }
}
