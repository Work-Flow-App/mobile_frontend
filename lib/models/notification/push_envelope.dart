import '../auth/auth_model.dart';

/// Untrusted push data: never contains a route, title or business metadata.
class PushEnvelope {
  final String eventRef, bindingId;
  const PushEnvelope._(this.eventRef, this.bindingId);

  static PushEnvelope? parse(Object? data) {
    if (data is! Map || data.length != 3 || data['schemaVersion'] != '2' ||
        !isOpaqueId(data['eventRef']) || !isOpaqueId(data['bindingId'])) return null;
    return PushEnvelope._(data['eventRef'] as String, data['bindingId'] as String);
  }

  Map<String, String> toJson() => {
    'schemaVersion': '2', 'eventRef': eventRef, 'bindingId': bindingId,
  };
}

class DeviceBinding {
  final String id, sessionId, installationId, token;
  final int version;
  DeviceBinding.fromJson(Map<String, dynamic> json, this.token)
      : id = json['bindingId'] as String,
        sessionId = json['sessionId'] as String,
        installationId = json['installationId'] as String,
        version = json['bindingVersion'] as int {
    if (!isOpaqueId(id) || !isOpaqueId(sessionId) || !isOpaqueId(installationId) ||
        version < 1 || json['active'] != true || token.isEmpty || token.length > 512) {
      throw const InvalidSession();
    }
  }
  Map<String, dynamic> toJson() => {
    'bindingId': id, 'sessionId': sessionId, 'installationId': installationId,
    'bindingVersion': version, 'active': true, 'token': token,
  };
}
