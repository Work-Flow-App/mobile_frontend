import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_frontend/models/notification/asset_notification_args.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/models/notification/step_notification_args.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/providers/asset/asset_provider.dart';
import 'package:mobile_frontend/providers/form/form_provider.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';

/// There are NO company/admin routes in the worker app. Backend targetUrl
/// strings are web URLs and may even point at /company/... for a mention.
/// Route by notification TYPE + server metadata; never push targetUrl directly.
enum NotificationOpenResult { opened, noDestination, unavailable, failed }

class WorkerNotificationNavigation {
  static StepNotificationSection _sectionFor(WorkerNotification notification) {
    final action = notification.metadata['action']?.toString();
    if (notification.type == 'VISIT_LOG_ADDED' || action == 'OPEN_VISIT_LOGS') {
      return StepNotificationSection.workLogs;
    }
    if (NotificationTypes.isDiscussion(notification.type) ||
        action == 'OPEN_DISCUSSION' || action == 'VIEW_MENTION' ||
        action == 'VIEW_COMMENT') {
      return StepNotificationSection.activity;
    }
    return StepNotificationSection.overview;
  }

  static Future<NotificationOpenResult> open({
    required GoRouter router,
    required WidgetRef ref,
    required WorkerNotification notification,
  }) async {
    // The inbox is history: remove/unassign notifications are informational.
    // The backend may still attach a URL to them, but that URL is not safe.
    try {
      await ref.read(workerNotificationsProvider.notifier).markRead(notification.id);
    } catch (_) {
      // Opening an otherwise accessible page must not depend on mark-read.
    }
    if (notification.isUnassignment) return NotificationOpenResult.noDestination;

    if (notification.isFormNotification) {
      try {
        // The worker endpoint lists only forms the authenticated user can see.
        // Always fetch it before navigation; a form may have been reassigned.
        final forms = await ref.read(formServiceProvider).getMyForms();
        ref.invalidate(assignedFormsProvider);
        final submissionId = notification.submissionId;
        if (submissionId == null) return NotificationOpenResult.noDestination;
        for (final form in forms) {
          if (form.id == submissionId) {
            router.push('/form-detail', extra: form);
            return NotificationOpenResult.opened;
          }
        }
        return NotificationOpenResult.unavailable;
      } catch (_) {
        return NotificationOpenResult.failed;
      }
    }

    if (notification.isAssetNotification) {
      try {
        final assets = await ref.read(assetServiceProvider).getAssignedAssets();
        ref.invalidate(assignedAssetsProvider);
        final assignmentId = notification.assignmentId;
        final assetId = notification.assetId;
        // A returned asset isn't in the worker's active list any more: the
        // refreshed assets overview is still useful. Other asset events
        // require a currently assigned asset to avoid a misleading redirect.
        if (notification.type != 'ASSET_RETURNED' &&
            (assignmentId != null || assetId != null) &&
            !assets.any((asset) => (assignmentId != null &&
                asset.assignmentId == assignmentId) ||
                (assetId != null && asset.assetId == assetId))) {
          return NotificationOpenResult.unavailable;
        }
        router.push(
          '/my-assets',
          extra: AssetNotificationArgs(
            assignmentId: notification.type == 'ASSET_RETURNED' ? null : assignmentId,
            assetId: notification.type == 'ASSET_RETURNED' ? null : assetId,
          ),
        );
        return NotificationOpenResult.opened;
      } catch (_) {
        return NotificationOpenResult.failed;
      }
    }

    final stepId = notification.stepId;
    if (stepId != null) {
      try {
        // A company URL is deliberately ignored, including on USER_MENTIONED.
        // This worker-scoped endpoint both refreshes and authorizes the step.
        final assigned = await ref.read(jobServiceProvider).getAssignedSteps();
        ref.invalidate(assignedStepsFutureProvider);
        for (final job in assigned) {
          if (job.step.id != stepId) continue;
          final section = _sectionFor(notification);
          // Refresh the *actual displayed data* before showing the page/sheet,
          // so newly added comments, attachments or visits are visible.
          if (section == StepNotificationSection.activity) {
            await ref.refresh(stepTimelineProvider(stepId).future);
          } else if (section == StepNotificationSection.workLogs) {
            await ref.refresh(stepWorkLogsProvider(stepId).future);
          }
          router.push('/step-detail', extra: StepNotificationArgs(
            job, section,
            commentId: int.tryParse(notification.metadata['commentId']?.toString() ?? ''),
            attachmentId: int.tryParse(notification.metadata['attachmentId']?.toString() ?? ''),
          ));
          return NotificationOpenResult.opened;
        }
        return NotificationOpenResult.unavailable;
      } catch (_) {
        return NotificationOpenResult.failed;
      }
    }

    // Assignment notifications always contain stepId in the current backend.
    // Do not guess a step from jobWorkflowId or follow unknown admin links.
    return NotificationOpenResult.noDestination;
  }
}
