import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/notification/worker_notification.dart';
import 'package:mobile_frontend/providers/notification/notification_provider.dart';
import 'package:mobile_frontend/services/notification/notification_api.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

const _ink = NotificationStyle.ink;
const _muted = NotificationStyle.muted;
const _accent = NotificationStyle.accent;

class NotificationPreferencesScreen extends ConsumerStatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  ConsumerState<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends ConsumerState<NotificationPreferencesScreen> {
  final Set<String> _saving = {};

  Future<void> _save(WorkerNotificationPreference preference,
      {bool? pushEnabled, bool? inAppEnabled}) async {
    if (_saving.contains(preference.type)) return;
    setState(() => _saving.add(preference.type));
    try {
      await ref.read(notificationApiProvider).updatePreference(
        type: preference.type,
        pushEnabled: pushEnabled,
        inAppEnabled: inAppEnabled,
      );
      ref.invalidate(notificationPreferencesProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not save this preference. Please retry.'),
          backgroundColor: NotificationStyle.danger,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } finally {
      if (mounted) setState(() => _saving.remove(preference.type));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(notificationPreferencesProvider);
    return Scaffold(
      backgroundColor: NotificationStyle.canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Notification settings', style: TextStyle(
          color: _ink, fontWeight: FontWeight.w800, letterSpacing: -.4)),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: NotificationStyle.border),
        ),
      ),
      body: SafeArea(child: LayoutBuilder(builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 760;
        return Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: ListView(
            padding: EdgeInsets.fromLTRB(twoColumns ? 24 : 16, 24,
              twoColumns ? 24 : 16, 40),
            children: [
              const Text('PREFERENCES', style: TextStyle(
                color: _accent, letterSpacing: 1.5,
                fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(height: 7),
              const Text('Make updates work for you', style: TextStyle(
                color: _ink, letterSpacing: -.6,
                fontSize: 25, fontWeight: FontWeight.w800)),
              const SizedBox(height: 7),
              const Text('Choose which updates reach you, and where they appear.',
                style: TextStyle(color: _muted, fontSize: 14, height: 1.4)),
              const SizedBox(height: 24),
              _intro(twoColumns),
              const SizedBox(height: 16),
              ...settingsAsync.when(
                loading: () => <Widget>[
                  const SizedBox(height: 160,
                    child: Center(child: CircularProgressIndicator(color: _ink))),
                ],
                error: (_, __) => <Widget>[
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(22),
                    decoration: NotificationStyle.card(),
                    child: Column(children: [
                      const Icon(Icons.cloud_off_outlined, size: 32, color: _muted),
                      const SizedBox(height: 12),
                      const Text('Could not load preferences', style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        style: NotificationStyle.primaryButton,
                        onPressed: () => ref.invalidate(notificationPreferencesProvider),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Try again'),
                      ),
                    ]),
                  ),
                ],
                data: (settings) => _settingsContent(settings, twoColumns),
              ),
            ],
          ),
        ));
      })),
    );
  }

  Widget _intro(bool wide) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(wide ? 25 : 20),
    decoration: BoxDecoration(
      color: _ink,
      borderRadius: BorderRadius.circular(21),
    ),
    child: Row(children: [
      Container(
        width: 48, height: 48,
        decoration: BoxDecoration(color: const Color(0xFF313A34),
          borderRadius: BorderRadius.circular(15)),
        child: const Icon(Icons.tune_rounded, color: Colors.white, size: 24),
      ),
      const SizedBox(width: 15),
      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Your notifications, your rules', style: TextStyle(
          color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
        SizedBox(height: 5),
        Text('Fine-tune push alerts and live updates for each activity.',
          style: TextStyle(color: Color(0xFFCDD6CE), fontSize: 12, height: 1.4)),
      ])),
    ]),
  );

  List<Widget> _settingsContent(
      List<WorkerNotificationPreference> settings, bool twoColumns) {
    final visible = settings.where((item) => item.type != 'FORCE_LOGOUT').toList();
    final used = <String>{};
    final content = <Widget>[];
    for (final section in _sections) {
      final items = visible.where((item) => section.types.contains(item.type)).toList();
      if (items.isEmpty) continue;
      used.addAll(items.map((item) => item.type));
      content.add(_sectionHeader(section.title, section.description, section.icon));
      content.addAll(_cards(items, twoColumns));
    }
    final others = visible.where((item) => !used.contains(item.type)).toList();
    if (others.isNotEmpty) {
      content.add(_sectionHeader('Other updates',
        'Additional activity from your workspace.', Icons.more_horiz_rounded));
      content.addAll(_cards(others, twoColumns));
    }
    if (visible.isEmpty) {
      content.add(Container(
        margin: const EdgeInsets.only(top: 15),
        padding: const EdgeInsets.all(24),
        decoration: NotificationStyle.card(),
        child: const Text('No configurable notification categories are available.',
          textAlign: TextAlign.center, style: TextStyle(color: _muted)),
      ));
    }
    content.add(const Padding(
      padding: EdgeInsets.fromLTRB(5, 24, 5, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, color: _muted, size: 17),
        SizedBox(width: 9),
        Expanded(child: Text(
          'Saved for your account. Your notification history stays available even '
          'if delivery is switched off. Device push also depends on your iOS or '
          'Android notification permissions. Email delivery is not yet available.',
          style: TextStyle(color: _muted, fontSize: 12, height: 1.5),
        )),
      ]),
    ));
    return content;
  }

  Widget _sectionHeader(String title, String subtitle, IconData icon) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 25, 2, 13),
    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Container(
        width: 38, height: 38,
        decoration: BoxDecoration(color: NotificationStyle.accentLight,
          borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: _accent, size: 20),
      ),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: _ink,
          fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 3),
        Text(subtitle, style: const TextStyle(color: _muted, fontSize: 12)),
      ])),
    ]),
  );

  List<Widget> _cards(List<WorkerNotificationPreference> items, bool wide) {
    if (!wide) {
      return [for (final item in items) Padding(
        padding: const EdgeInsets.only(bottom: 11),
        child: _preferenceCard(item),
      )];
    }
    final result = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      result.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _preferenceCard(items[i])),
          const SizedBox(width: 12),
          Expanded(child: i + 1 < items.length
              ? _preferenceCard(items[i + 1])
              : const SizedBox.shrink()),
        ]),
      ));
    }
    return result;
  }

  Widget _preferenceCard(WorkerNotificationPreference item) {
    final saving = _saving.contains(item.type);
    return Container(
      decoration: NotificationStyle.card(),
      padding: const EdgeInsets.fromLTRB(16, 17, 16, 11),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_label(item.type), style: const TextStyle(
              color: _ink, fontWeight: FontWeight.w800, fontSize: 14, height: 1.3)),
            const SizedBox(height: 5),
            Text(_description(item.type), style: const TextStyle(
              color: _muted, fontSize: 12, height: 1.4)),
          ])),
          if (saving) ...[
            const SizedBox(width: 10),
            const SizedBox(width: 16, height: 16,
              child: CircularProgressIndicator(color: _accent, strokeWidth: 2)),
          ],
        ]),
        const SizedBox(height: 14),
        const Divider(height: 1, color: NotificationStyle.border),
        _toggle(
          icon: Icons.phone_iphone_rounded,
          label: 'Device push',
          value: item.pushEnabled,
          enabled: !saving,
          onChanged: (value) => _save(item, pushEnabled: value),
        ),
        const Divider(height: 1, color: NotificationStyle.border),
        _toggle(
          icon: Icons.notifications_active_outlined,
          label: 'In-app updates',
          value: item.inAppEnabled,
          enabled: !saving,
          onChanged: (value) => _save(item, inAppEnabled: value),
        ),
      ]),
    );
  }

  Widget _toggle({
    required IconData icon,
    required String label,
    required bool value,
    required bool enabled,
    required ValueChanged<bool> onChanged,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Icon(icon, color: _muted, size: 17),
      const SizedBox(width: 9),
      Expanded(child: Text(label, style: const TextStyle(
        color: _ink, fontSize: 13, fontWeight: FontWeight.w600))),
      Switch.adaptive(
        value: value,
        activeColor: _accent,
        onChanged: enabled ? onChanged : null,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    ]),
  );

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
        'FORM_SUBMITTED' => 'Confirmation of a submitted form (usually sent to the company)',
        'ASSET_ASSIGNED' => 'When equipment is assigned to you',
        'ASSET_RETURNED' => 'When equipment is recorded as returned',
        'ASSET_ASSIGNMENT_UPDATED' => 'Changes to an equipment assignment',
        'ASSET_LOCATION_UPDATED' => 'Equipment location updates (usually sent to the company)',
        'STEP_STATUS_CHANGED' => 'Changes to task progress',
        'STEP_SLA_BREACHED' || 'ASSET_SLA_BREACHED' => 'Time-sensitive alerts',
        'USER_MENTIONED' || 'MENTION_SENT' => 'Comment and discussion mentions',
        'STEP_COMMENT_ADDED' || 'STEP_COMMENT_UPDATED' => 'Updates in task conversations',
        'STEP_ATTACHMENT_ADDED' || 'STEP_ATTACHMENT_UPDATED' => 'Changes to shared task files',
        _ => 'Updates related to your workflow',
      };
}

