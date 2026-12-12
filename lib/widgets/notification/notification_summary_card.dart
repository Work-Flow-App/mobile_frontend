import 'package:flutter/material.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

class NotificationSummaryCard extends StatelessWidget {
  final int unreadCount;
  final int loadedCount;
  final int highPriorityCount;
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
    this.highPriorityCount = 0,
    this.vertical = false,
    this.markingAll = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: NotificationStyle.heroDecoration(),
      padding: EdgeInsets.all(vertical ? 20 : 18),
      child: vertical ? _buildTabletRail() : _buildMobileBanner(),
    );
  }

  Widget _buildMobileBanner() {
    final allCaughtUp = unreadCount == 0;
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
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
            size: 22,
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
                          : (highPriorityCount > 0
                                ? Colors.redAccent
                                : Colors.orangeAccent),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    allCaughtUp
                        ? 'ALL CAUGHT UP'
                        : (highPriorityCount > 0
                              ? '$highPriorityCount PRIORITY ALERT${highPriorityCount == 1 ? '' : 'S'}'
                              : 'UNREAD ACTIVITY'),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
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
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                allCaughtUp
                    ? Icons.mark_email_read_outlined
                    : Icons.notifications_active_rounded,
                color: allCaughtUp ? Colors.greenAccent : Colors.white,
                size: 21,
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
                          : (highPriorityCount > 0
                                ? Colors.redAccent
                                : Colors.orangeAccent),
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
        const SizedBox(height: 18),
        const Text(
          'Inbox Overview',
          style: TextStyle(color: Colors.white70, fontSize: 12.5),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '$unreadCount',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.w800,
                height: 1,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              unreadCount == 1 ? 'unread alert' : 'unread alerts',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Compact inline metrics row
        Row(
          children: [
            Expanded(
              child: _MiniMetric(label: 'Loaded', value: '$loadedCount'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MiniMetric(
                label: 'Priority',
                value: '$highPriorityCount',
                highlight: highPriorityCount > 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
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
                minimumSize: const Size(double.infinity, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: markingAll
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.done_all_rounded, size: 17),
              label: const Text(
                'Mark all read',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onOpenPreferences,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withOpacity(0.24)),
              minimumSize: const Size(double.infinity, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: const Text(
              'Preferences',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _MiniMetric({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlight
            ? Colors.redAccent.withOpacity(0.22)
            : Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? Colors.redAccent.withOpacity(0.4)
              : Colors.white.withOpacity(0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: highlight ? Colors.red.shade200 : Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white60, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
