import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:mobile_frontend/services/storage/session_files.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/form/form_model.dart';
import 'package:mobile_frontend/services/form/form_service.dart';
import 'package:mobile_frontend/services/network/dio_provider.dart';

final formServiceProvider = Provider((ref) {
  final dio = ref.watch(dioProvider);
  return FormService(dio, ref.read(sessionFilesProvider), ref.read(sessionGuardProvider).snapshot);
});

final assignedFormsProvider =
    FutureProvider.family<List<FormSubmissionResponse>, int>((ref, epoch) async {
      requireAccountEpoch(ref, epoch);
      return ref.watch(formServiceProvider).getMyForms();
    });

// A provider to hold the currently selected form ID for tablet layouts
final selectedFormIdProvider = StateProvider<int?>((ref) { ref.watch(accountEpochProvider); return null; });
