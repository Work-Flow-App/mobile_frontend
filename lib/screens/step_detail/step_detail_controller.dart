import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/job/job_model.dart';
import 'package:mobile_frontend/models/job/timeline_model.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';

// 1. State class to hold loading status and current step data
class StepDetailState {
  final bool isLoading;
  final JobData jobData; // Updated

  StepDetailState({required this.isLoading, required this.jobData});

  StepDetailState copyWith({bool? isLoading, JobData? jobData}) {
    return StepDetailState(
      isLoading: isLoading ?? this.isLoading,
      jobData: jobData ?? this.jobData,
    );
  }
}

// 2. Controller to handle actions
class StepDetailController extends StateNotifier<StepDetailState> {
  final Ref ref;

  StepDetailController(this.ref, JobData initialData)
    : super(StepDetailState(isLoading: false, jobData: initialData));

  Future<void> refreshTimeline() {
    return ref.refresh(stepTimelineProvider(state.jobData.step.id).future);
  }

  Future<void> refreshWorkLogs() {
    return ref.refresh(stepWorkLogsProvider(state.jobData.step.id).future);
  }

  Future<void> refreshStepData() async {
    state = state.copyWith(isLoading: true);
    try {
      final stepId = state.jobData.step.id;
      // Re-fetch the assigned wrapper instead of keeping a stale JobData.
      // This preserves fresh SLA fields, start times, assets and jobRef.
      final assigned = await ref.refresh(assignedStepsFutureProvider.future);
      final current = assigned.where((job) => job.step.id == stepId);
      if (current.isEmpty) {
        throw StateError('This step is no longer assigned to you.');
      }
      state = state.copyWith(jobData: current.first);
      await Future.wait([refreshTimeline(), refreshWorkLogs()]);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> addWorkLog({
    required String visitDate,
    required String timeIn,
    required String timeOut,
    required String description,
  }) async {
    state = state.copyWith(isLoading: true);
    try {
      await ref
          .read(jobServiceProvider)
          .addWorkLog(
            stepId: state.jobData.step.id,
            visitDate: visitDate,
            timeIn: timeIn,
            timeOut: timeOut,
            description: description,
          );
      await refreshWorkLogs();
    } catch (e) {
      rethrow;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> _applyAndReload(Future<void> Function(int stepId) action) async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true);
    try {
      // After updating, fetch the real server status; never build a partial
      // JobStep that accidentally drops startedAt, SLA or assignment fields.
      await action(state.jobData.step.id);
      final assigned = await ref.refresh(assignedStepsFutureProvider.future);
      final stepId = state.jobData.step.id;
      final fresh = assigned.where((job) => job.step.id == stepId);
      if (fresh.isEmpty) {
        throw StateError('This step is no longer assigned to you.');
      }
      state = state.copyWith(jobData: fresh.first);
      await refreshTimeline();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> startStep() =>
      _applyAndReload(ref.read(jobServiceProvider).startStep);

  Future<void> completeStep() =>
      _applyAndReload(ref.read(jobServiceProvider).completeStep);

  Future<void> markOngoing() =>
      _applyAndReload(ref.read(jobServiceProvider).markStepOngoing);

  Future<void> completeOngoing() =>
      _applyAndReload(ref.read(jobServiceProvider).completeOngoingStep);

  Future<void> addComment(String text, StepDiscussionType type) async {
    if (text.trim().isEmpty) return;
    try {
      await ref
          .read(jobServiceProvider)
          .addComment(state.jobData.step.id, text.trim(), type);
      refreshTimeline();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> uploadFile(
    String path,
    StepDiscussionType type,
    String? description,
  ) async {
    state = state.copyWith(isLoading: true);
    try {
      await ref
          .read(jobServiceProvider)
          .addAttachment(state.jobData.step.id, path, type, description);
      refreshTimeline();
    } catch (e) {
      rethrow;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }
}

// 3. Provider Family to create a unique controller for each Step ID
final stepDetailControllerProvider = StateNotifierProvider.family
    .autoDispose<StepDetailController, StepDetailState, JobData>((
      ref,
      jobData,
    ) {
      return StepDetailController(ref, jobData);
    });
