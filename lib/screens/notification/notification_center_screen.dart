import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_frontend/models/job/job_model.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/providers/job/job_provider.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/services/notification/notification_navigation.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

const _ink = NotificationStyle.ink;
const _muted = NotificationStyle.muted;
const _accent = NotificationStyle.accent;

class NotificationCenterScreen extends ConsumerStatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  ConsumerState<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends ConsumerState<NotificationCenterScreen> {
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
    });
  }

  Future<void> _refresh() async {
    final notifier = ref.read(workerNotificationsProvider.notifier);
    await Future.wait([notifier.refresh(), notifier.refreshCount()]);
  }

  void _notify(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? NotificationStyle.danger : _ink,
    ));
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
          if (!notification.isUnassignment) {
            _notify('This notification has no worker-app destination');
          }
          break;
        case NotificationOpenResult.unavailable:
          _notify('This item is no longer assigned or available to you', error: true);
          break;
        case NotificationOpenResult.failed:
          _notify('Could not refresh the latest details. Try again.', error: true);
          break;
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _quickStart(JobData job, WorkerNotification notification) async {
    if (_workingSteps.contains(job.step.id)) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Update step'),
        content: Text('Start or mark "${job.step.name}" ongoing, depending on its current status?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: _ink)),
          ),
          FilledButton(
            style: NotificationStyle.primaryButton,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _workingSteps.add(job.step.id));
    try {
      // A notification may outlive a task assignment. Revalidate before writing.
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
        _notify('Step is already ${latestStatus.label.toLowerCase()}. No change made.');
        return;
      }
      try {
        await ref.read(workerNotificationsProvider.notifier).markRead(notification.id);
      } catch (_) {}
    } catch (_) {
      _notify('Could not update this task. Its status or assignment may have changed.', error: true);
    } finally {
      ref.invalidate(assignedStepsFutureProvider);
      if (mounted) setState(() => _workingSteps.remove(job.step.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifications = ref.watch(workerNotificationsProvider);
    final assigned = ref.watch(assignedStepsFutureProvider).valueOrNull ?? <JobData>[];
    return Scaffold(
      backgroundColor: NotificationStyle.canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('Notifications', style: TextStyle(color: _ink, fontWeight: FontWeight.w800, letterSpacing: -.4)),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: NotificationStyle.border),
        ),
        actions: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: 'Notification preferences',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => context.push('/notification-preferences'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, size) {
          final tablet = size.maxWidth >= 820;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: tablet ? 24 : 16),
                child: tablet
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(
                          width: size.maxWidth >= 1040 ? 310 : 260,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(top: 24, right: 20, bottom: 20),
                            child: _overview(notifications.unreadCount, vertical: true),
                          ),
                        ),
                        Expanded(child: _feed(notifications, assigned, showOverview: false)),
                      ])
                    : _feed(notifications, assigned, showOverview: true),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _overview(int count, {bool vertical = false}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(22),
      ),
      padding: EdgeInsets.all(vertical ? 24 : 20),
      child: vertical
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _overviewIcon(),
              const SizedBox(height: 32),
              const Text('Stay in the\nknow.', style: TextStyle(
                fontSize: 30, height: 1.1, letterSpacing: -.9,
                fontWeight: FontWeight.w800, color: Colors.white,
              )),
              const SizedBox(height: 12),
              const Text('The important moments from your work, together in one place.',
                style: TextStyle(color: Color(0xFFCBD3CD), height: 1.5, fontSize: 13)),
              const SizedBox(height: 28),
              const Divider(color: Color(0xFF414845), height: 1),
              const SizedBox(height: 20),
              Text('$count', style: const TextStyle(color: Colors.white,
                fontSize: 38, fontWeight: FontWeight.w800, height: 1)),
              const SizedBox(height: 5),
              Text(count == 1 ? 'unread notification' : 'unread notifications',
                style: const TextStyle(color: Color(0xFFC8D2CB), fontSize: 13)),
              const SizedBox(height: 26),
              OutlinedButton.icon(
                onPressed: () => context.push('/notification-preferences'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF69706C)),
                  minimumSize: const Size(double.infinity, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('Manage preferences'),
              ),
            ])
          : Row(children: [
              _overviewIcon(),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(count == 0 ? 'All caught up' : 'You have new updates',
                  style: const TextStyle(color: Colors.white,
                    fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text(count == 0 ? 'Nothing needs your attention right now.'
                    : '$count ${count == 1 ? 'notification needs' : 'notifications need'} your attention.',
                  style: const TextStyle(color: Color(0xFFCAD3CC), height: 1.35, fontSize: 12)),
              ])),
              if (count > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(11)),
                  child: Text(count > 99 ? '99+' : '$count',
                    style: const TextStyle(color: _ink, fontWeight: FontWeight.w800)),
                ),
              ],
            ]),
    );
  }

  Widget _overviewIcon() => Container(
    width: 48,
    height: 48,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF323C36),
      borderRadius: BorderRadius.circular(15),
    ),
    child: const Icon(Icons.notifications_active_outlined, color: Colors.white, size: 24),
  );

  Widget _feed(WorkerNotificationsState state, List<JobData> assigned,
      {required bool showOverview}) {
    return RefreshIndicator(
      color: _ink,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (showOverview)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.only(top: 22, bottom: 22),
              child: _overview(state.unreadCount),
            )),
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.only(top: showOverview ? 0 : 26, bottom: 15),
            child: _feedHeading(state),
          )),
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: _filterBar(state),
          )),
          if (state.error != null)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _errorBanner(state.error!),
            )),
          if (state.loading && state.items.isEmpty)
            const SliverToBoxAdapter(child: SizedBox(
              height: 250,
              child: Center(child: CircularProgressIndicator(color: _ink)),
            ))
          else if (state.items.isEmpty)
            SliverToBoxAdapter(child: _emptyState(state.unreadOnly, state.typeFilter))
          else
            SliverList(delegate: SliverChildBuilderDelegate((context, index) {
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
              final showDate = index == 0 ||
                  _dateGroup(state.items[index - 1].createdAt) != _dateGroup(item.createdAt);
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (showDate) _dateDivider(_dateGroup(item.createdAt)),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _NotificationCard(
                    notification: item,
                    job: job,
                    isBusy: _opening || (job != null && _workingSteps.contains(job.step.id)),
                    onOpen: () => _open(item),
                    onMarkRead: item.isRead || item.id == null ? null : () async {
                      try {
                        await ref.read(workerNotificationsProvider.notifier).markRead(item.id);
                      } catch (_) {
                        _notify('Could not mark as read', error: true);
                      }
                    },
                    onQuickStart: job != null &&
                            item.type == 'WORKER_ASSIGNED' &&
                            (job.step.status == StepStatus.NOT_STARTED ||
                             job.step.status == StepStatus.INITIATED)
                        ? () => _quickStart(job!, item)
                        : null,
                  ),
                ),
              ]);
            }, childCount: state.items.length)),
          if (state.hasNext)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 25),
              child: Center(child: OutlinedButton.icon(
                onPressed: state.loadingMore ? null : () =>
                    ref.read(workerNotificationsProvider.notifier).loadMore(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _ink,
                  side: const BorderSide(color: NotificationStyle.border),
                  minimumSize: const Size(170, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: state.loadingMore
                    ? const SizedBox(width: 17, height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2, color: _ink))
                    : const Icon(Icons.expand_more_rounded, size: 20),
                label: Text(state.items.isEmpty ? 'Search older updates' : 'Load more updates'),
              )),
            )),
          const SliverToBoxAdapter(child: SizedBox(height: 25)),
        ],
      ),
    );
  }

  Widget _feedHeading(WorkerNotificationsState state) => Row(children: [
    const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('ACTIVITY', style: TextStyle(color: _accent,
        fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
      SizedBox(height: 5),
      Text('Your updates', style: TextStyle(color: _ink,
        fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -.65)),
    ])),
    Tooltip(
      message: 'Refresh notifications',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: _refresh,
          borderRadius: BorderRadius.circular(13),
          child: const SizedBox(width: 46, height: 46,
            child: Icon(Icons.refresh_rounded, color: _ink)),
        ),
      ),
    ),
  ]);

  Widget _filterBar(WorkerNotificationsState state) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: NotificationStyle.subtle,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _tab('All', !state.unreadOnly, () =>
                ref.read(workerNotificationsProvider.notifier).refresh(unreadOnly: false)),
            _tab('Unread', state.unreadOnly, () =>
                ref.read(workerNotificationsProvider.notifier).refresh(unreadOnly: true)),
          ]),
        ),
        const Spacer(),
        Tooltip(
          message: 'Mark all notifications as read',
          child: TextButton.icon(
            onPressed: state.unreadCount == 0 || _markingAll ? null : _markAllRead,
            style: TextButton.styleFrom(
              foregroundColor: _ink,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              minimumSize: const Size(48, 44),
            ),
            icon: _markingAll
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _ink))
                : const Icon(Icons.done_all_rounded, size: 19),
            label: const Text('Read all', style: TextStyle(fontSize: 12,
              fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        const Icon(Icons.filter_list_rounded, size: 18, color: _muted),
        const SizedBox(width: 8),
        const Text('Show', style: TextStyle(color: _muted,
          fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(width: 11),
        Flexible(child: PopupMenuButton<String>(
          tooltip: 'Filter notification types',
          onSelected: (value) => ref.read(workerNotificationsProvider.notifier)
              .refresh(typeFilter: value, clearTypeFilter: value == 'all'),
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'all', child: Text('All types')),
            ...NotificationTypes.groups.entries.map((entry) =>
                PopupMenuItem(value: entry.key, child: Text(entry.value))),
            const PopupMenuDivider(),
            ...NotificationTypes.values.where((type) => type != 'FORCE_LOGOUT').map(
              (type) => PopupMenuItem(value: type, child: Text(NotificationTypes.label(type))),
            ),
          ],
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(11),
              border: Border.all(color: NotificationStyle.border),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(NotificationTypes.filterLabel(state.typeFilter),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _ink, fontSize: 12,
                  fontWeight: FontWeight.w700))),
              const SizedBox(width: 7),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: _ink),
            ]),
          ),
        )),
      ]),
    ],
  );

  Widget _tab(String label, bool active, VoidCallback onTap) => Material(
    color: active ? Colors.white : Colors.transparent,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: active ? BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [BoxShadow(color: Color(0x10000000), blurRadius: 8,
            offset: Offset(0, 2))],
        ) : null,
        child: Center(child: Text(label, style: TextStyle(
          color: active ? _ink : _muted,
          fontSize: 13,
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
        ))),
      ),
    ),
  );

  Widget _errorBanner(String message) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF1F0),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(children: [
      const Icon(Icons.wifi_off_rounded, color: NotificationStyle.danger, size: 19),
      const SizedBox(width: 9),
      Expanded(child: Text(message, style: const TextStyle(
        color: NotificationStyle.danger, fontSize: 12))),
      TextButton(onPressed: _refresh, style: TextButton.styleFrom(
        foregroundColor: NotificationStyle.danger), child: const Text('Retry')),
    ]),
  );

  String _dateGroup(DateTime time) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(time.year, time.month, time.day);
    if (date == today) return 'Today';
    if (date == today.subtract(const Duration(days: 1))) return 'Yesterday';
    if (date.isAfter(today.subtract(const Duration(days: 7)))) return 'This week';
    return 'Earlier';
  }

  Widget _dateDivider(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 9, 2, 12),
    child: Row(children: [
      Text(label.toUpperCase(), style: const TextStyle(color: _muted,
        fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
      const SizedBox(width: 12),
      const Expanded(child: Divider(height: 1, color: NotificationStyle.border)),
    ]),
  );

  Widget _emptyState(bool unreadOnly, String? typeFilter) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 42),
    decoration: NotificationStyle.card(),
    child: Column(children: [
      Container(
        width: 74, height: 74,
        decoration: BoxDecoration(color: NotificationStyle.accentLight,
          borderRadius: BorderRadius.circular(23)),
        child: const Icon(Icons.mark_email_read_outlined, size: 32, color: _accent),
      ),
      const SizedBox(height: 18),
      Text(typeFilter != null ? 'No matching updates' :
           unreadOnly ? 'You’re all caught up' : 'All quiet for now',
        textAlign: TextAlign.center, style: const TextStyle(
          color: _ink, fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text(typeFilter != null ? 'Try another category or browse older updates.' :
           unreadOnly ? 'You’ve read all your notifications.' :
           'When something changes at work, you’ll see it here.',
        textAlign: TextAlign.center, style: const TextStyle(
          color: _muted, fontSize: 13, height: 1.5)),
    ]),
  );
}

