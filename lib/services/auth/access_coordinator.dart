import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import '../../models/auth/auth_model.dart';
import '../storage/storage_service.dart';
import 'auth_service.dart';
import 'session_guard.dart';

final accessCoordinatorProvider = Provider<AccessCoordinator>((ref) => AccessCoordinator(
    ref.read(sessionGuardProvider), ref.read(storageServiceProvider), ref.read(authServiceProvider)));

/// Single flight for HTTP and sockets; a refresh never changes the stable sid.
class AccessCoordinator {
  final SessionGuard guard;
  final StorageService storage;
  final AuthService auth;
  Future<String>? _flight;
  SessionSnapshot? _flightSession;
  AccessCoordinator(this.guard, this.storage, this.auth);

  Future<AuthResponse> _read(SessionSnapshot snapshot) async {
    try {
      return await guard.withCredentialLock(() async {
        guard.requireCurrent(snapshot);
        final value = await storage.activeAccount();
        guard.requireCurrent(snapshot);
        if (value == null || value.sessionId != snapshot.sessionId || value.userId != snapshot.userId ||
            value.installationId != snapshot.installationId) throw const InvalidSession();
        return value;
      });
    } catch (_) { throw const InvalidSession(); }
  }
  bool _fresh(AuthResponse current) => JwtDecoder.getExpirationDate(current.accessToken)
      .isAfter(DateTime.now().add(const Duration(seconds: 30)));

  Future<String> token(SessionSnapshot snapshot, {String? rejectedToken, bool force = false}) async {
    guard.requireCurrent(snapshot);
    final current = await _read(snapshot);
    guard.requireCurrent(snapshot);
    if (_flight != null && identical(_flightSession, snapshot)) return _flight!;
    if (_fresh(current) && !force && (rejectedToken == null || rejectedToken != current.accessToken)) return current.accessToken;
    final task = _rotate(snapshot, current, rejectedToken, force);
    _flight = task;
    _flightSession = snapshot;
    try { return await task; }
    finally { if (identical(_flight, task)) { _flight = null; _flightSession = null; } }
  }

  Future<String> _rotate(SessionSnapshot snapshot, AuthResponse observed, String? rejectedToken, bool force) async {
    // A previous flight might have completed during the initial read. Re-read
    // before consuming the single-use refresh token (even if JWT text is equal).
    final current = await _read(snapshot);
    if (current.refreshToken != observed.refreshToken && _fresh(current)) return current.accessToken;
    if (!force && _fresh(current) && rejectedToken != null && rejectedToken != current.accessToken) return current.accessToken;
    guard.requireCurrent(snapshot);
    final next = await auth.refresh(current, cancelToken: guard.cancelToken);
    guard.requireCurrent(snapshot);
    try {
      await guard.withCredentialLock(() async {
        guard.requireCurrent(snapshot);
        await storage.replaceCredentials(next);
        guard.requireCurrent(snapshot);
      });
    } catch (_) { throw const InvalidSession(); }
    return next.accessToken;
  }
}
