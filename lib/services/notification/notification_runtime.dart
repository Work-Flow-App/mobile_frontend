import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../../config/env.dart';
import '../../models/auth/auth_model.dart';
import '../../models/notification/push_envelope.dart';
import '../../models/notification/worker_notification.dart';
import '../../providers/auth/auth_notifier.dart';
import '../../providers/job/job_provider.dart';
import '../../providers/notification/notification_provider.dart';
import '../auth/access_coordinator.dart';
import '../auth/session_guard.dart';
import '../storage/storage_service.dart';
import 'notification_api.dart';

final notificationRuntimeProvider = Provider<NotificationRuntime>((ref) {
  final runtime = NotificationRuntime(ref);
  ref.onDispose(runtime.dispose);
  return runtime;
});

typedef NotificationOpen = Future<void> Function(WorkerNotification, SessionSnapshot, bool Function());

/// One app-lifetime coordinator. The native lane serializes all shared Firebase
/// operations, local show/cancel, and registrations. No destructive operation
/// is timed out and then allowed to continue concurrently with a new login.
class NotificationRuntime {
  final Ref _ref;
  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();
  NotificationRuntime(this._ref);
  SessionGuard get _guard => _ref.read(sessionGuardProvider);
  StorageService get _storage => _ref.read(storageServiceProvider);
  NotificationApi get _api => _ref.read(notificationApiProvider);
  bool get _mobile => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  bool get _fcm => _mobile && Firebase.apps.isNotEmpty;
  bool _disposed = false, _configured = false, _localReady = false;
  SessionSnapshot? _session;
  DeviceBinding? _binding;
  Future<void> _nativeLane = Future<void>.value();
  Future<void>? _configuration;
  Future<bool>? _cleanup;
  NotificationOpen? _onOpen;
  bool Function()? _canBufferTap;
  StreamSubscription<RemoteMessage>? _foreground, _opened;
  StreamSubscription<String>? _tokens;
  int _requested = 0, _handled = 0, _registrationFailures = 0;
  String? _lastObservedToken;
  bool _registrationQueued = false, _askedPermission = false, _collisionRecoveryUsed = false;
  Timer? _registrationRetry, _freshness, _socketRetry, _socketExpiry, _socketHandshake, _socketHealthy, _reconcileTimer;
  StompClient? _socket;
  int _socketInstance = 0, _socketFailures = 0;
  bool _connecting = false;
  String? _rejectedSocketToken;
  ({PushEnvelope envelope, String sid, DateTime expires})? _pending;
  final Set<String> _displayed = {}, _openedEvents = {}, _processing = {};

  bool _current(SessionSnapshot s) => !_disposed && identical(_session, s) && _guard.matches(s);
  bool _accept(SessionSnapshot s, PushEnvelope e) => _current(s) && _binding?.id == e.bindingId &&
      _binding?.sessionId == s.sessionId && _binding?.installationId == s.installationId;
  Future<T> _native<T>(Future<T> Function() action) {
    final task = _nativeLane.then<T>((_) => action());
    _nativeLane = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return task;
  }

