import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/services/network/dio_provider.dart';
import 'package:mobile_frontend/services/asset/asset_service.dart';
import 'package:mobile_frontend/models/asset/asset_model.dart';

final assetServiceProvider = Provider<AssetService>((ref) {
  final dio = ref.watch(dioProvider);
  return AssetService(dio);
});

// Fetches the list of all assigned assets
final assignedAssetsProvider =
    FutureProvider.family<List<AssetAssignment>, int>((ref, epoch) async {
      requireAccountEpoch(ref, epoch);
      return ref.watch(assetServiceProvider).getAssignedAssets();
    });

// A state notifier to handle the loading state of the location update specifically
class AssetLocationUpdater extends StateNotifier<bool> {
  final Ref ref;
  final SessionGuard guard;
  final SessionSnapshot? snapshot;
  AssetLocationUpdater(this.ref, this.guard, this.snapshot) : super(false); // true when loading

  Future<void> updateLocation(
    int assignmentId,
    Map<String, dynamic> locationPayload,
  ) async {
    if (!mounted || snapshot == null || !guard.matches(snapshot!)) return;
    state = true; // Set loading
    try {
      await ref
          .read(assetServiceProvider)
          .updateAssetAddress(assignmentId, locationPayload);
      // Refresh the main list to show updated address
      if (mounted && guard.matches(snapshot!)) ref.invalidate(assignedAssetsProvider(snapshot!.generation));
    } finally {
      if (mounted && guard.matches(snapshot!)) state = false;
    }
  }
}

final assetLocationUpdaterProvider =
    StateNotifierProvider<AssetLocationUpdater, bool>((ref) {
      ref.watch(accountEpochProvider);
      final guard = ref.read(sessionGuardProvider);
      return AssetLocationUpdater(ref, guard, guard.snapshot);
    });
