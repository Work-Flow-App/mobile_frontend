import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/services/network/dio_provider.dart';

final notificationApiProvider = Provider<NotificationApi>((ref) {
  return NotificationApi(ref.read(dioProvider));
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

  Future<void> registerDevice(String token, String platform) async {
    await _dio.post<void>('/notifications/device-tokens', data: {
      'pushToken': token,
      'platform': platform,
    });
  }

  Future<void> unregisterDevice(String token) async {
    await _dio.delete<void>('/notifications/device-tokens', data: {
      'pushToken': token,
    });
  }

  Future<List<WorkerNotificationPreference>> preferences() async {
    final result = await _dio.get('/notifications/preferences');
    return (result.data as List)
        .map((item) => WorkerNotificationPreference.fromJson(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList();
  }

  Future<void> updatePreference({
    required String type,
    bool? pushEnabled,
    bool? inAppEnabled,
  }) async {
    await _dio.put('/notifications/preferences', data: {
      'preferences': [
        {
          'notificationType': type,
          if (pushEnabled != null) 'pushEnabled': pushEnabled,
          if (inAppEnabled != null) 'inAppEnabled': inAppEnabled,
        },
      ],
    });
  }
}
