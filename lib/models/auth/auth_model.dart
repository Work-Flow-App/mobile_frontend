import 'package:jwt_decoder/jwt_decoder.dart';

bool isOpaqueId(Object? value) => value is String && value.length == 36 &&
    RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(value);
bool isSessionSecret(Object? value) => value is String && value.length == 43 &&
    RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value);

class InvalidSession implements Exception {
  const InvalidSession();
}

class InstallationCredentials {
  final String id;
  final String proof;
  InstallationCredentials(this.id, this.proof) {
    if (!isOpaqueId(id) || !isSessionSecret(proof)) throw const InvalidSession();
  }
  factory InstallationCredentials.fromJson(Map<String, dynamic> json) =>
      InstallationCredentials(json['id'] as String, json['proof'] as String);
  Map<String, dynamic> toJson() => {'id': id, 'proof': proof};
}

/// The backend-issued stable identity and rotating credentials. JWT decoding
/// here is a consistency check only; the server authorizes every request.
class AuthResponse {
  final String accessToken, refreshToken, userId, sessionId, installationId;
  final String? installationProof, revocationCapability;
  final String username, role;

  AuthResponse.fromJson(Map<String, dynamic> json)
      : accessToken = json['accessToken'] as String,
        refreshToken = json['refreshToken'] as String,
        userId = json['userId'] as String,
        sessionId = json['sessionId'] as String,
        installationId = json['installationId'] as String,
        installationProof = json['installationProof'] as String?,
        revocationCapability = json['revocationCapability'] as String?,
        username = JwtDecoder.decode(json['accessToken'] as String)['sub'] as String,
        role = (JwtDecoder.decode(json['accessToken'] as String)['role'] as String).replaceFirst('ROLE_', '') {
    final claims = JwtDecoder.decode(accessToken);
    if (accessToken.isEmpty || !isSessionSecret(refreshToken) ||
        !RegExp(r'^[1-9][0-9]*$').hasMatch(userId) || !isOpaqueId(sessionId) ||
        !isOpaqueId(installationId) || claims['uid'] != userId ||
        claims['sid'] != sessionId || claims['exp'] is! int || username.isEmpty || role.isEmpty ||
        (installationProof != null && !isSessionSecret(installationProof)) ||
        (revocationCapability != null && !isSessionSecret(revocationCapability))) {
      throw const InvalidSession();
    }
  }

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken, 'refreshToken': refreshToken,
    'userId': userId, 'sessionId': sessionId, 'installationId': installationId,
    'revocationCapability': revocationCapability,
  };

  AuthResponse rotated(AuthResponse next) {
    if (next.userId != userId || next.sessionId != sessionId ||
        next.installationId != installationId || next.role != role ||
        next.username != username || next.installationProof != null ||
        next.revocationCapability != null || JwtDecoder.isExpired(next.accessToken)) {
      throw const InvalidSession();
    }
    return AuthResponse.fromJson({
      ...next.toJson(), 'revocationCapability': revocationCapability,
    });
  }
}
