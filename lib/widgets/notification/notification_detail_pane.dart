import 'package:flutter/material.dart';
import 'package:mobile_frontend/models/job/job_model.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';
import 'package:mobile_frontend/widgets/sla_tracker_widget.dart';

class NotificationDetailPane extends StatelessWidget {
  final WorkerNotification? notification;
  final JobData? job;
  final bool isBusy;
  final int unreadCount;
  final int totalLoaded;
  final VoidCallback? onOpen;
  final VoidCallback? onMarkRead;
  final VoidCallback? onQuickStart;

  const NotificationDetailPane({
    super.key,
    required this.notification,
    required this.job,
    required this.isBusy,
    required this.unreadCount,
    required this.totalLoaded,
    this.onOpen,
    this.onMarkRead,
    this.onQuickStart,
  });

  @override
  Widget build(BuildContext context) {
    final item = notification;
    if (item == null) {
      return _buildEmptyInspector();
    }

    final visual = NotificationStyle.visualForType(item.type);
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final unread = !item.isRead;
    final isInitiated = job?.step.status == StepStatus.INITIATED;
    final typeLabel =
        item.type == 'STEP_STATUS_CHANGED' && item.newStatus != null
        ? 'Step: ${item.newStatus!.toLowerCase().replaceAll('_', ' ')}'
        : NotificationTypes.label(item.type);

    return Container(
      color: Colors.white,
      child: Column(
        children: [
          // Top inspector status bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: visual.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: visual.color.withOpacity(0.2)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(visual.icon, size: 14, color: visual.color),
                      const SizedBox(width: 6),
                      Text(
                        typeLabel,
                        style: TextStyle(
                          color: visual.color,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: unread
                        ? Colors.black.withOpacity(0.08)
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: unread ? visual.color : Colors.grey.shade400,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        unread ? 'Unread' : 'Read',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: unread ? Colors.black87 : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Scrollable content body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.isHighPriority) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade600,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.priority_high_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            item.priority == 'URGENT'
                                ? 'URGENT ATTENTION'
                                : 'HIGH PRIORITY',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  Text(
                    item.title,
                    style: TextStyle(
                      color: Colors.grey.shade900,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: Colors.grey.shade500,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          NotificationStyle.fullTimestamp(
                            item.createdAt,
                            use24Hour: use24Hour,
                          ),
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Full message card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: NotificationStyle.surfaceTint,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Text(
                      item.message.isNotEmpty
                          ? item.message
                          : 'No additional details provided for this notification.',
                      style: TextStyle(
                        color: Colors.grey.shade800,
                        fontSize: 14.5,
                        height: 1.6,
                      ),
                    ),
                  ),

                  // Live linked Task Context card (when available)
                  if (job != null) ...[
                    const SizedBox(height: 22),
                    Text(
                      'LINKED TASK',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.grey.shade500,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LinkedTaskPreview(job: job!),
                  ],
                ],
              ),
            ),
          ),

          // Pinned action footer
          Container(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: NotificationStyle.primaryButton,
                      onPressed: isBusy ? null : onOpen,
                      icon: isBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator.adaptive(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : Icon(
                              item.isInformational
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.arrow_outward_rounded,
                              size: 18,
                            ),
                      label: Text(
                        _primaryActionLabel(item),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  if (onQuickStart != null || onMarkRead != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (onQuickStart != null)
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: isBusy ? null : onQuickStart,
                              style: FilledButton.styleFrom(
                                backgroundColor: isInitiated
                                    ? Colors.teal.shade50
                                    : Colors.blue.shade50,
                                foregroundColor: isInitiated
                                    ? Colors.teal.shade700
                                    : Colors.blue.shade700,
                                minimumSize: const Size(0, 44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: Icon(
                                isInitiated
                                    ? Icons.sync_rounded
                                    : Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: Text(
                                isInitiated ? 'Mark Ongoing' : 'Start Step',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        if (onQuickStart != null && onMarkRead != null)
                          const SizedBox(width: 10),
                        if (onMarkRead != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isBusy ? null : onMarkRead,
                              style: NotificationStyle.secondaryOutlinedButton,
                              icon: const Icon(Icons.done_rounded, size: 18),
                              label: const Text(
                                'Mark read',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyInspector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: NotificationStyle.surfaceTint,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.grey.shade200, width: 1.5),
                ),
                child: Icon(
                  Icons.mark_chat_unread_outlined,
                  size: 32,
                  color: Colors.grey.shade500,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Select a notification',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Choose any update from the stream to inspect full details, live task status, and quick actions.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: Colors.grey.shade600,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: NotificationStyle.surfaceTint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Text(
                  '$unreadCount unread • $totalLoaded loaded',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _primaryActionLabel(WorkerNotification n) {
    if (n.isInformational) return 'Acknowledge';
    if (n.isFormNotification) return 'Open Form';
    if (n.isAssetNotification) return 'Open Asset';
    if (n.stepId != null) return 'Open Task Details';
    return 'Open';
  }
}

class _LinkedTaskPreview extends StatelessWidget {
  final JobData job;

  const _LinkedTaskPreview({required this.job});

  @override
  Widget build(BuildContext context) {
    final step = job.step;
    final customer = job.customer;
    final address = job.jobAddress;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'JOB #${job.jobRef} • STEP #${step.orderIndex}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: step.status.backgroundColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  step.status.label.toUpperCase(),
                  style: TextStyle(
                    color: step.status.color,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            step.name,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: Colors.grey.shade900,
            ),
          ),
          const SizedBox(height: 10),
          SlaTrackerWidget(step: step, compact: true),
          if ((customer != null && customer.name.isNotEmpty) ||
              address != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: Colors.grey.shade200),
            const SizedBox(height: 10),
            if (customer != null && customer.name.isNotEmpty)
              Row(
                children: [
                  Icon(
                    Icons.person_outline_rounded,
                    size: 16,
                    color: Colors.blue.shade500,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      customer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            if (address != null) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: Colors.red.shade400,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      address.fullAddress,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.grey.shade600,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
