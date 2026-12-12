import 'package:mobile_frontend/services/notification/notification_api.dart';
import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_frontend/models/job/job_model.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/services/notification/notification_navigation.dart';
import 'package:mobile_frontend/widgets/app_branding.dart';
import 'package:mobile_frontend/widgets/notification/notification_card.dart';
import 'package:mobile_frontend/widgets/notification/notification_date_header.dart';
import 'package:mobile_frontend/widgets/notification/notification_detail_pane.dart';
import 'package:mobile_frontend/widgets/notification/notification_filter_controls.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';
import 'package:mobile_frontend/widgets/notification/notification_summary_card.dart';

class NotificationCenterScreen extends ConsumerStatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  ConsumerState<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState
    extends ConsumerState<NotificationCenterScreen> {
  late final SessionGuard _guard = ref.read(sessionGuardProvider);
  late final SessionSnapshot? _session = _guard.snapshot;
  bool get _current => mounted && _session != null && _guard.matches(_session!);

  bool _markingAll = false;
  String? _openingKey;
  final Set<int> _workingSteps = {};
  WorkerNotification? _selectedNotification;

  String _keyOf(WorkerNotification n) =>
      '${n.id ?? 'local'}_${n.type}_${n.createdAt.microsecondsSinceEpoch}';

  @override
  void initState() {
    super.initState();
    _session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_current) return;
      final notifier = ref.read(workerNotificationsProvider.notifier);
      notifier.refresh();
      notifier.refreshCount();
      ref.invalidate(assignedStepsFutureProvider(ref.read(accountEpochProvider)));
    });
  }

  Future<void> _refresh() async {
    if (!_current) return;
    final notifier = ref.read(workerNotificationsProvider.notifier);
    await Future.wait([
      notifier.refresh(),
      notifier.refreshCount(),
      ref
          .refresh(assignedStepsFutureProvider(ref.read(accountEpochProvider)).future)
          .catchError((_) => <JobData>[]),
    ]);
  }

  void _notify(String text, {bool error = false}) {
    if (!_current) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: error ? NotificationStyle.danger : Colors.black,
      ),
    );
  }

  Future<void> _markAllRead() async {
    if (!_current || _markingAll) return;
    setState(() => _markingAll = true);
    try {
      await ref.read(workerNotificationsProvider.notifier).markAllRead();
      if (_current && _selectedNotification != null) {
        setState(() {
          _selectedNotification = _selectedNotification!.copyWith(isRead: true);
        });
      }
      _notify('All notifications marked as read');
    } catch (_) {
      _notify('Could not mark all as read', error: true);
    } finally {
      if (_current) setState(() => _markingAll = false);
    }
  }

  Future<void> _markOneRead(WorkerNotification item) async {
    if (!_current || item.isRead || item.id == null) return;
    try {
      HapticFeedback.lightImpact();
      await ref.read(workerNotificationsProvider.notifier).markRead(item.id);
      if (_current &&
          _selectedNotification != null &&
          _keyOf(_selectedNotification!) == _keyOf(item)) {
        setState(() {
          _selectedNotification = item.copyWith(isRead: true);
        });
      }
    } catch (_) {
      _notify('Could not mark as read', error: true);
    }
  }

  Future<void> _open(WorkerNotification notification) async {
    if (!_current || _openingKey != null) return;
    final key = _keyOf(notification);
    setState(() => _openingKey = key);
    try {
      final result = await WorkerNotificationNavigation.open(
        router: GoRouter.of(context),
        notification: notification,
        ref: ref,
        expectedSession: _session,
      );
      if (!_current) return;
      switch (result) {
        case NotificationOpenResult.opened:
          break;
        case NotificationOpenResult.noDestination:
          if (!notification.isInformational) {
            _notify('This notification has no worker-app destination');
          }
          break;
        case NotificationOpenResult.unavailable:
          _notify(
            'This item is no longer assigned or available to you',
            error: true,
          );
          break;
        case NotificationOpenResult.failed:
          _notify(
            'Could not refresh the latest details. Try again.',
            error: true,
          );
          break;
      }
    } finally {
      if (_current) setState(() => _openingKey = null);
    }
  }

  Future<void> _quickStart(JobData job, WorkerNotification notification) async {
    if (!_current || _workingSteps.contains(job.step.id)) return;
    final isStart = job.step.status == StepStatus.NOT_STARTED;
    final approved = await NotificationStyle.showAdaptiveConfirmDialog(
      context: context,
      title: isStart ? 'Start Step' : 'Mark as Ongoing',
      message: isStart
          ? 'Are you sure you want to start "${job.step.name}"?'
          : 'Are you sure you want to mark "${job.step.name}" as ongoing?',
      confirmLabel: isStart ? 'Start Step' : 'Mark Ongoing',
    );
    if (approved != true || !_current) return;

    setState(() => _workingSteps.add(job.step.id));
    try {
      if (notification.id == null) return;
      final owned = await ref.read(notificationApiProvider).fetchById(notification.id!);
      if (!_current || owned.isInformational || owned.stepId != job.step.id) return;
      final service = ref.read(jobServiceProvider);
      final currentSteps = await service.getAssignedSteps();
      if (!_current) return;
      final matches = currentSteps.where((data) => data.step.id == job.step.id);
      if (matches.isEmpty) {
        _notify('This step is no longer assigned to you.', error: true);
        return;
      }
      final latestStatus = matches.first.step.status;
      if (latestStatus == StepStatus.NOT_STARTED) {
        await service.startStep(job.step.id);
        _notify('Task started');
      } else if (latestStatus == StepStatus.INITIATED) {
        await service.markStepOngoing(job.step.id);
        _notify('Task set to ongoing');
      } else {
        _notify(
          'Step is already ${latestStatus.label.toLowerCase()}. No change made.',
        );
        return;
      }
      if (_current) await _markOneRead(notification);
    } catch (_) {
      _notify(
        'Could not update this task. Its status or assignment may have changed.',
        error: true,
      );
    } finally {
      if (_current) ref.invalidate(assignedStepsFutureProvider(_session!.generation));
      if (_current) setState(() => _workingSteps.remove(job.step.id));
    }
  }

  JobData? _findJob(WorkerNotification item, List<JobData> assigned) {
    if (item.stepId == null) return null;
    for (final current in assigned) {
      if (current.step.id == item.stepId) return current;
    }
    return null;
  }

  Map<String, int> _groupCounts(List<WorkerNotification> items) {
    final counts = <String, int>{};
    for (final item in items) {
      final key = NotificationStyle.dateGroupLabel(item.createdAt);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  /// Resolves the live version of the selected notification if it's still in
  /// `state.items`, falling back to the cached copy so it stays readable.
  WorkerNotification? _resolveSelected(WorkerNotificationsState state) {
    final current = _selectedNotification;
    if (current == null) {
      return state.items.isNotEmpty ? state.items.first : null;
    }
    final key = _keyOf(current);
    for (final item in state.items) {
      if (_keyOf(item) == key) return item;
    }
    return current;
  }

  @override
  Widget build(BuildContext context) {
    if (!_current) return const SizedBox.shrink();
    final state = ref.watch(workerNotificationsProvider);
    final assigned =
        ref.watch(assignedStepsFutureProvider(ref.read(accountEpochProvider))).valueOrNull ?? <JobData>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isTablet = width >= 700;
        final isThreePane = width >= 1080;

        if (!isTablet) {
          return _buildMobileScaffold(context, state, assigned);
        }

        return _buildTabletScaffold(
          context,
          state,
          assigned,
          isThreePane: isThreePane,
          width: width,
        );
      },
    );
  }

  // =========================================================================
  // MOBILE LAYOUT (< 700px)
  // =========================================================================
  Widget _buildMobileScaffold(
    BuildContext context,
    WorkerNotificationsState state,
    List<JobData> assigned,
  ) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            title: const Text(
              'Notifications',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
            floating: true,
            snap: true,
            pinned: false,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            foregroundColor: Colors.black,
            elevation: innerBoxIsScrolled ? 1.5 : 0,
            shadowColor: Colors.black.withOpacity(0.25),
            actions: [
              IconButton(
                tooltip: 'Refresh notifications',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _refresh,
              ),
              IconButton(
                tooltip: 'Notification preferences',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => context.push('/notification-preferences'),
              ),
              const Padding(
                padding: EdgeInsets.only(right: 16, left: 4),
                child: AppBranding(color: Colors.black, size: 22, fontSize: 17),
              ),
            ],
          ),
        ],
        body: _buildFeed(
          state: state,
          assigned: assigned,
          showMobileHero: true,
          showMobileFilters: true,
          compactCards: false,
          enableSwipeToRead: true,
          horizontalPadding: 16,
        ),
      ),
    );
  }

  // =========================================================================
  // TABLET & DESKTOP LAYOUT (>= 700px: 2-Pane | >= 1080px: 3-Pane)
  // =========================================================================
  Widget _buildTabletScaffold(
    BuildContext context,
    WorkerNotificationsState state,
    List<JobData> assigned, {
    required bool isThreePane,
    required double width,
  }) {
    final selected = isThreePane ? _resolveSelected(state) : null;
    final selectedJob = selected == null ? null : _findJob(selected, assigned);
    final selectedKey = selected == null ? null : _keyOf(selected);
    final selectedBusy =
        selected != null &&
        (_openingKey == selectedKey ||
            (selectedJob != null &&
                _workingSteps.contains(selectedJob.step.id)));

    final sidebarWidth = isThreePane ? 268.0 : 284.0;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: Colors.grey.shade200),
        ),
        title: Row(
          children: [
            const Text(
              'Notifications',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            if (state.unreadCount > 0) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${state.unreadCount} unread',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh notifications',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refresh,
          ),
          IconButton(
            tooltip: 'Notification preferences',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => context.push('/notification-preferences'),
          ),
          const Padding(
            padding: EdgeInsets.only(right: 20, left: 6),
            child: AppBranding(color: Colors.black, size: 22, fontSize: 17),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // PANE 1: Left Summary + Vertical Filters Rail
            Container(
              width: sidebarWidth,
              color: Colors.white,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NotificationSummaryCard(
                      unreadCount: state.unreadCount,
                      loadedCount: state.items.length,
                      highPriorityCount: state.highPriorityUnreadCount,
                      vertical: true,
                      markingAll: _markingAll,
                      onMarkAllRead: _markAllRead,
                      onOpenPreferences: () =>
                          context.push('/notification-preferences'),
                    ),
                    const SizedBox(height: 22),
                    NotificationSidebarFilters(
                      unreadOnly: state.unreadOnly,
                      unreadCount: state.unreadCount,
                      selectedType: state.typeFilter,
                      onUnreadOnlyChanged: (onlyUnread) => ref
                          .read(workerNotificationsProvider.notifier)
                          .refresh(unreadOnly: onlyUnread),
                      onTypeSelected: (type) => ref
                          .read(workerNotificationsProvider.notifier)
                          .refresh(
                            typeFilter: type,
                            clearTypeFilter: type == null,
                          ),
                    ),
                  ],
                ),
              ),
            ),
            VerticalDivider(width: 1, color: Colors.grey.shade200),

            // PANE 2: Notification Feed
            Expanded(
              flex: isThreePane ? 5 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTabletFeedHeader(state),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isThreePane ? double.infinity : 760,
                        ),
                        child: _buildFeed(
                          state: state,
                          assigned: assigned,
                          showMobileHero: false,
                          showMobileFilters: false,
                          compactCards: isThreePane,
                          enableSwipeToRead: false,
                          horizontalPadding: isThreePane ? 16 : 24,
                          selectedKey: selectedKey,
                          onSelect: isThreePane
                              ? (item) =>
                                    setState(() => _selectedNotification = item)
                              : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // PANE 3: Detail Inspector (Wide Tablet / Desktop only)
            if (isThreePane) ...[
              VerticalDivider(width: 1, color: Colors.grey.shade200),
              Expanded(
                flex: 4,
                child: NotificationDetailPane(
                  notification: selected,
                  job: selectedJob,
                  isBusy: selectedBusy,
                  unreadCount: state.unreadCount,
                  totalLoaded: state.items.length,
                  onOpen: selected == null ? null : () => _open(selected),
                  onMarkRead:
                      selected == null || selected.isRead || selected.id == null
                      ? null
                      : () => _markOneRead(selected),
                  onQuickStart:
                      selected != null &&
                          selectedJob != null &&
                          !selected.isInformational &&
                          (selectedJob.step.status == StepStatus.NOT_STARTED ||
                              selectedJob.step.status == StepStatus.INITIATED)
                      ? () => _quickStart(selectedJob, selected)
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTabletFeedHeader(WorkerNotificationsState state) {
    final filterTitle = state.typeFilter != null
        ? NotificationTypes.filterLabel(state.typeFilter)
        : (state.unreadOnly ? 'Unread Notifications' : 'All Notifications');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  filterTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey.shade900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${state.items.length} ${state.items.length == 1 ? 'item' : 'items'} shown',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (state.typeFilter != null || state.unreadOnly)
            TextButton.icon(
              onPressed: () => ref
                  .read(workerNotificationsProvider.notifier)
                  .refresh(unreadOnly: false, clearTypeFilter: true),
              style: TextButton.styleFrom(
                foregroundColor: Colors.black87,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.close_rounded, size: 16),
              label: const Text(
                'Clear filters',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  // =========================================================================
  // SHARED FEED STREAM
  // =========================================================================
  Widget _buildFeed({
    required WorkerNotificationsState state,
    required List<JobData> assigned,
    required bool showMobileHero,
    required bool showMobileFilters,
    required bool compactCards,
    required bool enableSwipeToRead,
    required double horizontalPadding,
    String? selectedKey,
    ValueChanged<WorkerNotification>? onSelect,
  }) {
    final counts = _groupCounts(state.items);

    return RefreshIndicator.adaptive(
      color: Colors.black,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (showMobileHero)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  10,
                  horizontalPadding,
                  16,
                ),
                child: NotificationSummaryCard(
                  unreadCount: state.unreadCount,
                  loadedCount: state.items.length,
                  highPriorityCount: state.highPriorityUnreadCount,
                  vertical: false,
                  markingAll: _markingAll,
                  onMarkAllRead: _markAllRead,
                  onOpenPreferences: () =>
                      context.push('/notification-preferences'),
                ),
              ),
            ),
          if (showMobileFilters)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  0,
                  horizontalPadding,
                  12,
                ),
                child: NotificationFilterControls(
                  unreadOnly: state.unreadOnly,
                  unreadCount: state.unreadCount,
                  selectedType: state.typeFilter,
                  markingAll: _markingAll,
                  onUnreadOnlyChanged: (onlyUnread) => ref
                      .read(workerNotificationsProvider.notifier)
                      .refresh(unreadOnly: onlyUnread),
                  onTypeSelected: (type) => ref
                      .read(workerNotificationsProvider.notifier)
                      .refresh(typeFilter: type, clearTypeFilter: type == null),
                  onMarkAllRead: _markAllRead,
                ),
              ),
            ),
          if (state.error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  12,
                  horizontalPadding,
                  8,
                ),
                child: _buildErrorBanner(state.error!),
              ),
            ),
          if (state.loading && state.items.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator.adaptive(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                ),
              ),
            )
          else if (state.items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  12,
                  horizontalPadding,
                  0,
                ),
                child: _buildEmptyState(state.unreadOnly, state.typeFilter),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                showMobileFilters ? 0 : 8,
                horizontalPadding,
                0,
              ),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = state.items[index];
                  final itemKey = _keyOf(item);
                  final job = _findJob(item, assigned);
                  final group = NotificationStyle.dateGroupLabel(
                    item.createdAt,
                  );
                  final showHeader =
                      index == 0 ||
                      NotificationStyle.dateGroupLabel(
                            state.items[index - 1].createdAt,
                          ) !=
                          group;

                  final isBusy =
                      _openingKey == itemKey ||
                      (job != null && _workingSteps.contains(job.step.id));

                  Widget card = NotificationCard(
                    notification: item,
                    job: job,
                    isBusy: isBusy,
                    isSelected: selectedKey == itemKey,
                    compact: compactCards,
                    onTap: () {
                      if (onSelect != null) {
                        onSelect(item);
                      } else {
                        _open(item);
                      }
                    },
                    onOpen: () => _open(item),
                    onMarkRead: item.isRead || item.id == null
                        ? null
                        : () => _markOneRead(item),
                    onQuickStart:
                        job != null &&
                            !item.isInformational &&
                            (job.step.status == StepStatus.NOT_STARTED ||
                                job.step.status == StepStatus.INITIATED)
                        ? () => _quickStart(job, item)
                        : null,
                  );

                  // Swipe right-to-left to mark unread items as read on mobile.
                  if (enableSwipeToRead && !item.isRead && item.id != null) {
                    card = Dismissible(
                      key: ValueKey('swipe_$itemKey'),
                      direction: DismissDirection.endToStart,
                      confirmDismiss: (_) async {
                        await _markOneRead(item);
                        return false;
                      },
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade600,
                          borderRadius: NotificationStyle.cardRadius,
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.done_rounded, color: Colors.white),
                            SizedBox(width: 6),
                            Text(
                              'Mark read',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      child: card,
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showHeader)
                        NotificationDateHeader(
                          label: group,
                          count: counts[group] ?? 1,
                          isFirst: index == 0,
                        ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: card,
                      ),
                    ],
                  );
                }, childCount: state.items.length),
              ),
            ),
          if (state.hasNext)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: Center(
                  child: OutlinedButton.icon(
                    onPressed: state.loadingMore
                        ? null
                        : () => ref
                              .read(workerNotificationsProvider.notifier)
                              .loadMore(),
                    style: NotificationStyle.secondaryOutlinedButton,
                    icon: state.loadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.expand_more_rounded, size: 20),
                    label: Text(
                      state.items.isEmpty
                          ? 'Search older updates'
                          : 'Load more updates',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 36)),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: Colors.red.shade700, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Colors.red.shade800,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: _refresh,
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            child: const Text(
              'Retry',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool unreadOnly, String? typeFilter) {
    final title = typeFilter != null
        ? 'No matching updates'
        : unreadOnly
        ? 'You’re all caught up'
        : 'No notifications yet';
    final subtitle = typeFilter != null
        ? 'Try clearing your filter or checking older updates.'
        : unreadOnly
        ? 'Every notification in your inbox has been read.'
        : 'Task assignments, comments, forms, and asset alerts will appear here.';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      decoration: NotificationStyle.cardDecoration(),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.grey.shade200, width: 1.5),
            ),
            child: Icon(
              typeFilter != null
                  ? Icons.filter_list_off_rounded
                  : Icons.notifications_none_rounded,
              size: 32,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade900,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
          if (typeFilter != null || unreadOnly) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              style: NotificationStyle.secondaryOutlinedButton,
              onPressed: () => ref
                  .read(workerNotificationsProvider.notifier)
                  .refresh(unreadOnly: false, clearTypeFilter: true),
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text(
                'Show all notifications',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
