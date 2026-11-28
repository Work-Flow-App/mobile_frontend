import 'package:mobile_frontend/models/notification/notification_types.dart';

/// Backend notification contracts (NotificationResponse and FCM data payload).
class WorkerNotification {
  final int? id;
  final String type;
  final String title;
  final String message;
  final String? targetUrl;
  final String priority;
  final Map<String, dynamic> metadata;
  final bool isRead;
  final DateTime createdAt;

  const WorkerNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.targetUrl,
    required this.priority,
    required this.metadata,
    required this.isRead,
    required this.createdAt,
  });

  factory WorkerNotification.fromJson(Map<String, dynamic> json) {
    final metadata = json['metadata'];
    return WorkerNotification(
      id: _parseInt(json['id']),
      type: (json['type'] ?? '').toString(),
      title: (json['title'] ?? 'Notification').toString(),
      message: (json['message'] ?? '').toString(),
      targetUrl: json['targetUrl']?.toString(),
      priority: (json['priority'] ?? 'MEDIUM').toString(),
      metadata: metadata is Map ? Map<String, dynamic>.from(metadata) : {},
      // Lombok/Jackson commonly serializes `isRead` as `read`.
      isRead: json['read'] == true || json['isRead'] == true,
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString())
              ?.toLocal() ??
          DateTime.now(),
    );
  }

  /// FCM sends ID/type/targetUrl/priority plus flattened metadata.
  /// The visible title/body live in the FCM notification portion.
  factory WorkerNotification.fromPush(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    final metadata = Map<String, dynamic>.from(data);
    for (final key in ['notificationId', 'type', 'targetUrl', 'priority']) {
      metadata.remove(key);
    }
    return WorkerNotification(
      id: _parseInt(data['notificationId']),
      type: data['type']?.toString() ?? '',
      title: title ?? 'New notification',
      message: body ?? '',
      targetUrl: data['targetUrl']?.toString(),
      priority: data['priority']?.toString() ?? 'MEDIUM',
      metadata: metadata,
      isRead: false,
      createdAt: DateTime.now(),
    );
  }

  int? get submissionId {
    final fromMetadata = _parseInt(metadata['submissionId']);
    if (fromMetadata != null) return fromMetadata;
    final match = RegExp(r'^/worker/forms/(\d+)(?:/|\?|$)').firstMatch(targetUrl ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  int? get assetId {
    final fromMetadata = _parseInt(metadata['assetId']);
    if (fromMetadata != null) return fromMetadata;
    final match = RegExp(r'^/worker/assets/(\d+)(?:/|\?|$)').firstMatch(targetUrl ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  int? get assignmentId => _parseInt(metadata['assignmentId']);
  int? get jobWorkflowId => _parseInt(metadata['jobWorkflowId']);
  String? get newStatus => metadata['newStatus']?.toString();

  bool get isUnassignment => NotificationTypes.isUnassignment(type);
  bool get isFormNotification => NotificationTypes.isForm(type);

  int? get stepId {
    final value = _parseInt(metadata['stepId']);
    if (value != null) return value;
    final match = RegExp(r'^/worker/steps/(\d+)(?:/|\?|$)').firstMatch(targetUrl ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  bool get isAssetNotification => NotificationTypes.isAsset(type);

  bool get isHighPriority => priority == 'HIGH' || priority == 'URGENT';

  WorkerNotification copyWith({bool? isRead}) => WorkerNotification(
        id: id,
        type: type,
        title: title,
        message: message,
        targetUrl: targetUrl,
        priority: priority,
        metadata: metadata,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  static int? _parseInt(Object? value) =>
      value is int ? value : int.tryParse(value?.toString() ?? '');
}

class NotificationPage {
  final List<WorkerNotification> items;
  final int? nextCursor;
  final bool hasNext;

  const NotificationPage(this.items, this.nextCursor, this.hasNext);

  factory NotificationPage.fromJson(Map<String, dynamic> json) {
    final raw = json['data'];
    return NotificationPage(
      raw is List
          ? raw
              .whereType<Map>()
              .map((item) => WorkerNotification.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList()
          : [],
      WorkerNotification._parseInt(json['nextCursor']),
      json['hasNext'] == true,
    );
  }
}

class WorkerNotificationPreference {
  final String type;
  final bool pushEnabled;
  final bool inAppEnabled;

  const WorkerNotificationPreference({
    required this.type,
    required this.pushEnabled,
    required this.inAppEnabled,
  });

  factory WorkerNotificationPreference.fromJson(Map<String, dynamic> json) =>
      WorkerNotificationPreference(
        type: (json['notificationType'] ?? '').toString(),
        pushEnabled: json['pushEnabled'] != false,
        inAppEnabled: json['inAppEnabled'] != false,
      );
}
