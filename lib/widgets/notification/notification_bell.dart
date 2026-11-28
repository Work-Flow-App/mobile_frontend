import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

/// Brand-consistent toolbar action for both Android and iOS app bars.
class WorkerNotificationBell extends ConsumerWidget {
  const WorkerNotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(
      workerNotificationsProvider.select((state) => state.unreadCount),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        button: true,
        label: unread == 0 ? 'Notifications' : '$unread unread notifications',
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => context.push('/notifications'),
              icon: Icon(
                unread == 0
                    ? Icons.notifications_none_rounded
                    : Icons.notifications_rounded,
                color: NotificationStyle.ink,
                size: 25,
              ),
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            ),
            if (unread > 0)
              Positioned(
                top: 1,
                right: -1,
                child: IgnorePointer(
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: NotificationStyle.accent,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Text(
                      unread > 99 ? '99+' : '$unread',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
