import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/auth/auth_model.dart';

final sessionGuardProvider = Provider<SessionGuard>((ref) => SessionGuard());
/// Recreates account-scoped services and router on transitions.
final accountEpochProvider = StateProvider<int>((ref) => 0);

class SessionSnapshot {
  final int generation;
  final String userId, sessionId, installationId;
  const SessionSnapshot(this.generation, this.userId, this.sessionId, this.installationId);
}

class SessionGuard {
  int _generation = 0;
  SessionSnapshot? _snapshot;
  CancelToken _cancelToken = CancelToken();
  Future<void> _credentialQueue = Future<void>.value();
  int get generation => _generation;
  bool get active => _snapshot != null;
  SessionSnapshot? get snapshot => _snapshot;
  CancelToken get cancelToken => _cancelToken;

  void startSession(AuthResponse auth) {
    endSession();
    _snapshot = SessionSnapshot(_generation, auth.userId, auth.sessionId, auth.installationId);
    _cancelToken = CancelToken();
  }
  void endSession() {
    _generation++;
    _snapshot = null;
    if (!_cancelToken.isCancelled) _cancelToken.cancel('Session ended');
  }
  bool isCurrent(int generation) => active && generation == _generation;
  bool matches(SessionSnapshot snapshot) => identical(_snapshot, snapshot);
  void requireCurrent(SessionSnapshot snapshot) {
    if (!matches(snapshot)) throw const InvalidSession();
  }
  Future<T> withCredentialLock<T>(Future<T> Function() operation) {
    final result = _credentialQueue.then<T>((_) => operation());
    _credentialQueue = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
}

/// Do not allow old family keys to initiate work with a newer account service.
void requireAccountEpoch(Ref ref, int epoch) {
  final guard = ref.read(sessionGuardProvider);
  if (!guard.isCurrent(epoch)) throw const InvalidSession();
}
