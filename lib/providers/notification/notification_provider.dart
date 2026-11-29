import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/services/notification/notification_api.dart';

final workerNotificationsProvider =
    StateNotifierProvider<
      WorkerNotificationsNotifier,
      WorkerNotificationsState
    >((ref) => WorkerNotificationsNotifier(ref.read(notificationApiProvider)));

final notificationPreferencesProvider =
    FutureProvider<List<WorkerNotificationPreference>>((ref) async {
      return ref.read(notificationApiProvider).preferences();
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
  int _revision = 0;

  WorkerNotificationsNotifier(this._api)
    : super(const WorkerNotificationsState());

  /// Reset on account switch/logout; invalidate all in-flight responses.
  void clear() {
    _revision++;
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
      final page = await _api.fetch(cursor: nextCursor, unreadOnly: unreadOnly);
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
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        items: page.items,
        cursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        hasNext: page.hasNext,
        loading: false,
      );
    } catch (_) {
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        loading: false,
        error: 'Could not load notifications. Pull down to retry.',
      );
    }
  }

  Future<void> loadMore() async {
    if (state.loading ||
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
      if (!mounted || revision != _revision) return;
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
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        loadingMore: false,
        error: 'Could not load more notifications.',
      );
    }
  }

  Future<void> refreshCount() async {
    final revision = _revision;
    try {
      final count = await _api.unreadCount();
      if (mounted && revision == _revision) {
        state = state.copyWith(unreadCount: count);
      }
    } catch (_) {}
  }

  Future<void> markRead(int? id) async {
    if (id == null) return;
    final revision = _revision;
    await _api.markRead(id);
    if (!mounted || revision != _revision) return;
    final wasUnread = state.items.any((item) => item.id == id && !item.isRead);
    state = state.copyWith(
      items: state.unreadOnly
          ? state.items.where((item) => item.id != id).toList()
          : state.items
                .map(
                  (item) => item.id == id ? item.copyWith(isRead: true) : item,
                )
                .toList(),
      unreadCount: wasUnread
          ? ((state.unreadCount - 1).clamp(0, 999999) as int)
          : state.unreadCount,
    );
    await refreshCount();
  }

  Future<void> markAllRead() async {
    final revision = _revision;
    await _api.markAllRead();
    if (!mounted || revision != _revision) return;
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
    if (!mounted) return;
    final isKnown = item.id != null && state.items.any((n) => n.id == item.id);
    if (!isKnown &&
        NotificationTypes.matches(item.type, state.typeFilter) &&
        (!state.unreadOnly || !item.isRead)) {
      state = state.copyWith(
        items: [item, ...state.items],
        unreadCount: state.unreadCount + (item.isRead ? 0 : 1),
      );
    }
    refreshCount();
  }
}
