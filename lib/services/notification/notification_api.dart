import 'package:dio/dio.dart';
import '../../models/notification/push_envelope.dart';
import '../../models/auth/auth_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/services/network/dio_provider.dart';

final notificationApiProvider = Provider<NotificationApi>((ref) {
  return NotificationApi(ref.watch(dioProvider));
});

class NotificationApi {
  final Dio _dio;
  NotificationApi(this._dio);

  Future<NotificationPage> fetch({
    int? cursor,
    int size = 20,
    bool unreadOnly = false,
  }) async {
    final result = await _dio.get(
      '/notifications',
      queryParameters: {
        'size': size,
        'unreadOnly': unreadOnly,
        if (cursor != null) 'cursor': cursor,
      },
    );
    return NotificationPage.fromJson(Map<String, dynamic>.from(result.data));
  }

  Future<int> unreadCount() async {
    final result = await _dio.get('/notifications/unread-count');
    final data = Map<String, dynamic>.from(result.data);
    return (data['unreadCount'] as num?)?.toInt() ?? 0;
  }

  Future<void> markRead(int id) async {
    await _dio.patch<void>('/notifications/$id/read');
  }

  Future<void> markAllRead() async {
    await _dio.patch<void>('/notifications/read-all');
  }

  Future<WorkerNotification> fetchById(int id) async {
    if (id <= 0) throw const FormatException('Invalid notification ID');
    final result = await _dio.get('/notifications/$id');
    final notification = WorkerNotification.fromJson(
      Map<String, dynamic>.from(result.data),
    );
    if (notification.id != id)
      throw const FormatException('Invalid notification response');
    return notification;
  }

  Future<WorkerNotification> fetchByReference(String eventRef) async {
    if (!isOpaqueId(eventRef))
      throw const FormatException('Invalid notification reference');
    final result = await _dio.get('/notifications/by-reference/$eventRef');
    final notification = WorkerNotification.fromJson(
      Map<String, dynamic>.from(result.data),
    );
    if (notification.eventRef != eventRef ||
        notification.id == null ||
        notification.id! <= 0) {
      throw const FormatException('Invalid notification response');
    }
    return notification;
  }

  Future<DeviceBinding> registerDevice(
    String token,
    String platform,
    String installationId,
    int sequence,
  ) async {
    final result = await _dio.post(
      '/notifications/device-bindings',
      data: {
        'pushToken': token,
        'platform': platform,
        'installationId': installationId,
        'registrationSequence': sequence,
      },
    );
    return DeviceBinding.fromJson(
      Map<String, dynamic>.from(result.data),
      token,
    );
  }

  Future<void> unregisterDevice(String bindingId) async {
    if (!isOpaqueId(bindingId))
      throw const FormatException('Invalid binding ID');
    await _dio.delete<void>('/notifications/device-bindings/$bindingId');
  }

  Future<List<WorkerNotificationPreference>> preferences() async {
    final result = await _dio.get('/notifications/preferences');
    return (result.data as List)
        .map(
          (item) => WorkerNotificationPreference.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  Future<void> updatePreference({
    required String type,
    bool? pushEnabled,
    bool? inAppEnabled,
  }) async {
    await _dio.put(
      '/notifications/preferences',
      data: {
        'preferences': [
          {
            'notificationType': type,
            'pushEnabled': ?pushEnabled,
            'inAppEnabled': ?inAppEnabled,
          },
        ],
      },
    );
  }
}
