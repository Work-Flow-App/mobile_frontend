import 'package:mobile_frontend/models/job/job_model.dart';

/// Optional task-panel focus when opening a worker notification.
enum StepNotificationSection { overview, activity, workLogs }

class StepNotificationArgs {
  final JobData job;
  final StepNotificationSection section;
  final int? commentId;
  final int? attachmentId;

  const StepNotificationArgs(
    this.job,
    this.section, {
    this.commentId,
    this.attachmentId,
  });
}
