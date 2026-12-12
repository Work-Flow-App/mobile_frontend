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
  final bool isSelected;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onOpen;
  final VoidCallback? onMarkRead;
  final VoidCallback? onQuickStart;

  const NotificationCard({
    super.key,
    required this.notification,
    required this.job,
    required this.isBusy,
    required this.onTap,
    required this.onOpen,
    required this.onMarkRead,
    required this.onQuickStart,
    this.isSelected = false,
    this.compact = false,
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
      selected: isSelected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        clipBehavior: Clip.antiAlias,
        decoration: NotificationStyle.cardDecoration(
          highlighted: unread,
          selected: isSelected,
          accentColor: visual.color,
        ),
        child: Stack(
          children: [
            if (unread || isSelected)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(
                  width: isSelected ? 5 : 4,
                  color: isSelected ? Colors.black : visual.color,
                ),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: isBusy
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        onTap();
                      },
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    (unread || isSelected) ? 18 : 16,
                    compact ? 14 : 16,
                    16,
                    compact ? 12 : 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Icon + Title + Timestamp
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: compact ? 38 : 42,
                            height: compact ? 38 : 42,
                            decoration: BoxDecoration(
                              color: visual.background,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: visual.color.withOpacity(0.16),
                                width: 1.2,
                              ),
                            ),
                            child: Icon(
                              visual.icon,
                              color: visual.color,
                              size: compact ? 18 : 20,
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
                                        maxLines: compact ? 2 : 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.grey.shade900,
                                          fontSize: compact ? 14.5 : 15,
                                          fontWeight: unread
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          height: 1.25,
                                          letterSpacing: -0.15,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          NotificationStyle.relativeTime(
                                            notification.createdAt,
                                            use24Hour: use24Hour,
                                          ),
                                          style: TextStyle(
                                            color: unread
                                                ? Colors.black87
                                                : Colors.grey.shade500,
                                            fontSize: 11,
                                            fontWeight: unread
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                          ),
                                        ),
                                        if (unread) ...[
                                          const SizedBox(height: 5),
                                          Container(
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
                                  ],
                                ),
                                if (notification.message.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    notification.message,
                                    maxLines: compact ? 2 : 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 13.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 11),

                      // Metadata pills
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _BadgePill(
                            text: typeLabel,
                            background: visual.background,
                            foreground: visual.color,
                            borderColor: visual.color.withOpacity(0.18),
                          ),
                          if (notification.isHighPriority)
                            _BadgePill(
                              text: notification.priority == 'URGENT'
                                  ? 'URGENT'
                                  : 'HIGH PRIORITY',
                              background: Colors.red.shade600,
                              foreground: Colors.white,
                            ),
                          if (job != null)
                            _BadgePill(
                              text: 'JOB #${job!.jobRef}',
                              background: Colors.grey.shade100,
                              foreground: Colors.grey.shade700,
                              borderColor: Colors.grey.shade200,
                            ),
                        ],
                      ),

                      // Full footer actions on Mobile / 2-Pane; compact mode
                      // delegates full actions to the right-hand Inspector Pane.
                      if (!compact) ...[
                        const SizedBox(height: 12),
                        Divider(height: 1, color: Colors.grey.shade200),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton.icon(
                              onPressed: isBusy ? null : onOpen,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.black,
                                minimumSize: const Size(44, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: isBusy
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator.adaptive(
                                        strokeWidth: 2,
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
                                  minimumSize: const Size(44, 38),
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
                      ] else if (isBusy) ...[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(
                          minHeight: 2,
                          color: Colors.black,
                        ),
                      ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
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
