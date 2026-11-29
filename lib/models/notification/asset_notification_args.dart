import 'package:mobile_frontend/models/asset/asset_model.dart';

/// Identifies the exact current asset assignment referenced by a notification.
class AssetNotificationArgs {
  final int? assignmentId;
  final int? assetId;

  const AssetNotificationArgs({this.assignmentId, this.assetId});

  /// An assignment ID takes precedence over the asset ID: an old assignment
  /// must not open a newer assignment of the same physical asset. If only an
  /// asset ID is available, require an unambiguous match.
  AssetAssignment? resolve(Iterable<AssetAssignment> assets) {
    if (assignmentId == null && assetId == null) return null;
    final matches = assets.where((asset) =>
        asset.returnedAt == null &&
        (assignmentId == null || asset.assignmentId == assignmentId) &&
        (assetId == null || asset.assetId == assetId));
    final iterator = matches.iterator;
    if (!iterator.moveNext()) return null;
    final match = iterator.current;
    return iterator.moveNext() ? null : match;
  }
}
