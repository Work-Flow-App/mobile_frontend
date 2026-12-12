import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/notification/asset_notification_args.dart';
import '../../models/notification/notification_types.dart';
import '../../models/notification/step_notification_args.dart';
import '../../models/notification/worker_notification.dart';
import '../../providers/asset/asset_provider.dart';
import '../../providers/form/form_provider.dart';
import '../../providers/job/job_provider.dart';
import '../../providers/notification/notification_provider.dart';
import '../auth/session_guard.dart';
import 'notification_api.dart';

enum NotificationOpenResult { opened, noDestination, unavailable, failed }

class WorkerNotificationNavigation {
  static StepNotificationSection _sectionFor(WorkerNotification n) {
    if (n.type == 'STEP_SLA_BREACHED') return StepNotificationSection.overview;
    final action = n.metadata['action']?.toString();
    if (n.type == 'VISIT_LOG_ADDED' || action == 'OPEN_VISIT_LOGS')
      return StepNotificationSection.workLogs;
    if (NotificationTypes.isDiscussion(n.type) ||
        ['OPEN_DISCUSSION', 'VIEW_MENTION', 'VIEW_COMMENT'].contains(action))
      return StepNotificationSection.activity;
    return StepNotificationSection.overview;
  }

  static Future<NotificationOpenResult> open({
    required GoRouter router,
    required WidgetRef ref,
    required WorkerNotification notification,
    SessionSnapshot? expectedSession,
    bool Function()? stillValid,
  }) async {
    if (!ref.context.mounted) return NotificationOpenResult.failed;
    final guard = ref.read(sessionGuardProvider);
    final snapshot = expectedSession ?? guard.snapshot;
    bool current() =>
        snapshot != null &&
        guard.matches(snapshot) &&
        ref.context.mounted &&
        (stillValid?.call() ?? true);
    if (!current() || notification.id == null)
      return NotificationOpenResult.unavailable;
    final epoch = snapshot!.generation;
    try {
      final canonical = await ref
          .read(notificationApiProvider)
          .fetchById(notification.id!);
      if (!current()) return NotificationOpenResult.unavailable;
      try {
        await ref
            .read(workerNotificationsProvider.notifier)
            .markRead(canonical.id, stillValid: current);
      } catch (_) {}
      if (!current()) return NotificationOpenResult.unavailable;
      if (canonical.isInformational)
        return NotificationOpenResult.noDestination;
      if (canonical.isFormNotification) {
        final forms = await ref.read(formServiceProvider).getMyForms();
        if (!current()) return NotificationOpenResult.unavailable;
        ref.invalidate(assignedFormsProvider(epoch));
        final id = canonical.submissionId;
        if (id == null) return NotificationOpenResult.noDestination;
        for (final form in forms) {
          if (form.id == id && current()) {
            router.push('/form-detail', extra: form);
            return NotificationOpenResult.opened;
          }
        }
        return NotificationOpenResult.unavailable;
      }
      if (canonical.isAssetNotification) {
        final target = AssetNotificationArgs(
          assignmentId: canonical.assignmentId,
          assetId: canonical.assetId,
        );
        if (target.assignmentId == null && target.assetId == null)
          return NotificationOpenResult.noDestination;
        final assets = await ref.read(assetServiceProvider).getAssignedAssets();
        if (!current()) return NotificationOpenResult.unavailable;
        ref.invalidate(assignedAssetsProvider(epoch));
        final asset = target.resolve(assets);
        if (asset == null || !current())
          return NotificationOpenResult.unavailable;
        router.push(
          '/my-assets',
          extra: AssetNotificationArgs(
            assignmentId: asset.assignmentId,
            assetId: asset.assetId,
          ),
        );
        return NotificationOpenResult.opened;
      }
      final stepId = canonical.stepId;
      if (stepId == null) return NotificationOpenResult.noDestination;
      final assigned = await ref.read(jobServiceProvider).getAssignedSteps();
      if (!current()) return NotificationOpenResult.unavailable;
      ref.invalidate(assignedStepsFutureProvider(epoch));
      for (final job in assigned) {
        if (job.step.id != stepId) continue;
        final section = _sectionFor(canonical);
        if (section == StepNotificationSection.activity) {
          await ref.refresh(stepTimelineProvider((epoch, stepId)).future);
        } else if (section == StepNotificationSection.workLogs) {
          await ref.refresh(stepWorkLogsProvider((epoch, stepId)).future);
        }
        if (!current()) return NotificationOpenResult.unavailable;
        router.push(
          '/step-detail',
          extra: StepNotificationArgs(
            job,
            section,
            commentId: int.tryParse(
              canonical.metadata['commentId']?.toString() ?? '',
            ),
            attachmentId: int.tryParse(
              canonical.metadata['attachmentId']?.toString() ?? '',
            ),
          ),
        );
        return NotificationOpenResult.opened;
      }
      return NotificationOpenResult.unavailable;
    } on DioException catch (e) {
      return !current() || [401, 403, 404].contains(e.response?.statusCode)
          ? NotificationOpenResult.unavailable
          : NotificationOpenResult.failed;
    } catch (_) {
      return NotificationOpenResult.failed;
    }
  }
}
