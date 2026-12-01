import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/config/env.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/services/notification/notification_api.dart';
import 'package:mobile_frontend/services/storage/storage_service.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';

final notificationRuntimeProvider = Provider<NotificationRuntime>((ref) {
  final instance = NotificationRuntime(ref, ref.read(notificationApiProvider));
  ref.onDispose(instance.dispose);
  return instance;
});

/// Lives for the app process; activates only while a worker is authenticated.
/// FCM notification messages display automatically in background/terminated
/// states. We show a local notification ONLY while foregrounded.
class NotificationRuntime {
  final Ref _ref;
  final NotificationApi _api;
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  StompClient? _stomp;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  StreamSubscription<String>? _tokenSubscription;
  Future<void> Function(WorkerNotification)? _onOpen;
  Future<void> Function()? _onForceLogout;
  bool Function()? _canBufferTap;
  WorkerNotification? _pendingOpen;
  bool _configured = false;
  bool _active = false;
  bool _localReady = false;
  int _generation = 0;
  String? _registeredToken;
  Future<void>? _registrationInFlight;
  String? _lastOpenKey;
  DateTime? _lastOpenTime;

  NotificationRuntime(this._ref, this._api);

  Future<void> configure({
    required Future<void> Function(WorkerNotification) onOpen,
    required Future<void> Function() onForceLogout,
    required bool Function() canBufferTap,
  }) async {
    _onOpen = onOpen;
    _onForceLogout = onForceLogout;
    _canBufferTap = canBufferTap;
    if (_configured) return;
    _configured = true;
    if (Firebase.apps.isEmpty || kIsWeb) {
      debugPrint(
        'Firebase is not configured on this device. REST inbox still works.',
      );
      return;
    }

    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null) return;
          try {
            final data = Map<String, dynamic>.from(jsonDecode(payload));
            _handleOpen(WorkerNotification.fromPush(data));
          } catch (e) {
            debugPrint('Invalid local notification payload: $e');
          }
        },
      );
      _localReady = true;
      final android = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'workflow_default',
          'Workflow updates',
          description: 'Task and conversation updates',
          importance: Importance.defaultImportance,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'workflow_high_importance',
          'Important workflow alerts',
          description: 'Urgent workflow and SLA alerts',
          importance: Importance.high,
        ),
      );
      final launch = await _local.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && payload != null) {
        final data = Map<String, dynamic>.from(jsonDecode(payload));
        _handleOpen(WorkerNotification.fromPush(data));
      }
    } catch (e) {
      debugPrint('Local notifications initialization failed: $e');
    }

    try {
      // Native foreground alerts are disabled to prevent duplicate banners;
      // flutter_local_notifications displays the one foreground alert.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: false,
            badge: false,
            sound: false,
          );
      _foregroundSubscription = FirebaseMessaging.onMessage.listen((message) {
        if (!_active) return;
        final notification = WorkerNotification.fromPush(
          message.data,
          title: message.notification?.title,
          body: message.notification?.body,
        );
        _ref.read(workerNotificationsProvider.notifier).refresh();
        _ref.read(workerNotificationsProvider.notifier).refreshCount();
        _ref.invalidate(assignedStepsFutureProvider);
        _showForegroundNotification(notification, message.data);
      });
      _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen((
        message,
      ) {
        _handleOpen(
          WorkerNotification.fromPush(
            message.data,
            title: message.notification?.title,
            body: message.notification?.body,
          ),
        );
      });
      _tokenSubscription = FirebaseMessaging.instance.onTokenRefresh.listen((
        token,
      ) {
        if (_active) _registerToken(token, _generation);
      });
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        _handleOpen(
          WorkerNotification.fromPush(
            initial.data,
            title: initial.notification?.title,
            body: initial.notification?.body,
          ),
        );
      }
    } catch (e) {
      debugPrint('FCM listeners could not be started: $e');
    }
  }

  Future<void> activate() async {
    if (_active) return;
    _active = true;
    final generation = ++_generation;
    final notifications = _ref.read(workerNotificationsProvider.notifier);
    await Future.wait([notifications.refresh(), notifications.refreshCount()]);
    if (!_active || generation != _generation) return;
    await _connectWebSocket(generation);
    _registerCurrentDevice(generation);
    _openPending();
  }

  Future<void> _connectWebSocket(int generation) async {
    final accessToken = await _ref
        .read(storageServiceProvider)
        .getAccessToken();
    if (accessToken == null || !_active || generation != _generation) return;
    _stomp?.deactivate();
    _stomp = StompClient(
      config: StompConfig.sockJS(
        url: Env.notificationSocketUrl,
        stompConnectHeaders: {'Authorization': 'Bearer $accessToken'},
        reconnectDelay: const Duration(seconds: 5),
        onConnect: (_) {
          if (!_active || generation != _generation) return;
          _stomp?.subscribe(
            destination: '/user/queue/notifications',
            callback: (frame) {
              if (!_active || generation != _generation || frame.body == null) {
                return;
              }
              try {
                final payload = Map<String, dynamic>.from(
                  jsonDecode(frame.body!),
                );
                if (payload['type'] == 'FORCE_LOGOUT') {
                  _onForceLogout?.call();
                  return;
                }
                final notification = WorkerNotification.fromJson(payload);
                _ref
                    .read(workerNotificationsProvider.notifier)
                    .onRealtime(notification);
                if (notification.stepId != null) {
                  _ref.invalidate(assignedStepsFutureProvider);
                }
              } catch (e) {
                debugPrint('Invalid STOMP notification: $e');
              }
            },
          );
          _ref.read(workerNotificationsProvider.notifier).refresh();
          _ref.read(workerNotificationsProvider.notifier).refreshCount();
        },
        onStompError: (frame) =>
            debugPrint('Notification STOMP error: ${frame.body}'),
        onWebSocketError: (error) =>
            debugPrint('Notification socket error: $error'),
      ),
    )..activate();
  }

  Future<void> _registerCurrentDevice(int generation) async {
    if (Firebase.apps.isEmpty || kIsWeb) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final permission = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (!_active || generation != _generation) return;
      if (permission.authorizationStatus == AuthorizationStatus.denied ||
          permission.authorizationStatus == AuthorizationStatus.notDetermined) {
        return;
      }
      if (Platform.isIOS && await messaging.getAPNSToken() == null) {
        // iOS APNs registration may finish after startup. Retry on resume.
        return;
      }
      final token = await messaging.getToken();
      if (token != null) await _registerToken(token, generation);
    } catch (e) {
      debugPrint('FCM device token registration failed: $e');
    }
  }

  Future<void> _registerToken(String token, int generation) async {
    if (kIsWeb ||
        !_active ||
        generation != _generation ||
        token == _registeredToken) {
      return;
    }
    final previousRegistration = _registrationInFlight;
    if (previousRegistration != null) await previousRegistration;
    if (!_active || generation != _generation) return;
    final task = _performTokenRegistration(token);
    _registrationInFlight = task;
    try {
      await task;
    } finally {
      if (identical(_registrationInFlight, task)) _registrationInFlight = null;
    }
  }

  Future<void> _performTokenRegistration(String token) async {
    try {
      await _api.registerDevice(token, Platform.isIOS ? 'IOS' : 'ANDROID');
      _registeredToken = token;
      await _ref.read(storageServiceProvider).savePushToken(token);
    } catch (e) {
      debugPrint('Backend device registration failed: $e');
    }
  }

  Future<void> _showForegroundNotification(
    WorkerNotification notification,
    Map<String, dynamic> data,
  ) async {
    if (!_localReady || notification.title.isEmpty) return;
    try {
      final channel = notification.isHighPriority
          ? 'workflow_high_importance'
          : 'workflow_default';
      await _local.show(
        id:
            (notification.id ?? DateTime.now().millisecondsSinceEpoch) %
            2147483647,
        title: notification.title,
        body: notification.message,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            notification.isHighPriority
                ? 'Important workflow alerts'
                : 'Workflow updates',
            channelDescription: 'Updates about your assigned workflow',
            importance: notification.isHighPriority
                ? Importance.high
                : Importance.defaultImportance,
            priority: notification.isHighPriority
                ? Priority.high
                : Priority.defaultPriority,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(data),
      );
    } catch (e) {
      debugPrint('Foreground notification display failed: $e');
    }
  }

  void _handleOpen(WorkerNotification notification) {
    if (!_active) {
      if (_canBufferTap?.call() == true) _pendingOpen = notification;
      return;
    }
    final key =
        '${notification.id}:${notification.targetUrl}:${notification.type}';
    if (_lastOpenKey == key &&
        _lastOpenTime != null &&
        DateTime.now().difference(_lastOpenTime!) <
            const Duration(seconds: 3)) {
      return;
    }
    _lastOpenKey = key;
    _lastOpenTime = DateTime.now();
    _onOpen
        ?.call(notification)
        .catchError(
          (Object error) => debugPrint('Could not open notification: $error'),
        );
  }

  void _openPending() {
    final pending = _pendingOpen;
    if (pending == null || !_active) return;
    _pendingOpen = null;
    _handleOpen(pending);
  }

  Future<void> onResume() async {
    if (!_active) return;
    final notifications = _ref.read(workerNotificationsProvider.notifier);
    notifications.refreshCount();
    notifications.refresh();
    await _connectWebSocket(_generation);
    _registerCurrentDevice(_generation);
  }

  Future<void> deactivate({
    bool unregister = false,
    Future<void> Function(String token)? unregisterWith,
  }) async {
    final wasActive = _active;

    _active = false;
    ++_generation;

    _stomp?.deactivate();
    _stomp = null;

    _pendingOpen = null;
    _lastOpenKey = null;
    _lastOpenTime = null;

    _ref.read(workerNotificationsProvider.notifier).clear();

    // Wait for ongoing token registration to finish.
    await _registrationInFlight;

    final storage = _ref.read(storageServiceProvider);

    final oldToken =
        _registeredToken ?? (unregister ? await storage.getPushToken() : null);

    _registeredToken = null;

    // Unregister the outgoing user's FCM token.
    if (unregister && oldToken != null) {
      try {
        if (unregisterWith != null) {
          await unregisterWith(oldToken);
        } else {
          await _api.unregisterDevice(oldToken);
        }

        await storage.deletePushToken();
      } catch (e) {
        debugPrint('Could not unregister FCM token');
      }
    }

    // Remove existing local notifications.
    if (_localReady) {
      try {
        await _local.cancelAll();
      } catch (_) {}
    }

    // Delete Firebase token.
    if (wasActive && Firebase.apps.isNotEmpty && !kIsWeb) {
      try {
        await FirebaseMessaging.instance.deleteToken();
        await storage.deletePushToken();
      } catch (_) {
        debugPrint('Could not delete local FCM token');
      }
    }
  }

  void dispose() {
    _active = false;
    _generation++;
    _stomp?.deactivate();
    _foregroundSubscription?.cancel();
    _openedSubscription?.cancel();
    _tokenSubscription?.cancel();
  }
}
