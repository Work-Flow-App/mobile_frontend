import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/services/notification/notification_api.dart';

final workerNotificationsProvider =
    StateNotifierProvider<
      WorkerNotificationsNotifier,
      WorkerNotificationsState
    >((ref) {
      ref.watch(accountEpochProvider);
      final guard = ref.read(sessionGuardProvider);
      return WorkerNotificationsNotifier(ref.watch(notificationApiProvider), guard, guard.snapshot);
    });

final notificationPreferencesProvider =
    FutureProvider.family<List<WorkerNotificationPreference>, int>((ref, epoch) async {
      requireAccountEpoch(ref, epoch);
      return ref.watch(notificationApiProvider).preferences();
    });

class WorkerNotificationsState {
  final List<WorkerNotification> items;
  final int unreadCount;
  final bool loading;
  final bool loadingMore;
  final bool unreadOnly;
  final String? typeFilter;
  final bool hasNext;
  final int? cursor;
  final String? error;

  const WorkerNotificationsState({
    this.items = const [],
    this.unreadCount = 0,
    this.loading = false,
    this.loadingMore = false,
    this.unreadOnly = false,
    this.typeFilter,
    this.hasNext = false,
    this.cursor,
    this.error,
  });

  int get highPriorityUnreadCount =>
      items.where((n) => !n.isRead && n.isHighPriority).length;

  WorkerNotificationsState copyWith({
    List<WorkerNotification>? items,
    int? unreadCount,
    bool? loading,
    bool? loadingMore,
    bool? unreadOnly,
    String? typeFilter,
    bool clearTypeFilter = false,
    bool? hasNext,
    int? cursor,
    bool clearCursor = false,
    String? error,
    bool clearError = false,
  }) => WorkerNotificationsState(
    items: items ?? this.items,
    unreadCount: unreadCount ?? this.unreadCount,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    unreadOnly: unreadOnly ?? this.unreadOnly,
    typeFilter: clearTypeFilter ? null : (typeFilter ?? this.typeFilter),
    hasNext: hasNext ?? this.hasNext,
    cursor: clearCursor ? null : (cursor ?? this.cursor),
    error: clearError ? null : (error ?? this.error),
  );
}

class WorkerNotificationsNotifier
    extends StateNotifier<WorkerNotificationsState> {
  final NotificationApi _api;
  final SessionGuard _guard;
  final SessionSnapshot? _session;
  bool get _current => mounted && _session != null && _guard.matches(_session!);
  int _revision = 0;
  int _countRevision = 0;

  WorkerNotificationsNotifier(this._api, this._guard, this._session)
    : super(const WorkerNotificationsState());

  /// Reset on account switch/logout; invalidate all in-flight responses.
  void clear() {
    if (!mounted) return;
    _revision++;
    _countRevision++;
    state = const WorkerNotificationsState();
  }

  Future<NotificationPage> _fetchMatching({
    required bool unreadOnly,
    required String? typeFilter,
    int? cursor,
  }) async {
    final matches = <WorkerNotification>[];
    var nextCursor = cursor;
    var hasNext = true;
    var pages = 0;
    do {
      if (!_current) throw StateError('Inactive session');
      final page = await _api.fetch(cursor: nextCursor, unreadOnly: unreadOnly);
      if (!_current) throw StateError('Inactive session');
      matches.addAll(
        page.items.where(
          (item) => NotificationTypes.matches(item.type, typeFilter),
        ),
      );
      nextCursor = page.nextCursor;
      hasNext = page.hasNext && nextCursor != null;
      pages++;
    } while (typeFilter != null && matches.length < 20 && hasNext && pages < 8);
    return NotificationPage(matches, nextCursor, hasNext);
  }

  Future<void> refresh({
    bool? unreadOnly,
    String? typeFilter,
    bool clearTypeFilter = false,
  }) async {
    if (!_current) return;
    final revision = ++_revision;
    final onlyUnread = unreadOnly ?? state.unreadOnly;
    final selectedType = clearTypeFilter
        ? null
        : (typeFilter ?? state.typeFilter);
    final filterChanged =
        onlyUnread != state.unreadOnly || selectedType != state.typeFilter;

    // Keep existing items visible during pull-to-refresh to avoid UI flicker.
    state = state.copyWith(
      items: filterChanged ? const [] : state.items,
      loading: filterChanged || state.items.isEmpty,
      loadingMore: false,
      unreadOnly: onlyUnread,
      typeFilter: selectedType,
      clearTypeFilter: selectedType == null,
      hasNext: filterChanged ? false : state.hasNext,
      clearError: true,
      clearCursor: true,
    );

    try {
      final page = await _fetchMatching(
        unreadOnly: onlyUnread,
        typeFilter: selectedType,
      );
      if (!_current || revision != _revision) return;
      state = state.copyWith(
        items: page.items,
        cursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        hasNext: page.hasNext,
        loading: false,
      );
    } catch (_) {
      if (!_current || revision != _revision) return;
      state = state.copyWith(
        loading: false,
        error: 'Could not load notifications. Pull down to retry.',
      );
    }
  }

  Future<void> loadMore() async {
    if (!_current || state.loading ||
        state.loadingMore ||
        !state.hasNext ||
        state.cursor == null) {
      return;
    }
    final revision = _revision;
    final cursor = state.cursor;
    final onlyUnread = state.unreadOnly;
    final selectedType = state.typeFilter;
    state = state.copyWith(loadingMore: true, clearError: true);
    try {
      final page = await _fetchMatching(
        cursor: cursor,
        unreadOnly: onlyUnread,
        typeFilter: selectedType,
      );
      if (!_current || revision != _revision) return;
      final knownIds = state.items.map((item) => item.id).toSet();
      final newItems = page.items.where((item) => !knownIds.contains(item.id));
      state = state.copyWith(
        items: [...state.items, ...newItems],
        cursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        hasNext: page.hasNext,
        loadingMore: false,
      );
    } catch (_) {
      if (!_current || revision != _revision) return;
      state = state.copyWith(
        loadingMore: false,
        error: 'Could not load more notifications.',
      );
    }
  }

  Future<void> refreshCount() async {
    if (!_current) return;
    final countRevision = ++_countRevision;
    try {
      final count = await _api.unreadCount();
      if (_current && countRevision == _countRevision) {
        state = state.copyWith(unreadCount: count);
      }
    } catch (_) {}
  }

  Future<void> markRead(int? id, {bool Function()? stillValid}) async {
    if (!_current || id == null || !(stillValid?.call() ?? true)) return;
    final revision = _revision;
    await _api.fetchById(id);
    if (!_current || !(stillValid?.call() ?? true)) return;
    await _api.markRead(id);
    _countRevision++;
    if (!_current) return;
    if (revision != _revision) { await refreshCount(); return; }
    state = state.copyWith(
      items: state.unreadOnly
          ? state.items.where((item) => item.id != id).toList()
          : state.items
                .map(
                  (item) => item.id == id ? item.copyWith(isRead: true) : item,
                )
                .toList(),
    );
    await refreshCount();
  }

  Future<void> markAllRead() async {
    if (!_current) return;
    final revision = _revision;
    await _api.markAllRead();
    _countRevision++;
    if (!_current) return;
    if (revision != _revision) { await refreshCount(); return; }
    state = state.copyWith(
      unreadCount: 0,
      items: state.unreadOnly
          ? []
          : state.items.map((item) => item.copyWith(isRead: true)).toList(),
      hasNext: !state.unreadOnly && state.hasNext,
    );
    await refreshCount();
  }

  void onRealtime(WorkerNotification item) {
    if (!_current) return;
    refresh();
    refreshCount();
  }
}
