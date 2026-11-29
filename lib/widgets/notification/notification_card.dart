import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_frontend/models/job/job_model.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

class NotificationCard extends StatelessWidget {
  final WorkerNotification notification;
  final JobData? job;
  final bool isBusy;
  final VoidCallback onOpen;
  final VoidCallback? onMarkRead;
  final VoidCallback? onQuickStart;

  const NotificationCard({
    super.key,
    required this.notification,
    required this.job,
    required this.isBusy,
    required this.onOpen,
    required this.onMarkRead,
    required this.onQuickStart,
  });

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;
    final visual = NotificationStyle.visualForType(notification.type);
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final isInitiated = job?.step.status == StepStatus.INITIATED;
    final typeLabel =
        notification.type == 'STEP_STATUS_CHANGED' &&
            notification.newStatus != null
        ? 'Step: ${notification.newStatus!.toLowerCase().replaceAll('_', ' ')}'
        : NotificationTypes.label(notification.type);

    return Semantics(
      container: true,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: NotificationStyle.cardDecoration(
          highlighted: unread,
          accentColor: visual.color,
        ),
        child: Stack(
          children: [
            // Left-edge accent strip for unread items (matches StepInfoSection)
            if (unread)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 4, color: visual.color),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: isBusy
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        onOpen();
                      },
                child: Padding(
                  padding: EdgeInsets.fromLTRB(unread ? 18 : 16, 16, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header row: circular icon + title + unread indicator
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: visual.background,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: visual.color.withOpacity(0.18),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              visual.icon,
                              color: visual.color,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        notification.title,
                                        style: TextStyle(
                                          color: Colors.grey.shade900,
                                          fontSize: 15,
                                          fontWeight: unread
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          height: 1.25,
                                          letterSpacing: -0.1,
                                        ),
                                      ),
                                    ),
                                    if (unread) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        margin: const EdgeInsets.only(top: 5),
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: visual.color,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (notification.message.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    notification.message,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 13.5,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Metadata pills & timestamp
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _BadgePill(
                            text: typeLabel,
                            background: visual.background,
                            foreground: visual.color,
                            borderColor: visual.color.withOpacity(0.2),
                          ),
                          if (notification.isHighPriority)
                            _BadgePill(
                              text: notification.priority == 'URGENT'
                                  ? 'URGENT'
                                  : 'HIGH PRIORITY',
                              background: Colors.red.shade600,
                              foreground: Colors.white,
                            ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 13,
                                color: Colors.grey.shade500,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                NotificationStyle.relativeTime(
                                  notification.createdAt,
                                  use24Hour: use24Hour,
                                ),
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),
                      Divider(height: 1, color: Colors.grey.shade200),
                      const SizedBox(height: 6),

                      // Footer action strip
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed: isBusy ? null : onOpen,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.black,
                              minimumSize: const Size(44, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: isBusy
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.black,
                                    ),
                                  )
                                : Icon(
                                    notification.isInformational
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.arrow_outward_rounded,
                                    size: 16,
                                  ),
                            label: Text(
                              _primaryActionLabel(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          if (onQuickStart != null)
                            FilledButton.tonalIcon(
                              onPressed: isBusy ? null : onQuickStart,
                              style: FilledButton.styleFrom(
                                backgroundColor: isInitiated
                                    ? Colors.teal.shade50
                                    : Colors.blue.shade50,
                                foregroundColor: isInitiated
                                    ? Colors.teal.shade700
                                    : Colors.blue.shade700,
                                minimumSize: const Size(44, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: Icon(
                                isInitiated
                                    ? Icons.sync_rounded
                                    : Icons.play_arrow_rounded,
                                size: 17,
                              ),
                              label: Text(
                                isInitiated ? 'Mark Ongoing' : 'Start Step',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          if (onMarkRead != null)
                            TextButton.icon(
                              onPressed: isBusy ? null : onMarkRead,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.grey.shade600,
                                minimumSize: const Size(44, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(Icons.done_rounded, size: 17),
                              label: const Text(
                                'Mark read',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _primaryActionLabel() {
    if (notification.isInformational) return 'Acknowledge';
    if (notification.isFormNotification) return 'View form';
    if (notification.isAssetNotification) return 'View asset';
    if (notification.stepId != null) return 'View task';
    return 'Open';
  }
}

class _BadgePill extends StatelessWidget {
  final String text;
  final Color background;
  final Color foreground;
  final Color? borderColor;

  const _BadgePill({
    required this.text,
    required this.background,
    required this.foreground,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
