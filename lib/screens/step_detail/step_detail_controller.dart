import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:mobile_frontend/services/job/job_service.dart';
import 'package:mobile_frontend/models/auth/auth_model.dart';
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

  final SessionGuard _guard;
  final SessionSnapshot? _session;
  final JobService _service;
  bool get _current => mounted && _session != null && _guard.matches(_session!);
  void _require() { if (!_current) throw const InvalidSession(); }
  StepDetailController(this.ref, JobData initialData, this._guard, this._session, this._service)
    : super(StepDetailState(isLoading: false, jobData: initialData));

  Future<void> refreshTimeline() {
    _require();
    return ref.refresh(stepTimelineProvider((_session!.generation, state.jobData.step.id)).future);
  }

  Future<void> refreshWorkLogs() {
    _require();
    return ref.refresh(stepWorkLogsProvider((_session!.generation, state.jobData.step.id)).future);
  }

  Future<void> refreshStepData() async {
    _require();
    state = state.copyWith(isLoading: true);
    try {
      final stepId = state.jobData.step.id;
      // Re-fetch the assigned wrapper instead of keeping a stale JobData.
      // This preserves fresh SLA fields, start times, assets and jobRef.
      _require();
      final assigned = await ref.refresh(assignedStepsFutureProvider(_session!.generation).future);
      _require();
      final current = assigned.where((job) => job.step.id == stepId);
      if (current.isEmpty) {
        throw StateError('This step is no longer assigned to you.');
      }
      state = state.copyWith(jobData: current.first);
      await Future.wait([refreshTimeline(), refreshWorkLogs()]);
    } finally {
      if (_current) state = state.copyWith(isLoading: false);
    }
  }

  Future<void> addWorkLog({
    required String visitDate,
    required String timeIn,
    required String timeOut,
    required String description,
  }) async {
    _require();
    state = state.copyWith(isLoading: true);
    try {
      await _service
          .addWorkLog(
            stepId: state.jobData.step.id,
            visitDate: visitDate,
            timeIn: timeIn,
            timeOut: timeOut,
            description: description,
          );
      _require();
      await refreshWorkLogs();
    } catch (e) {
      rethrow;
    } finally {
      if (_current) state = state.copyWith(isLoading: false);
    }
  }

  Future<void> _applyAndReload(Future<void> Function(int stepId) action) async {
    if (!_current || state.isLoading) return;
    _require();
    state = state.copyWith(isLoading: true);
    try {
      // After updating, fetch the real server status; never build a partial
      // JobStep that accidentally drops startedAt, SLA or assignment fields.
      await action(state.jobData.step.id);
      _require();
      final assigned = await ref.refresh(assignedStepsFutureProvider(_session!.generation).future);
      _require();
      final stepId = state.jobData.step.id;
      final fresh = assigned.where((job) => job.step.id == stepId);
      if (fresh.isEmpty) {
        throw StateError('This step is no longer assigned to you.');
      }
      state = state.copyWith(jobData: fresh.first);
      await refreshTimeline();
    } finally {
      if (_current) state = state.copyWith(isLoading: false);
    }
  }

  Future<void> startStep() =>
      _applyAndReload(_service.startStep);

  Future<void> completeStep() =>
      _applyAndReload(_service.completeStep);

  Future<void> markOngoing() =>
      _applyAndReload(_service.markStepOngoing);

  Future<void> completeOngoing() =>
      _applyAndReload(_service.completeOngoingStep);

  Future<void> addComment(String text, StepDiscussionType type) async {
    _require();
    if (text.trim().isEmpty) return;
    try {
      await _service
          .addComment(state.jobData.step.id, text.trim(), type);
      _require();
      await refreshTimeline();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> uploadFile(
    String path,
    StepDiscussionType type,
    String? description,
  ) async {
    _require();
    state = state.copyWith(isLoading: true);
    try {
      await _service
          .addAttachment(state.jobData.step.id, path, type, description);
      _require();
      await refreshTimeline();
    } catch (e) {
      rethrow;
    } finally {
      if (_current) state = state.copyWith(isLoading: false);
    }
  }
}

// 3. Provider Family to create a unique controller for each Step ID
final stepDetailControllerProvider = StateNotifierProvider.family
    .autoDispose<StepDetailController, StepDetailState, JobData>((
      ref,
      jobData,
    ) {
      final guard = ref.read(sessionGuardProvider);
      return StepDetailController(ref, jobData, guard, guard.snapshot, ref.read(jobServiceProvider));
    });
