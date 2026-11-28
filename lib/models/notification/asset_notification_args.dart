/// The asset list receives a focus target, not a stale asset snapshot.
/// The page itself fetches the current assignments from the server.
class AssetNotificationArgs {
  final int? assignmentId;
  final int? assetId;

  const AssetNotificationArgs({this.assignmentId, this.assetId});
}
