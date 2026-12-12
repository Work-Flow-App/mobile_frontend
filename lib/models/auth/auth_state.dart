enum AuthStatus { initial, loading, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final String? errorMessage;
  final String? role; // 'ADMIN', 'WORKER', etc.
  final String? username;
  final String? userId, sessionId, installationId;

  const AuthState({
    this.status = AuthStatus.initial,
    this.errorMessage,
    this.role,
    this.username,
    this.userId, this.sessionId, this.installationId,
  });

  AuthState copyWith({
    AuthStatus? status,
    String? errorMessage,
    String? role,
    String? username,
    String? userId, String? sessionId, String? installationId,
  }) {
    return AuthState(
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      role: role ?? this.role,
      username: username ?? this.username,
      userId: userId ?? this.userId, sessionId: sessionId ?? this.sessionId,
      installationId: installationId ?? this.installationId,
    );
  }
}