class _PreferenceSection {
  final String title;
  final String description;
  final IconData icon;
  final Set<String> types;
  const _PreferenceSection(this.title, this.description, this.icon, this.types);
}

const _sections = <_PreferenceSection>[
  _PreferenceSection(
    'Tasks & workflow', 'Assignments, progress, and completed work.',
    Icons.assignment_outlined, {
      'WORKER_ASSIGNED', 'WORKER_UNASSIGNED', 'STEP_STATUS_CHANGED',
      'STEP_COMPLETED', 'VISIT_LOG_ADDED',
    },
  ),
  _PreferenceSection(
    'Forms & equipment', 'Documents and assets connected to your work.',
    Icons.inventory_2_outlined, {
      'FORM_ASSIGNED', 'FORM_UNASSIGNED', 'FORM_SUBMITTED',
      'ASSET_ASSIGNED', 'ASSET_RETURNED',
      'ASSET_ASSIGNMENT_UPDATED', 'ASSET_LOCATION_UPDATED',
    },
  ),
  _PreferenceSection(
    'Conversations & files', 'Comments, mentions, and shared attachments.',
    Icons.forum_outlined, {
      'STEP_COMMENT_ADDED', 'STEP_COMMENT_UPDATED',
      'STEP_ATTACHMENT_ADDED', 'STEP_ATTACHMENT_UPDATED',
      'USER_MENTIONED', 'MENTION_SENT',
    },
  ),
  _PreferenceSection(
    'Important alerts', 'Time-sensitive SLA notifications.',
    Icons.error_outline_rounded, {
      'STEP_SLA_BREACHED', 'ASSET_SLA_BREACHED',
    },
  ),
];