class _NotificationCard extends StatelessWidget {
  final WorkerNotification notification;
  final JobData? job;
  final bool isBusy;
  final VoidCallback onOpen;
  final VoidCallback? onMarkRead;
  final VoidCallback? onQuickStart;

  const _NotificationCard({
    required this.notification,
    required this.job,
    required this.isBusy,
    required this.onOpen,
    required this.onMarkRead,
    required this.onQuickStart,
  });

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;
    final style = _styleFor(notification.type);
    final accent = style.$2;
    return Semantics(
      container: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: NotificationStyle.cardRadius,
        child: Ink(
          decoration: NotificationStyle.card(highlighted: unread),
          child: InkWell(
            onTap: isBusy ? null : onOpen,
            borderRadius: NotificationStyle.cardRadius,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 9),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: accent.withOpacity(.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(style.$1, color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(notification.title,
                      style: TextStyle(color: _ink, fontSize: 15,
                        fontWeight: unread ? FontWeight.w800 : FontWeight.w700,
                        height: 1.25))),
                    if (unread) ...[
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Container(
                          width: 8, height: 8,
                          decoration: const BoxDecoration(color: _accent,
                            shape: BoxShape.circle),
                        ),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 6),
                  Text(notification.message,
                    maxLines: 4, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 13, height: 1.45)),
                ])),
              ]),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _chip(notification.type == 'STEP_STATUS_CHANGED' && notification.newStatus != null
                      ? 'Step: ${notification.newStatus!.toLowerCase().replaceAll('_', ' ')}'
                      : NotificationTypes.label(notification.type),
                    accent.withOpacity(.09), accent),
                  if (notification.isHighPriority)
                    _chip(notification.priority == 'URGENT' ? 'Urgent' : 'High priority',
                      const Color(0xFFFCEBE7), const Color(0xFFB04C37)),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(_timeAgo(notification.createdAt),
                      style: const TextStyle(color: _muted, fontSize: 11,
                        fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              const Divider(height: 1, color: NotificationStyle.border),
              const SizedBox(height: 5),
              Wrap(spacing: 8, runSpacing: 0, crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: isBusy ? null : onOpen,
                    style: TextButton.styleFrom(
                      foregroundColor: _ink,
                      minimumSize: const Size(48, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                    ),
                    icon: isBusy
                        ? const SizedBox(width: 17, height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2, color: _ink))
                        : Icon(notification.isUnassignment
                            ? Icons.check_circle_outline_rounded
                            : Icons.arrow_outward_rounded, size: 17),
                    label: Text(notification.isUnassignment ? 'Acknowledge'
                        : notification.isFormNotification ? 'View form'
                        : notification.isAssetNotification ? 'View assets'
                        : notification.stepId != null ? 'View task' : 'Open',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                  ),
                  if (onQuickStart != null)
                    TextButton.icon(
                      onPressed: isBusy ? null : onQuickStart,
                      style: TextButton.styleFrom(
                        foregroundColor: _accent,
                        minimumSize: const Size(48, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(job?.step.status == StepStatus.INITIATED
                          ? 'Set ongoing' : 'Start',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  if (onMarkRead != null)
                    TextButton.icon(
                      onPressed: isBusy ? null : onMarkRead,
                      style: TextButton.styleFrom(
                        foregroundColor: _muted,
                        minimumSize: const Size(48, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                      ),
                      icon: const Icon(Icons.done_rounded, size: 18),
                      label: const Text('Mark read', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String text, Color background, Color foreground) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
    child: Text(text, style: TextStyle(color: foreground,
      fontSize: 10, fontWeight: FontWeight.w800)),
  );

  (IconData, Color) _styleFor(String type) {
    if (type == 'WORKER_UNASSIGNED' || type == 'FORM_UNASSIGNED') {
      return (Icons.person_remove_outlined, const Color(0xFF936D6E));
    }
    if (type.startsWith('FORM_')) return (Icons.description_outlined, const Color(0xFF526F8A));
    if (type.startsWith('ASSET_') && !type.contains('SLA')) {
      return (Icons.inventory_2_outlined, _accent);
    }
    if (type.contains('SLA')) return (Icons.warning_amber_rounded, const Color(0xFFB87629));
    if (type.contains('COMMENT') || type.contains('MENTION')) {
      return (Icons.chat_bubble_outline_rounded, const Color(0xFF626A91));
    }
    if (type.contains('ATTACHMENT')) return (Icons.attach_file_rounded, const Color(0xFF806D9A));
    if (type.contains('ASSIGNED')) return (Icons.assignment_ind_outlined, _accent);
    if (type.contains('COMPLETED')) return (Icons.task_alt_rounded, _accent);
    if (type.contains('VISIT')) return (Icons.event_note_rounded, const Color(0xFF537D87));
    return (Icons.notifications_none_rounded, _ink);
  }

  String _timeAgo(DateTime time) {
    final elapsed = DateTime.now().difference(time);
    if (elapsed.isNegative || elapsed.inMinutes < 1) return 'Just now';
    if (elapsed.inMinutes < 60) return '${elapsed.inMinutes}m ago';
    if (elapsed.inHours < 24) return '${elapsed.inHours}h ago';
    if (elapsed.inDays < 7) return '${elapsed.inDays}d ago';
    return '${time.day}/${time.month}/${time.year}';
  }
}
