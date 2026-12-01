import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final sessionGuardProvider = Provider<SessionGuard>((ref) {
  return SessionGuard();
});

class SessionGuard {
  int _generation = 0;
  bool _active = false;

  CancelToken _cancelToken = CancelToken();

  // Serialize credential operations.
  Future<void> _credentialQueue = Future<void>.value();

  int get generation => _generation;

  bool get active => _active;

  CancelToken get cancelToken => _cancelToken;

  void startSession() {
    // Cancel requests associated with the previous session.
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel('Previous session replaced');
    }

    _generation++;
    _active = true;
    _cancelToken = CancelToken();
  }

  void endSession() {
    _generation++;
    _active = false;

    // Cancel outstanding authenticated requests.
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel('Session ended');
    }
  }

  bool isCurrent(int generation) {
    return _active && generation == _generation;
  }

  // Execute credential operations sequentially.
  Future<T> withCredentialLock<T>(Future<T> Function() operation) {
    final result = _credentialQueue.then<T>((_) => operation());

    // Keep the queue usable even if an operation fails.
    _credentialQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return result;
  }

  // Wait until ongoing credential writes are finished.
  Future<void> waitForCredentialWrites() {
    return _credentialQueue;
  }
}
