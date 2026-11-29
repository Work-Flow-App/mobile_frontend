import 'package:flutter/material.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

class NotificationSummaryCard extends StatelessWidget {
  final int unreadCount;
  final int loadedCount;
  final bool vertical;
  final bool markingAll;
  final VoidCallback onMarkAllRead;
  final VoidCallback onOpenPreferences;

  const NotificationSummaryCard({
    super.key,
    required this.unreadCount,
    required this.loadedCount,
    required this.onMarkAllRead,
    required this.onOpenPreferences,
    this.vertical = false,
    this.markingAll = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: NotificationStyle.heroDecoration(),
      padding: EdgeInsets.all(vertical ? 24 : 20),
      child: vertical ? _buildTabletRail() : _buildMobileBanner(),
    );
  }

  Widget _buildMobileBanner() {
    final allCaughtUp = unreadCount == 0;
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Icon(
            allCaughtUp
                ? Icons.mark_email_read_outlined
                : Icons.notifications_active_rounded,
            color: allCaughtUp ? Colors.greenAccent : Colors.white,
            size: 24,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: allCaughtUp
                          ? Colors.greenAccent
                          : Colors.orangeAccent,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    allCaughtUp ? 'ALL CAUGHT UP' : 'UNREAD ACTIVITY',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                allCaughtUp
                    ? 'No unread updates right now'
                    : '$unreadCount ${unreadCount == 1 ? 'update needs' : 'updates need'} your attention',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
        if (!allCaughtUp) ...[
          const SizedBox(width: 10),
          Container(
            constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              unreadCount > 99 ? '99+' : '$unreadCount',
              style: const TextStyle(
                color: Colors.black,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTabletRail() {
    final allCaughtUp = unreadCount == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                allCaughtUp
                    ? Icons.mark_email_read_outlined
                    : Icons.notifications_active_rounded,
                color: allCaughtUp ? Colors.greenAccent : Colors.white,
                size: 24,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: allCaughtUp
                          ? Colors.greenAccent
                          : Colors.orangeAccent,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    allCaughtUp ? 'Clear' : 'Active',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const Text(
          'Inbox Overview',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '$unreadCount',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 40,
                fontWeight: FontWeight.bold,
                height: 1,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              unreadCount == 1 ? 'unread' : 'unread',
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Real-time updates for your tasks, forms, assets, and mentions.',
          style: TextStyle(
            color: Colors.white.withOpacity(0.72),
            fontSize: 13,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        Divider(color: Colors.white.withOpacity(0.16), height: 1),
        const SizedBox(height: 18),
        if (!allCaughtUp) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: markingAll ? null : onMarkAllRead,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                disabledBackgroundColor: Colors.white54,
                elevation: 0,
                minimumSize: const Size(double.infinity, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: markingAll
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.done_all_rounded, size: 18),
              label: const Text(
                'Mark all as read',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onOpenPreferences,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withOpacity(0.28)),
              minimumSize: const Size(double.infinity, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text(
              'Notification settings',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
