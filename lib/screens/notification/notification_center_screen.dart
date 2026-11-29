import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_frontend/models/job/job_model.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/services/notification/notification_navigation.dart';
import 'package:mobile_frontend/widgets/app_branding.dart';
import 'package:mobile_frontend/widgets/notification/notification_card.dart';
import 'package:mobile_frontend/widgets/notification/notification_date_header.dart';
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
  bool _markingAll = false;
  bool _opening = false;
  final Set<int> _workingSteps = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(workerNotificationsProvider.notifier);
      notifier.refresh();
      notifier.refreshCount();
      ref.invalidate(assignedStepsFutureProvider);
    });
  }

  Future<void> _refresh() async {
    final notifier = ref.read(workerNotificationsProvider.notifier);
    await Future.wait([
      notifier.refresh(),
      notifier.refreshCount(),
      ref
          .refresh(assignedStepsFutureProvider.future)
          .catchError((_) => <JobData>[]),
    ]);
  }

  void _notify(String text, {bool error = false}) {
    if (!mounted) return;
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
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await ref.read(workerNotificationsProvider.notifier).markAllRead();
      _notify('All notifications marked as read');
    } catch (_) {
      _notify('Could not mark all as read', error: true);
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _open(WorkerNotification notification) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final result = await WorkerNotificationNavigation.open(
        router: GoRouter.of(context),
        notification: notification,
        ref: ref,
      );
      if (!mounted) return;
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
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _quickStart(JobData job, WorkerNotification notification) async {
    if (_workingSteps.contains(job.step.id)) return;
    final isStart = job.step.status == StepStatus.NOT_STARTED;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          isStart ? 'Start Step' : 'Mark as Ongoing',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          isStart
              ? 'Are you sure you want to start "${job.step.name}"?'
              : 'Are you sure you want to mark "${job.step.name}" as ongoing?',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.black)),
          ),
          ElevatedButton(
            style: NotificationStyle.primaryButton,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(isStart ? 'Start Step' : 'Mark Ongoing'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _workingSteps.add(job.step.id));
    try {
      // A notification may outlive a task assignment or status. Revalidate before writing.
      final service = ref.read(jobServiceProvider);
      final currentSteps = await service.getAssignedSteps();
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
      try {
        await ref
            .read(workerNotificationsProvider.notifier)
            .markRead(notification.id);
      } catch (_) {}
    } catch (_) {
      _notify(
        'Could not update this task. Its status or assignment may have changed.',
        error: true,
      );
    } finally {
      ref.invalidate(assignedStepsFutureProvider);
      if (mounted) setState(() => _workingSteps.remove(job.step.id));
    }
  }

  Map<String, int> _groupCounts(List<WorkerNotification> items) {
    final counts = <String, int>{};
    for (final item in items) {
      final key = NotificationStyle.dateGroupLabel(item.createdAt);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workerNotificationsProvider);
    final assigned =
        ref.watch(assignedStepsFutureProvider).valueOrNull ?? <JobData>[];

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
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
              elevation: innerBoxIsScrolled ? 2 : 0,
              shadowColor: Colors.black.withOpacity(0.3),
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
                  padding: EdgeInsets.only(right: 16.0, left: 4.0),
                  child: AppBranding(
                    color: Colors.black,
                    size: 24,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
          ];
        },
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isTablet = constraints.maxWidth >= 820;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: isTablet
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: constraints.maxWidth >= 1040 ? 320 : 280,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                20,
                                12,
                                24,
                              ),
                              child: NotificationSummaryCard(
                                unreadCount: state.unreadCount,
                                loadedCount: state.items.length,
                                vertical: true,
                                markingAll: _markingAll,
                                onMarkAllRead: _markAllRead,
                                onOpenPreferences: () =>
                                    context.push('/notification-preferences'),
                              ),
                            ),
                          ),
                          Expanded(
                            child: _buildFeed(
                              state,
                              assigned,
                              showMobileHero: false,
                              horizontalPadding: 24,
                            ),
                          ),
                        ],
                      )
                    : _buildFeed(
                        state,
                        assigned,
                        showMobileHero: true,
                        horizontalPadding: 16,
                      ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFeed(
    WorkerNotificationsState state,
    List<JobData> assigned, {
    required bool showMobileHero,
    required double horizontalPadding,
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
                  12,
                  horizontalPadding,
                  18,
                ),
                child: NotificationSummaryCard(
                  unreadCount: state.unreadCount,
                  loadedCount: state.items.length,
                  vertical: false,
                  markingAll: _markingAll,
                  onMarkAllRead: _markAllRead,
                  onOpenPreferences: () =>
                      context.push('/notification-preferences'),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                showMobileHero ? 0 : 20,
                horizontalPadding,
                14,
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
                  0,
                  horizontalPadding,
                  14,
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
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                child: _buildEmptyState(state.unreadOnly, state.typeFilter),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = state.items[index];
                  JobData? job;
                  if (item.stepId != null) {
                    for (final current in assigned) {
                      if (current.step.id == item.stepId) {
                        job = current;
                        break;
                      }
                    }
                  }

                  final group = NotificationStyle.dateGroupLabel(
                    item.createdAt,
                  );
                  final showHeader =
                      index == 0 ||
                      NotificationStyle.dateGroupLabel(
                            state.items[index - 1].createdAt,
                          ) !=
                          group;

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
                        padding: const EdgeInsets.only(bottom: 12),
                        child: NotificationCard(
                          notification: item,
                          job: job,
                          isBusy:
                              _opening ||
                              (job != null &&
                                  _workingSteps.contains(job.step.id)),
                          onOpen: () => _open(item),
                          onMarkRead: item.isRead || item.id == null
                              ? null
                              : () async {
                                  try {
                                    await ref
                                        .read(
                                          workerNotificationsProvider.notifier,
                                        )
                                        .markRead(item.id);
                                  } catch (_) {
                                    _notify(
                                      'Could not mark as read',
                                      error: true,
                                    );
                                  }
                                },
                          onQuickStart:
                              job != null &&
                                  !item.isInformational &&
                                  (job.step.status == StepStatus.NOT_STARTED ||
                                      job.step.status == StepStatus.INITIATED)
                              ? () => _quickStart(job!, item)
                              : null,
                        ),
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
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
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
