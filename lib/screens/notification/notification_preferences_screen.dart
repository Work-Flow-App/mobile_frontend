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
  final Set<String> _saving = {};

  Future<void> _save(
    WorkerNotificationPreference preference, {
    bool? pushEnabled,
    bool? inAppEnabled,
  }) async {
    if (_saving.contains(preference.type)) return;
    HapticFeedback.selectionClick();
    setState(() => _saving.add(preference.type));
    try {
      await ref
          .read(notificationApiProvider)
          .updatePreference(
            type: preference.type,
            pushEnabled: pushEnabled,
            inAppEnabled: inAppEnabled,
          );
      ref.invalidate(notificationPreferencesProvider);
    } catch (_) {
      if (mounted) {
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
      if (mounted) setState(() => _saving.remove(preference.type));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(notificationPreferencesProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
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
              elevation: innerBoxIsScrolled ? 2 : 0,
              shadowColor: Colors.black.withOpacity(0.3),
              actions: const [
                Padding(
                  padding: EdgeInsets.only(right: 16.0),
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
            final twoColumns = constraints.maxWidth >= 760;
            final visible =
                settingsAsync.valueOrNull
                    ?.where((item) => item.type != 'FORCE_LOGOUT')
                    .toList() ??
                const <WorkerNotificationPreference>[];

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: RefreshIndicator.adaptive(
                  color: Colors.black,
                  onRefresh: () async =>
                      ref.refresh(notificationPreferencesProvider.future),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      twoColumns ? 24 : 16,
                      12,
                      twoColumns ? 24 : 16,
                      40,
                    ),
                    children: [
                      _buildHeroBanner(visible, twoColumns),
                      const SizedBox(height: 12),
                      ...settingsAsync.when(
                        loading: () => const <Widget>[
                          SizedBox(
                            height: 220,
                            child: Center(
                              child: CircularProgressIndicator.adaptive(
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.black,
                                ),
                              ),
                            ),
                          ),
                        ],
                        error: (_, __) => <Widget>[_buildErrorCard()],
                        data: (settings) =>
                            _buildSections(settings, twoColumns),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeroBanner(
    List<WorkerNotificationPreference> visible,
    bool wide,
  ) {
    final pushCount = visible.where((e) => e.pushEnabled).length;
    final inAppCount = visible.where((e) => e.inAppEnabled).length;
    final total = visible.length;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(wide ? 24 : 20),
      decoration: NotificationStyle.heroDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Delivery Preferences',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Choose how push alerts and in-app updates reach you.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _HeroStatChip(
                  icon: Icons.phone_iphone_rounded,
                  label: 'Push active: $pushCount / $total',
                ),
                _HeroStatChip(
                  icon: Icons.notifications_active_outlined,
                  label: 'In-app active: $inAppCount / $total',
                ),
              ],
            ),
          ],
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
            onPressed: () => ref.invalidate(notificationPreferencesProvider),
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
    bool twoColumns,
  ) {
    final visible = settings
        .where((item) => item.type != 'FORCE_LOGOUT')
        .toList();
    final used = <String>{};
    final content = <Widget>[];

    for (final section in _sections) {
      final items = visible
          .where((item) => section.types.contains(item.type))
          .toList();
      if (items.isEmpty) continue;
      used.addAll(items.map((item) => item.type));
      content.add(_buildSectionHeader(section));
      content.addAll(_buildCardGrid(items, section.accentColor, twoColumns));
    }

    final others = visible.where((item) => !used.contains(item.type)).toList();
    if (others.isNotEmpty) {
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

    content.add(
      Container(
        margin: const EdgeInsets.only(top: 20),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              color: Colors.grey.shade600,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Saved for your account. Your notification history stays '
                'available even if delivery is switched off. Device push also '
                'depends on your iOS or Android notification permissions. '
                'Email delivery is not yet available.',
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return content;
  }

  Widget _buildSectionHeader(_PreferenceSection section) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: section.bgColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: section.accentColor.withOpacity(0.2),
                width: 1.5,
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
                    fontWeight: FontWeight.bold,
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
    final anyEnabled = item.pushEnabled || item.inAppEnabled;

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
                  value: item.pushEnabled,
                  enabled: !saving,
                  activeColor: accentColor,
                  onChanged: (value) => _save(item, pushEnabled: value),
                ),
                Divider(height: 1, color: Colors.grey.shade100),
                _buildToggleRow(
                  icon: Icons.notifications_active_outlined,
                  label: 'In-app updates',
                  value: item.inAppEnabled,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, color: Colors.grey.shade600, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch.adaptive(
            value: value,
            activeColor: activeColor,
            onChanged: enabled ? onChanged : null,
            materialTapTargetSize: MaterialTapTargetSize.padded,
          ),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 14),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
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