  Future<void> configure({required NotificationOpen onOpen, required bool Function() canBufferTap}) {
    _onOpen = onOpen;
    _canBufferTap = canBufferTap;
    return _configuration ??= _native(_configureNative);
  }
  Future<void> _configureNative() async {
    if (_configured || _disposed) return;
    _configured = true;
    if (!_mobile) return;
    try {
      await _local.initialize(settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ), onDidReceiveNotificationResponse: (response) => _localTap(response.payload));
      _localReady = true;
      final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel('workflow_default', 'Workflow updates', importance: Importance.defaultImportance));
      await android?.createNotificationChannel(const AndroidNotificationChannel('workflow_high_importance', 'Important workflow alerts', importance: Importance.high));
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) _localTap(launch?.notificationResponse?.payload, cold: true);
    } catch (_) { debugPrint('Local notification setup unavailable'); }
    if (!_fcm || _disposed) return;
    try {
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: false, badge: false, sound: false);
      _foreground = FirebaseMessaging.onMessage.listen((message) {
        final envelope = PushEnvelope.parse(message.data);
        if (envelope != null) unawaited(_receive(envelope, open: false));
      });
      _opened = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final envelope = PushEnvelope.parse(message.data);
        if (envelope != null) unawaited(_receive(envelope, open: true));
      });
      _tokens = FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        final s = _session;
        if (s != null && _current(s) && _binding?.token != token && _lastObservedToken != token) {
          _lastObservedToken = token;
          _requestRegistration(s, changedToken: true);
        }
      });
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      final envelope = PushEnvelope.parse(initial?.data);
      if (envelope != null) unawaited(_receive(envelope, open: true, cold: true));
    } catch (_) { debugPrint('Firebase notification setup unavailable'); }
  }
  void _localTap(String? payload, {bool cold = false}) {
    if (payload == null || payload.length > 512) return;
    try {
      final envelope = PushEnvelope.parse(jsonDecode(payload));
      if (envelope != null) unawaited(_receive(envelope, open: true, cold: cold));
    } catch (_) { /* malformed, untrusted payload */ }
  }

  void activate() {
    final s = _guard.snapshot;
    if (_disposed || s == null || identical(_session, s)) return;
    _session = s;
    _binding = null;
    _lastObservedToken = null;
    _askedPermission = false;
    _collisionRecoveryUsed = false;
    _registrationFailures = _socketFailures = 0;
    _rejectedSocketToken = null;
    _reconcile(s);
    unawaited(_connect(s));
    _requestRegistration(s);
    _freshness?.cancel();
    _freshness = Timer.periodic(const Duration(minutes: 15), (_) {
      if (_current(s)) _requestRegistration(s);
    });
  }

  void _requestRegistration(SessionSnapshot s, {bool retry = false, bool changedToken = false}) {
    if (!_current(s) || !_fcm) return;
    if (_registrationQueued && !changedToken) return;
    if (!retry) _registrationFailures = 0;
    _registrationRetry?.cancel();
    ++_requested;
    // Coalesce resume/refresh duplicates. A real token change invalidates
    // the local binding immediately; same-token freshness keeps valid taps.
    if (changedToken) _binding = null;
    if (_registrationQueued) return;
    _registrationQueued = true;
    unawaited(_native(() async {
      try {
        while (_current(s) && _handled != _requested) {
          final ticket = _requested;
          _handled = ticket;
          await _register(s, ticket);
        }
      } finally {
        _registrationQueued = false;
        final next = _session;
        if (next != null && _current(next) && _handled != _requested) _requestRegistration(next, changedToken: true);
      }
    }).catchError((Object _) { debugPrint('Notification registration unavailable'); }));
  }
  Future<void> _register(SessionSnapshot s, int ticket) async {
    bool latest() => _current(s) && _requested == ticket;
    if (!latest()) return;
    final api = _api; // fixed generation transport
    try {
      final messaging = FirebaseMessaging.instance;
      var permission = await messaging.getNotificationSettings();
      if (!latest()) return;
      if (!_askedPermission && (permission.authorizationStatus == AuthorizationStatus.notDetermined ||
          (defaultTargetPlatform == TargetPlatform.android && permission.authorizationStatus == AuthorizationStatus.denied))) {
        _askedPermission = true;
        permission = await messaging.requestPermission(alert: true, badge: false, sound: true);
        if (!latest()) return;
      }
      if (permission.authorizationStatus != AuthorizationStatus.authorized && permission.authorizationStatus != AuthorizationStatus.provisional) {
        _binding = null;
        // Use the last persisted binding, never delete by a token string.
        final old = await _guard.withCredentialLock(() async {
          _guard.requireCurrent(s);
          final data = await _storage.read();
          final raw = data['binding'];
          return raw is Map ? raw['bindingId'] : null;
        });
        if (!latest()) return;
        // Persist only after the DELETE succeeds so permission cleanup can retry.
        if (isOpaqueId(old)) await api.unregisterDevice(old as String);
        if (!latest()) return;
        await _guard.withCredentialLock(() async { if (latest()) await _storage.clearBinding(s.sessionId); });
        if (latest()) await messaging.setAutoInitEnabled(false);
        return;
      }
      await messaging.setAutoInitEnabled(true);
      if (!latest()) return;
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final apns = await messaging.getAPNSToken();
        if (!latest()) return;
        if (apns == null) { _retryRegistration(s); return; }
      }
      final token = await messaging.getToken();
      if (!latest()) return;
      if (token == null || token.isEmpty || token.length > 512 || RegExp(r'\s').hasMatch(token)) { _retryRegistration(s); return; }
      _lastObservedToken = token;
      if (_binding?.token != token) _binding = null;
      final sequence = await _guard.withCredentialLock(() async {
        if (!latest()) throw const InvalidSession();
        return _storage.reserveSequence(s.sessionId);
      });
      if (!latest()) return;
      final binding = await api.registerDevice(token, defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID', s.installationId, sequence);
      if (!latest()) return;
      if (binding.sessionId != s.sessionId || binding.installationId != s.installationId) throw const InvalidSession();
      await _guard.withCredentialLock(() async {
        if (!latest()) return;
        await _storage.saveBinding(binding, sequence);
      });
      if (!latest()) return;
      _binding = binding;
      _registrationFailures = 0;
      _openPending(s);
    } on DioException catch (error) {
      if (!latest()) return;
      _binding = null;
      if (error.response?.statusCode == 409 && !_collisionRecoveryUsed) {
        // New installation may have inherited a provider token. One controlled
        // regeneration, only while still owning the native lane/current session.
        _collisionRecoveryUsed = true;
        _binding = null;
        _lastObservedToken = null;
        try { await FirebaseMessaging.instance.deleteToken(); } catch (_) {}
        if (latest()) _retryRegistration(s);
      } else if (error.response?.statusCode != 401 && error.response?.statusCode != 403) {
        _retryRegistration(s);
      }
    } on InvalidSession {
      if (latest()) { _binding = null; unawaited(_forceLogout(s)); }
    } catch (_) {
      if (latest()) { _binding = null; _retryRegistration(s); }
    }
  }
  void _retryRegistration(SessionSnapshot s) {
    if (!_current(s) || _registrationFailures >= 6) return;
    final delay = min(60, 2 * (1 << _registrationFailures++)) + Random().nextInt(3);
    _registrationRetry?.cancel();
    _registrationRetry = Timer(Duration(seconds: delay), () => _requestRegistration(s, retry: true));
  }

  Future<void> _receive(PushEnvelope envelope, {required bool open, bool cold = false}) async {
    final s = _session;
    if (s == null || !_accept(s, envelope)) {
      if (open && cold && _canBufferTap?.call() == true) await _bufferCold(envelope);
      return;
    }
    final key = '${envelope.bindingId}:${envelope.eventRef}';
    final seen = open ? _openedEvents : _displayed;
    final processingKey = '${open ? 'open' : 'show'}:$key';
    if (seen.contains(key) || !_processing.add(processingKey)) return;
    final api = _api;
    try {
      final owned = await api.fetchByReference(envelope.eventRef);
      if (!_accept(s, envelope)) return;
      if (open) {
        _remember(seen, key);
        final callback = _onOpen;
        if (callback != null && _accept(s, envelope)) await callback(owned, s, () => _accept(s, envelope));
      } else {
        _reconcile(s);
        if (owned.stepId != null && _accept(s, envelope)) _ref.invalidate(assignedStepsFutureProvider(_ref.read(accountEpochProvider)));
        // Read/prefs may change after delivery; no private tray content ever.
        if (owned.isRead) return;
        final prefs = await api.preferences();
        if (!_accept(s, envelope) || prefs.any((p) => p.type == owned.type && !p.pushEnabled)) return;
        await _native(() async {
          if (!_accept(s, envelope) || !_localReady) return;
          final permission = await FirebaseMessaging.instance.getNotificationSettings();
          if (!_accept(s, envelope) || (permission.authorizationStatus != AuthorizationStatus.authorized && permission.authorizationStatus != AuthorizationStatus.provisional)) return;
          _remember(seen, key);
          await _local.show(id: owned.id! % 2147483647, title: 'WorkFloow', body: 'You have a new update.',
            notificationDetails: NotificationDetails(
              android: AndroidNotificationDetails(
                owned.isHighPriority ? 'workflow_high_importance' : 'workflow_default',
                owned.isHighPriority ? 'Important workflow alerts' : 'Workflow updates',
                importance: owned.isHighPriority ? Importance.high : Importance.defaultImportance,
                priority: owned.isHighPriority ? Priority.high : Priority.defaultPriority,
              ),
              iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBadge: false),
            ), payload: jsonEncode(envelope.toJson()));
        });
      }
    } catch (_) { /* no canonical ownership or temporary failure: no action */ }
    finally { if (_current(s)) _processing.remove(processingKey); }
  }
  void _remember(Set<String> set, String key) {
    set.add(key);
    if (set.length > 256) set.remove(set.first);
  }
  Future<void> _bufferCold(PushEnvelope envelope) async {
    final generation = _guard.generation;
    try {
      final sid = await _guard.withCredentialLock(() async {
        if (await _storage.hasLogoutMarker()) return null;
        final data = await _storage.read();
        final account = _storage.account(data);
        final binding = data['binding'];
        return account != null && binding is Map && binding['bindingId'] == envelope.bindingId &&
            binding['sessionId'] == account.sessionId && binding['installationId'] == account.installationId ? account.sessionId : null;
      });
      if (_disposed || sid == null || _canBufferTap?.call() != true) return;
      final active = _session;
      if (active != null && _accept(active, envelope) && active.sessionId == sid) {
        unawaited(_receive(envelope, open: true));
      } else if (generation == _guard.generation || (active != null && active.sessionId == sid)) {
        _pending = (envelope: envelope, sid: sid, expires: DateTime.now().add(const Duration(minutes: 2)));
      }
    } catch (_) { /* fail closed */ }
  }
  void _openPending(SessionSnapshot s) {
    final pending = _pending;
    _pending = null;
    if (pending != null && pending.sid == s.sessionId && pending.expires.isAfter(DateTime.now()) && _accept(s, pending.envelope)) {
      unawaited(_receive(pending.envelope, open: true));
    }
  }

  void _reconcile(SessionSnapshot s) {
    if (!_current(s)) return;
    if (_reconcileTimer?.isActive ?? false) return;
    _reconcileTimer = Timer(const Duration(milliseconds: 150), () async {
      if (!_current(s)) return;
      final notifier = _ref.read(workerNotificationsProvider.notifier);
      await notifier.refresh();
      if (_current(s)) await notifier.refreshCount();
    });
  }

  Future<void> _connect(SessionSnapshot s) async {
    if (!_current(s) || _socket != null || _connecting) return;
    _socketRetry?.cancel();
    _connecting = true;
    final instance = ++_socketInstance;
    bool currentSocket() => _current(s) && instance == _socketInstance;
    String? usedToken;
    try {
      final uri = Uri.parse(Env.notificationSocketUrl);
      final apiUri = Uri.parse(Env.baseUrl);
      if (uri.host != apiUri.host || uri.port != apiUri.port || uri.scheme != apiUri.scheme || uri.userInfo.isNotEmpty) {
        debugPrint('Untrusted notification socket configuration');
        return;
      }
      final token = await _ref.read(accessCoordinatorProvider).token(s, rejectedToken: _rejectedSocketToken);
      usedToken = token;
      if (!currentSocket()) return;
      late final StompClient client;
      void failed() {
        if (!currentSocket()) return;
        _rejectedSocketToken = token;
        _dropSocket();
        _scheduleSocket(s);
      }
      client = StompClient(config: StompConfig.sockJS(
        url: Env.notificationSocketUrl,
        stompConnectHeaders: {'Authorization': 'Bearer $token'},
        reconnectDelay: Duration.zero,
        connectionTimeout: const Duration(seconds: 10),
        onConnect: (_) {
          if (!currentSocket() || !identical(_socket, client)) return;
          _socketHandshake?.cancel();
          _socketHealthy?.cancel();
          _socketHealthy = Timer(const Duration(seconds: 30), () { if (currentSocket()) _socketFailures = 0; });
          _rejectedSocketToken = null;
          client.subscribe(destination: '/user/queue/notifications', callback: (frame) {
            if (!currentSocket() || !identical(_socket, client) || frame.body == null) return;
            try {
              final body = jsonDecode(frame.body!);
              if (body is! Map) return;
              if (body['type'] == 'FORCE_LOGOUT') {
                // Current backend closes revoked sockets rather than broadcasting.
                // Only an explicitly targeted control frame is ever accepted.
                if (body['sessionId'] == s.sessionId) unawaited(_forceLogout(s));
                return;
              }
              if (body['userId'] != null && body['userId'].toString() != s.userId) return;
              if (body['id'] == null || body['type'] is! String) return;
              // REST is the sole source of truth; no unread increments from frames.
              _reconcile(s);
              if (currentSocket()) _ref.invalidate(assignedStepsFutureProvider(_ref.read(accountEpochProvider)));
            } catch (_) { /* invalid frame */ }
          });
          _reconcile(s);
        },
        onDisconnect: (_) => failed(),
        onStompError: (_) => failed(),
        onWebSocketError: (_) => failed(),
        onWebSocketDone: failed,
      ));
      _socket = client;
      _socketHandshake = Timer(const Duration(seconds: 15), failed);
      client.activate();
      final until = JwtDecoder.getExpirationDate(token).difference(DateTime.now()) - const Duration(seconds: 15);
      _socketExpiry = Timer(until.inSeconds < 1 ? const Duration(seconds: 1) : until, failed);
    } on InvalidSession {
      if (currentSocket()) unawaited(_forceLogout(s));
    } catch (_) {
      if (currentSocket()) {
        _rejectedSocketToken = usedToken ?? _rejectedSocketToken;
        _dropSocket();
        _scheduleSocket(s);
      }
    } finally { if (instance == _socketInstance) _connecting = false; }
  }
  Future<void> _forceLogout(SessionSnapshot s) async {
    if (_current(s)) await _ref.read(authNotifierProvider.notifier).logoutIfCurrent(s);
  }
  void _dropSocket() {
    ++_socketInstance;
    _connecting = false;
    _socketExpiry?.cancel();
    _socketHandshake?.cancel();
    _socketHealthy?.cancel();
    final old = _socket;
    _socket = null;
    try { old?.deactivate(); } catch (_) {}
  }
  void _scheduleSocket(SessionSnapshot s) {
    if (!_current(s)) return;
    final delay = min(60, 2 * (1 << min(_socketFailures++, 5))) + Random().nextInt(3);
    _socketRetry?.cancel();
    _socketRetry = Timer(Duration(seconds: delay), () => unawaited(_connect(s)));
  }
  void onResume() {
    final s = _session;
    if (s == null || !_current(s)) return;
    _reconcile(s);
    if (_socket == null && !_connecting && !(_socketRetry?.isActive ?? false)) unawaited(_connect(s));
    _requestRegistration(s);
  }

  /// Synchronous privacy barrier; safe even while a plugin or HTTP call awaits.
  void suspend() {
    _session = null;
    _binding = null;
    ++_requested;
    _handled = _requested;
    _pending = null;
    _displayed.clear(); _openedEvents.clear(); _processing.clear();
    _registrationRetry?.cancel(); _freshness?.cancel(); _socketRetry?.cancel(); _reconcileTimer?.cancel();
    _dropSocket();
  }
  Future<bool> deactivate() {
    // A stale caller cannot suspend an already authenticated replacement.
    if (_guard.active) return Future.value(false);
    suspend();
    final previous = _cleanup;
    if (previous != null) return previous;
    final task = _native(() async {
      var ok = true;
      // Called only during serialized signed-out transitions, never after B starts.
      if (_guard.active) return false;
      if (_mobile) {
        try {
          // Cancel even before normal listener setup (startup recovery).
          if (!_localReady) {
            await _local.initialize(settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
            ));
          }
          await _local.cancelAll();
        } catch (_) { ok = false; }
      }
      if (_fcm) {
        try { await FirebaseMessaging.instance.setAutoInitEnabled(false); } catch (_) { ok = false; }
        try { await FirebaseMessaging.instance.deleteToken(); } catch (_) { ok = false; }
      } else if (_mobile) { ok = false; }
      return ok;
    });
    _cleanup = task;
    return task.whenComplete(() { if (identical(_cleanup, task)) _cleanup = null; });
  }
  void dispose() {
    suspend();
    _disposed = true;
    _foreground?.cancel(); _opened?.cancel(); _tokens?.cancel();
  }
}
