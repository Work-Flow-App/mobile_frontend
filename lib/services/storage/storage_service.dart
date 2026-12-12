import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../models/auth/auth_model.dart';
import '../../models/notification/push_envelope.dart';

final storageServiceProvider = Provider((ref) => StorageService());

/// One secure journal for installation, credentials, sequence and revocations.
/// All read/modify/write operations are serialized by SessionGuard.
class StorageService {
  final FlutterSecureStorage _storage;
  StorageService({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );
  static const _key = 'sessionJournalV2';
  static const _marker = 'sessionLogoutPendingV2';
  static const _legacy = [
    'accessToken',
    'refreshToken',
    'userRole',
    'registeredFcmToken',
  ];

  Future<Map<String, dynamic>> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) {
      return {
        'version': 2,
        'revocations': <dynamic>[],
        'firebaseCleanup': true,
      };
    }
    final result = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (result['version'] != 2 || result['revocations'] is! List) {
      throw const InvalidSession();
    }
    return result;
  }

  Future<void> write(Map<String, dynamic> value) =>
      _storage.write(key: _key, value: jsonEncode(value));
  Future<void> markLogout() => _storage.write(key: _marker, value: '1');
  Future<bool> hasLogoutMarker() async =>
      await _storage.read(key: _marker) != null;
  Future<void> eraseLegacy() async {
    for (final key in _legacy) {
      await _storage.delete(key: key);
    }
  }

  InstallationCredentials? installation(Map<String, dynamic> data) {
    final value = data['installation'];
    return value == null
        ? null
        : InstallationCredentials.fromJson(
            Map<String, dynamic>.from(value as Map),
          );
  }

  AuthResponse? account(Map<String, dynamic> data) {
    final value = data['account'];
    if (value == null) return null;
    final result = AuthResponse.fromJson(
      Map<String, dynamic>.from(value as Map),
    );
    if (installation(data)?.id != result.installationId ||
        !isSessionSecret(result.revocationCapability)) {
      throw const InvalidSession();
    }
    return result;
  }

  Future<AuthResponse?> activeAccount() async {
    if (await hasLogoutMarker()) throw const InvalidSession();
    return account(await read());
  }

  Future<void> establish(
    AuthResponse auth,
    InstallationCredentials install,
  ) async {
    if (await hasLogoutMarker() ||
        auth.installationId != install.id ||
        !isSessionSecret(auth.revocationCapability)) {
      throw const InvalidSession();
    }
    final data = await read();
    data['installation'] = install.toJson();
    data['account'] = auth.toJson();
    data['sequence'] = 0;
    data.remove('binding');
    data['firebaseCleanup'] = false;
    await write(data);
  }

  Future<void> replaceCredentials(AuthResponse auth) async {
    final data = await read();
    final previous = account(data);
    if (await hasLogoutMarker() ||
        previous == null ||
        previous.sessionId != auth.sessionId ||
        previous.userId != auth.userId ||
        previous.installationId != auth.installationId ||
        previous.revocationCapability != auth.revocationCapability) {
      throw const InvalidSession();
    }
    data['account'] = auth.toJson();
    await write(data);
  }

  Future<int> reserveSequence(String sid) async {
    final data = await read();
    if (await hasLogoutMarker() || account(data)?.sessionId != sid) {
      throw const InvalidSession();
    }
    final previous = data['sequence'];
    if (previous is! int || previous < 0 || previous >= 9007199254740990) {
      throw const InvalidSession();
    }
    final next = previous + 1;
    data['sequence'] = next;
    // Keep last known binding for exact permission cleanup and cold-tap
    // buffering. It is never activated from disk without a server response.
    await write(data);
    return next;
  }

  Future<void> saveBinding(DeviceBinding binding, int sequence) async {
    final data = await read();
    final current = account(data);
    if (await hasLogoutMarker() ||
        current?.sessionId != binding.sessionId ||
        current?.installationId != binding.installationId ||
        data['sequence'] != sequence) {
      throw const InvalidSession();
    }
    data['binding'] = binding.toJson();
    await write(data);
  }

  Future<void> clearBinding(String sid) async {
    final data = await read();
    if (await hasLogoutMarker() || account(data)?.sessionId != sid) {
      throw const InvalidSession();
    }
    data.remove('binding');
    await write(data);
  }

  /// Persist a tombstone before removing credentials. If interrupted after the
  /// marker, restoration must finish logout rather than restore that session.
  Future<void> logout() async {
    // Either durable write can independently prevent restoring the old account.
    try {
      await markLogout();
    } catch (_) {}
    final data = await read();
    final raw = data['account'];
    if (raw is Map &&
        isOpaqueId(raw['sessionId']) &&
        isSessionSecret(raw['revocationCapability'])) {
      final queue = List<dynamic>.from(data['revocations'] as List);
      queue.removeWhere((e) => e is! Map || e['sessionId'] == raw['sessionId']);
      queue.add({
        'sessionId': raw['sessionId'],
        'revocationCapability': raw['revocationCapability'],
        'createdAt': DateTime.now().toUtc().millisecondsSinceEpoch,
        'attempts': 0,
        'nextAt': 0,
      });
      data['revocations'] = queue.length > 32
          ? queue.sublist(queue.length - 32)
          : queue;
    }
    data.remove('account');
    data.remove('binding');
    data.remove('sequence');
    data['firebaseCleanup'] = true;
    await write(data);
    await eraseLegacy();
    await _storage.delete(key: _marker);
  }

  Future<void> firebaseCleaned() async {
    final data = await read();
    if (data['account'] != null) return;
    data['firebaseCleanup'] = false;
    await write(data);
  }
}
