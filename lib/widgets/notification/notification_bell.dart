import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';

/// AppBar notification trigger matched to HomeDashboard's monochrome chrome.
class WorkerNotificationBell extends ConsumerWidget {
  const WorkerNotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(
      workerNotificationsProvider.select((state) => state.unreadCount),
    );
    final hasUnread = unread > 0;
    final badgeText = unread > 99 ? '99+' : '$unread';
    final surfaceBg = Theme.of(context).scaffoldBackgroundColor;

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Semantics(
        button: true,
        label: hasUnread ? '$unread unread notifications' : 'Notifications',
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () {
                HapticFeedback.selectionClick();
                context.push('/notifications');
              },
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Icon(
                  hasUnread
                      ? Icons.notifications_rounded
                      : Icons.notifications_none_rounded,
                  key: ValueKey(hasUnread),
                  color: Colors.black,
                  size: 25,
                ),
              ),
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            ),
            Positioned(
              top: 6,
              right: 5,
              child: IgnorePointer(
                child: AnimatedScale(
                  scale: hasUnread ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(
                      minWidth: 19,
                      minHeight: 19,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: Colors.red.shade600,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: surfaceBg, width: 1.8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.shade900.withOpacity(0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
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
