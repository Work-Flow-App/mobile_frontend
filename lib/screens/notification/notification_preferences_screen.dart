import 'package:mobile_frontend/services/auth/session_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/services/notification/notification_api.dart';
import 'package:mobile_frontend/widgets/app_branding.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

class NotificationPreferencesScreen extends ConsumerStatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  ConsumerState<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends ConsumerState<NotificationPreferencesScreen> {
  late final SessionGuard _guard = ref.read(sessionGuardProvider);
  late final SessionSnapshot? _session = _guard.snapshot;
  bool get _current => mounted && _session != null && _guard.matches(_session!);
  @override
  void initState() { super.initState(); _session; }

  final Set<String> _saving = {};
  final Map<String, ({bool push, bool inApp})> _optimistic = {};
  String? _selectedSectionTitle;

  bool _effectivePush(WorkerNotificationPreference p) =>
      _optimistic[p.type]?.push ?? p.pushEnabled;

  bool _effectiveInApp(WorkerNotificationPreference p) =>
      _optimistic[p.type]?.inApp ?? p.inAppEnabled;

  Future<void> _save(
    WorkerNotificationPreference preference, {
    bool? pushEnabled,
    bool? inAppEnabled,
  }) async {
    if (!_current || _saving.contains(preference.type)) return;
    HapticFeedback.selectionClick();

    final prevPush = _effectivePush(preference);
    final prevInApp = _effectiveInApp(preference);
    final nextPush = pushEnabled ?? prevPush;
    final nextInApp = inAppEnabled ?? prevInApp;

    setState(() {
      _saving.add(preference.type);
      _optimistic[preference.type] = (push: nextPush, inApp: nextInApp);
    });

    try {
      await ref
          .read(notificationApiProvider)
          .updatePreference(
            type: preference.type,
            pushEnabled: pushEnabled,
            inAppEnabled: inAppEnabled,
          );
      if (!_current) return;
      await ref.refresh(notificationPreferencesProvider(_session!.generation).future);
      if (_current) {
        setState(() => _optimistic.remove(preference.type));
      }
    } catch (_) {
      if (_current) {
        setState(() {
          _optimistic[preference.type] = (push: prevPush, inApp: prevInApp);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Could not save this preference. Please retry.',
            ),
            backgroundColor: NotificationStyle.danger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } finally {
      if (_current) setState(() => _saving.remove(preference.type));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_current) return const SizedBox.shrink();
    final settingsAsync = ref.watch(notificationPreferencesProvider(ref.read(accountEpochProvider)));

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isTablet = width >= 820;
        final twoColumnCards = width >= 1120 || (!isTablet && width >= 660);

        final visible =
            settingsAsync.valueOrNull
                ?.where((item) => item.type != 'FORCE_LOGOUT')
                .toList() ??
            const <WorkerNotificationPreference>[];

        if (!isTablet) {
          return Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            body: NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                SliverAppBar(
                  title: const Text(
                    'Notification Settings',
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
                  actions: const [
                    Padding(
                      padding: EdgeInsets.only(right: 16),
                      child: AppBranding(
                        color: Colors.black,
                        size: 22,
                        fontSize: 17,
                      ),
                    ),
                  ],
                ),
              ],
              body: RefreshIndicator.adaptive(
                color: Colors.black,
                onRefresh: () async =>
                    ref.refresh(notificationPreferencesProvider(ref.read(accountEpochProvider)).future),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  children: [
                    _buildHeroBanner(visible, wide: false),
                    const SizedBox(height: 12),
                    ..._buildBodyWidgets(
                      settingsAsync,
                      twoColumns: twoColumnCards,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // Tablet / Large Screen 2-Pane Settings Layout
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
            title: const Text(
              'Notification Settings',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w800,
              ),
            ),
            actions: const [
              Padding(
                padding: EdgeInsets.only(right: 20),
                child: AppBranding(color: Colors.black, size: 22, fontSize: 17),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 300,
                  color: Colors.white,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeroBanner(visible, wide: true),
                        const SizedBox(height: 22),
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'SECTIONS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.grey.shade500,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        _buildSectionNavTile(
                          title: 'All categories',
                          icon: Icons.tune_rounded,
                          accent: Colors.black,
                          selected: _selectedSectionTitle == null,
                          onTap: () =>
                              setState(() => _selectedSectionTitle = null),
                        ),
                        ..._sections.map(
                          (s) => _buildSectionNavTile(
                            title: s.title,
                            icon: s.icon,
                            accent: s.accentColor,
                            selected: _selectedSectionTitle == s.title,
                            onTap: () => setState(
                              () => _selectedSectionTitle =
                                  _selectedSectionTitle == s.title
                                  ? null
                                  : s.title,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        _buildInfoNote(),
                      ],
                    ),
                  ),
                ),
                VerticalDivider(width: 1, color: Colors.grey.shade200),
                Expanded(
                  child: RefreshIndicator.adaptive(
                    color: Colors.black,
                    onRefresh: () async =>
                        ref.refresh(notificationPreferencesProvider(ref.read(accountEpochProvider)).future),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(28, 12, 28, 44),
                          children: _buildBodyWidgets(
                            settingsAsync,
                            twoColumns: twoColumnCards,
                            includeFooterNote: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSectionNavTile({
    required String title,
    required IconData icon,
    required Color accent,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? Colors.black : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: selected ? Colors.white : accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? Colors.white : Colors.grey.shade800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildBodyWidgets(
    AsyncValue<List<WorkerNotificationPreference>> settingsAsync, {
    required bool twoColumns,
    bool includeFooterNote = true,
  }) {
    return settingsAsync.when(
      skipLoadingOnRefresh: true,
      loading: () => const <Widget>[
        SizedBox(
          height: 220,
          child: Center(
            child: CircularProgressIndicator.adaptive(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
            ),
          ),
        ),
      ],
      error: (_, __) => <Widget>[_buildErrorCard()],
      data: (settings) => _buildSections(
        settings,
        twoColumns,
        includeFooterNote: includeFooterNote,
      ),
    );
  }

  Widget _buildHeroBanner(
    List<WorkerNotificationPreference> visible, {
    required bool wide,
  }) {
    final pushCount = visible.where(_effectivePush).length;
    final inAppCount = visible.where(_effectiveInApp).length;
    final total = visible.length;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(wide ? 20 : 18),
      decoration: NotificationStyle.heroDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Delivery Preferences',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Control push alerts and in-app updates.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _HeroStatChip(
                  icon: Icons.phone_iphone_rounded,
                  label: 'Push: $pushCount / $total',
                ),
                _HeroStatChip(
                  icon: Icons.notifications_active_outlined,
                  label: 'In-app: $inAppCount / $total',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoNote() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: NotificationStyle.surfaceTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: Colors.grey.shade600,
            size: 17,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Device Push sends alerts even when closed (requires OS permission). '
              'In-App Updates keep your inbox updated while signed in.',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(28),
      decoration: NotificationStyle.cardDecoration(),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_off_outlined,
              size: 28,
              color: Colors.red.shade600,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Could not load preferences',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Check your connection and try again.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            style: NotificationStyle.primaryButton,
            onPressed: () => ref.invalidate(notificationPreferencesProvider(ref.read(accountEpochProvider))),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text(
              'Try again',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSections(
    List<WorkerNotificationPreference> settings,
    bool twoColumns, {
    required bool includeFooterNote,
  }) {
    final visible = settings
        .where((item) => item.type != 'FORCE_LOGOUT')
        .toList();
    final used = <String>{};
    final content = <Widget>[];

    for (final section in _sections) {
      final items = visible
          .where((item) => section.types.contains(item.type))
          .toList();
      used.addAll(items.map((item) => item.type));
      if (items.isEmpty) continue;
      if (_selectedSectionTitle != null &&
          _selectedSectionTitle != section.title) {
        continue;
      }
      content.add(_buildSectionHeader(section));
      content.addAll(_buildCardGrid(items, section.accentColor, twoColumns));
    }

    final others = visible.where((item) => !used.contains(item.type)).toList();
    if (others.isNotEmpty && _selectedSectionTitle == null) {
      final otherSection = _PreferenceSection(
        'Other updates',
        'Additional activity from your workspace.',
        Icons.more_horiz_rounded,
        Colors.blueGrey.shade600,
        Colors.blueGrey.shade50,
        const {},
      );
      content.add(_buildSectionHeader(otherSection));
      content.addAll(
        _buildCardGrid(others, otherSection.accentColor, twoColumns),
      );
    }

    if (visible.isEmpty) {
      content.add(
        Container(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(28),
          decoration: NotificationStyle.cardDecoration(),
          child: Text(
            'No configurable notification categories are available.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
          ),
        ),
      );
    }

    if (includeFooterNote) {
      content.add(
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: _buildInfoNote(),
        ),
      );
    }

    return content;
  }

  Widget _buildSectionHeader(_PreferenceSection section) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: section.bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: section.accentColor.withOpacity(0.2),
                width: 1.2,
              ),
            ),
            child: Icon(section.icon, color: section.accentColor, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.title,
                  style: TextStyle(
                    color: Colors.grey.shade900,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  section.description,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildCardGrid(
    List<WorkerNotificationPreference> items,
    Color accentColor,
    bool twoColumns,
  ) {
    if (!twoColumns) {
      return [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildPreferenceCard(item, accentColor),
          ),
      ];
    }

    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildPreferenceCard(items[i], accentColor)),
              const SizedBox(width: 14),
              Expanded(
                child: i + 1 < items.length
                    ? _buildPreferenceCard(items[i + 1], accentColor)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return rows;
  }

  Widget _buildPreferenceCard(
    WorkerNotificationPreference item,
    Color accentColor,
  ) {
    final saving = _saving.contains(item.type);
    final pushVal = _effectivePush(item);
    final inAppVal = _effectiveInApp(item);
    final anyEnabled = pushVal || inAppVal;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: NotificationStyle.cardDecoration(),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Container(
              width: 4,
              color: anyEnabled ? accentColor : Colors.grey.shade300,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _label(item.type),
                            style: TextStyle(
                              color: Colors.grey.shade900,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _description(item.type),
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (saving)
                      const Padding(
                        padding: EdgeInsets.only(left: 10, top: 2),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: Colors.grey.shade200),
                _buildToggleRow(
                  icon: Icons.phone_iphone_rounded,
                  label: 'Device push',
                  value: pushVal,
                  enabled: !saving,
                  activeColor: accentColor,
                  onChanged: (value) => _save(item, pushEnabled: value),
                ),
                Divider(height: 1, color: Colors.grey.shade100),
                _buildToggleRow(
                  icon: Icons.notifications_active_outlined,
                  label: 'In-app updates',
                  value: inAppVal,
                  enabled: !saving,
                  activeColor: accentColor,
                  onChanged: (value) => _save(item, inAppEnabled: value),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggleRow({
    required IconData icon,
    required String label,
    required bool value,
    required bool enabled,
    required Color activeColor,
    required ValueChanged<bool> onChanged,
  }) {
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: value
                    ? activeColor.withOpacity(0.12)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                color: value ? activeColor : Colors.grey.shade500,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: value ? Colors.black87 : Colors.grey.shade600,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Switch.adaptive(
              value: value,
              onChanged: enabled ? onChanged : null,
              thumbColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return Colors.grey.shade100;
                }
                return Colors.white;
              }),
              trackColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return states.contains(WidgetState.disabled)
                      ? activeColor.withOpacity(0.45)
                      : activeColor;
                }
                return const Color(0xFFE5E7EB);
              }),
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
              trackOutlineWidth: WidgetStateProperty.all(0),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
          ],
        ),
      ),
    );
  }

  String _label(String type) => switch (type) {
    'WORKER_ASSIGNED' => 'New assignments',
    'WORKER_UNASSIGNED' => 'Removed step assignments',
    'FORM_ASSIGNED' => 'New forms',
    'FORM_UNASSIGNED' => 'Forms removed from your tasks',
    'FORM_SUBMITTED' => 'Form submissions',
    'ASSET_ASSIGNED' => 'Assets assigned',
    'ASSET_RETURNED' => 'Assets returned',
    'ASSET_ASSIGNMENT_UPDATED' => 'Asset assignment changes',
    'ASSET_LOCATION_UPDATED' => 'Asset location changes',
    'STEP_STATUS_CHANGED' => 'Task status changed',
    'STEP_COMPLETED' => 'Completed tasks',
    'STEP_COMMENT_ADDED' => 'New comments',
    'STEP_COMMENT_UPDATED' => 'Edited comments',
    'STEP_ATTACHMENT_ADDED' => 'New attachments',
    'STEP_ATTACHMENT_UPDATED' => 'Edited attachments',
    'VISIT_LOG_ADDED' => 'Visit logs',
    'STEP_SLA_BREACHED' => 'Task SLA warnings',
    'ASSET_SLA_BREACHED' => 'Asset SLA warnings',
    'USER_MENTIONED' => 'Mentions of you',
    'MENTION_SENT' => 'Mentions you sent',
    _ => type.replaceAll('_', ' ').toLowerCase(),
  };

  String _description(String type) => switch (type) {
    'WORKER_ASSIGNED' => 'When a task is assigned to you',
    'WORKER_UNASSIGNED' => 'When a company removes your step assignment',
    'FORM_ASSIGNED' => 'When a company assigns you a form',
    'FORM_UNASSIGNED' => 'When an assigned form is removed or reassigned',
    'FORM_SUBMITTED' =>
      'Confirmation of a submitted form (usually sent to the company)',
    'ASSET_ASSIGNED' => 'When equipment is assigned to you',
    'ASSET_RETURNED' => 'When equipment is recorded as returned',
    'ASSET_ASSIGNMENT_UPDATED' => 'Changes to an equipment assignment',
    'ASSET_LOCATION_UPDATED' =>
      'Equipment location updates (usually sent to the company)',
    'STEP_STATUS_CHANGED' => 'Changes to task progress',
    'STEP_SLA_BREACHED' || 'ASSET_SLA_BREACHED' => 'Time-sensitive alerts',
    'USER_MENTIONED' || 'MENTION_SENT' => 'Comment and discussion mentions',
    'STEP_COMMENT_ADDED' ||
    'STEP_COMMENT_UPDATED' => 'Updates in task conversations',
    'STEP_ATTACHMENT_ADDED' ||
    'STEP_ATTACHMENT_UPDATED' => 'Changes to shared task files',
    _ => 'Updates related to your workflow',
  };
}

class _HeroStatChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeroStatChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 13.5),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreferenceSection {
  final String title;
  final String description;
  final IconData icon;
  final Color accentColor;
  final Color bgColor;
  final Set<String> types;

  const _PreferenceSection(
    this.title,
    this.description,
    this.icon,
    this.accentColor,
    this.bgColor,
    this.types,
  );
}

final _sections = <_PreferenceSection>[
  _PreferenceSection(
    'Tasks & Workflow',
    'Assignments, progress, and completed work.',
    Icons.task_alt_rounded,
    Colors.indigo.shade600,
    Colors.indigo.shade50,
    const {
      'WORKER_ASSIGNED',
      'WORKER_UNASSIGNED',
      'STEP_STATUS_CHANGED',
      'STEP_COMPLETED',
      'VISIT_LOG_ADDED',
    },
  ),
  _PreferenceSection(
    'Forms & Equipment',
    'Documents and assets connected to your work.',
    Icons.inventory_2_rounded,
    Colors.orange.shade700,
    Colors.orange.shade50,
    const {
      'FORM_ASSIGNED',
      'FORM_UNASSIGNED',
      'FORM_SUBMITTED',
      'ASSET_ASSIGNED',
      'ASSET_RETURNED',
      'ASSET_ASSIGNMENT_UPDATED',
      'ASSET_LOCATION_UPDATED',
    },
  ),
  _PreferenceSection(
    'Conversations & Files',
    'Comments, mentions, and shared attachments.',
    Icons.forum_outlined,
    Colors.blue.shade600,
    Colors.blue.shade50,
    const {
      'STEP_COMMENT_ADDED',
      'STEP_COMMENT_UPDATED',
      'STEP_ATTACHMENT_ADDED',
      'STEP_ATTACHMENT_UPDATED',
      'USER_MENTIONED',
      'MENTION_SENT',
    },
  ),
  _PreferenceSection(
    'Important Alerts',
    'Time-sensitive SLA notifications.',
    Icons.warning_amber_rounded,
    Colors.red.shade600,
    Colors.red.shade50,
    const {'STEP_SLA_BREACHED', 'ASSET_SLA_BREACHED'},
  ),
];
