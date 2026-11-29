import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class NotificationVisual {
  final IconData icon;
  final Color color;
  final Color background;

  const NotificationVisual({
    required this.icon,
    required this.color,
    required this.background,
  });
}

abstract final class NotificationStyle {
  static const Color ink = Colors.black;
  static const Color inkSoft = Color(0xFF1F242D);
  static const Color surfaceTint = Color(0xFFF6F7F9);
  static const Color textPrimary = Colors.black87;
  static Color get textMuted => Colors.grey.shade600;
  static Color get border => Colors.grey.shade200;
  static Color get subtleFill => Colors.grey.shade100;

  static Color get danger => Colors.red.shade600;
  static Color get dangerBg => Colors.red.shade50;
  static Color get success => Colors.teal.shade600;
  static Color get successBg => Colors.teal.shade50;

  static const double cardRadiusValue = 20;
  static BorderRadius get cardRadius => BorderRadius.circular(cardRadiusValue);

  static bool isApplePlatform(BuildContext context) {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  }

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF111318), Color(0xFF282D37)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static BoxDecoration heroDecoration() => BoxDecoration(
    gradient: heroGradient,
    borderRadius: cardRadius,
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.18),
        blurRadius: 18,
        offset: const Offset(0, 8),
      ),
    ],
  );

  static BoxDecoration cardDecoration({
    bool highlighted = false,
    bool selected = false,
    Color? accentColor,
  }) {
    final borderColor = selected
        ? Colors.black
        : (highlighted && accentColor != null
              ? accentColor.withOpacity(0.24)
              : Colors.grey.shade200);

    return BoxDecoration(
      color: selected
          ? const Color(0xFFF8F9FC)
          : (highlighted && accentColor != null
                ? Color.alphaBlend(accentColor.withOpacity(0.025), Colors.white)
                : Colors.white),
      borderRadius: cardRadius,
      border: Border.all(color: borderColor, width: selected ? 1.8 : 1.2),
      boxShadow: [
        if (selected)
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          )
        else
          BoxShadow(
            color: Colors.black.withOpacity(highlighted ? 0.045 : 0.025),
            blurRadius: highlighted ? 14 : 10,
            offset: const Offset(0, 4),
          ),
      ],
    );
  }

  static ButtonStyle get primaryButton => ElevatedButton.styleFrom(
    backgroundColor: Colors.black,
    foregroundColor: Colors.white,
    elevation: 0,
    minimumSize: const Size(48, 46),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );

  static ButtonStyle get secondaryOutlinedButton => OutlinedButton.styleFrom(
    foregroundColor: Colors.black,
    side: BorderSide(color: Colors.grey.shade300),
    minimumSize: const Size(48, 44),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );

  static Future<bool?> showAdaptiveConfirmDialog({
    required BuildContext context,
    required String title,
    required String message,
    required String confirmLabel,
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
  }) {
    if (isApplePlatform(context)) {
      return showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(title),
          content: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(message),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(cancelLabel),
            ),
            CupertinoDialogAction(
              isDefaultAction: !isDestructive,
              isDestructiveAction: isDestructive,
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      );
    }

    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Text(message),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              cancelLabel,
              style: const TextStyle(color: Colors.black),
            ),
          ),
          ElevatedButton(
            style: isDestructive
                ? ElevatedButton.styleFrom(
                    backgroundColor: danger,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  )
                : primaryButton,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  static IconData iconForGroup(String key) => switch (key) {
    'group:forms' => Icons.assignment_outlined,
    'group:assets' => Icons.inventory_2_outlined,
    'group:workflows' => Icons.task_alt_rounded,
    'group:discussion' => Icons.forum_outlined,
    'group:alerts' => Icons.warning_amber_rounded,
    _ => Icons.all_inbox_rounded,
  };

  static Color colorForGroup(String key) => switch (key) {
    'group:forms' => Colors.blue.shade600,
    'group:assets' => Colors.orange.shade700,
    'group:workflows' => Colors.indigo.shade600,
    'group:discussion' => Colors.purple.shade600,
    'group:alerts' => Colors.red.shade600,
    _ => Colors.black,
  };

  static NotificationVisual visualForType(String type) {
    if (type == 'WORKER_UNASSIGNED' || type == 'FORM_UNASSIGNED') {
      return NotificationVisual(
        icon: Icons.person_remove_outlined,
        color: Colors.blueGrey.shade600,
        background: Colors.blueGrey.shade50,
      );
    }
    if (type.contains('SLA')) {
      return NotificationVisual(
        icon: Icons.warning_amber_rounded,
        color: Colors.red.shade600,
        background: Colors.red.shade50,
      );
    }
    if (type.startsWith('FORM_')) {
      return NotificationVisual(
        icon: Icons.assignment_outlined,
        color: Colors.blue.shade600,
        background: Colors.blue.shade50,
      );
    }
    if (type.startsWith('ASSET_')) {
      return NotificationVisual(
        icon: Icons.inventory_2_rounded,
        color: Colors.orange.shade700,
        background: Colors.orange.shade50,
      );
    }
    if (type.contains('COMMENT') || type.contains('MENTION')) {
      return NotificationVisual(
        icon: Icons.chat_bubble_outline_rounded,
        color: Colors.indigo.shade600,
        background: Colors.indigo.shade50,
      );
    }
    if (type.contains('ATTACHMENT')) {
      return NotificationVisual(
        icon: Icons.attach_file_rounded,
        color: Colors.purple.shade600,
        background: Colors.purple.shade50,
      );
    }
    if (type == 'VISIT_LOG_ADDED') {
      return NotificationVisual(
        icon: Icons.timer_outlined,
        color: Colors.orange.shade700,
        background: Colors.orange.shade50,
      );
    }
    if (type.contains('COMPLETED')) {
      return NotificationVisual(
        icon: Icons.check_circle_outline_rounded,
        color: Colors.teal.shade600,
        background: Colors.teal.shade50,
      );
    }
    if (type.contains('ASSIGNED')) {
      return NotificationVisual(
        icon: Icons.assignment_ind_outlined,
        color: Colors.indigo.shade600,
        background: Colors.indigo.shade50,
      );
    }
    if (type == 'STEP_STATUS_CHANGED') {
      return NotificationVisual(
        icon: Icons.autorenew_rounded,
        color: Colors.teal.shade600,
        background: Colors.teal.shade50,
      );
    }
    return NotificationVisual(
      icon: Icons.notifications_none_rounded,
      color: Colors.black87,
      background: Colors.grey.shade100,
    );
  }

  static String dateGroupLabel(DateTime time) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(time.year, time.month, time.day);
    if (date == today) return 'Today';
    if (date == today.subtract(const Duration(days: 1))) return 'Yesterday';
    if (date.isAfter(today.subtract(const Duration(days: 7)))) {
      return 'This Week';
    }
    return 'Earlier';
  }

  static String relativeTime(DateTime time, {bool use24Hour = false}) {
    final now = DateTime.now();
    final elapsed = now.difference(time);
    if (elapsed.isNegative || elapsed.inMinutes < 1) return 'Just now';
    if (elapsed.inMinutes < 60) return '${elapsed.inMinutes}m ago';
    if (elapsed.inHours < 24) return '${elapsed.inHours}h ago';
    if (elapsed.inDays < 7) return '${elapsed.inDays}d ago';
    final pattern = use24Hour ? 'MMM d, HH:mm' : 'MMM d, h:mm a';
    return DateFormat(pattern).format(time);
  }

  static String fullTimestamp(DateTime time, {bool use24Hour = false}) {
    final pattern = use24Hour
        ? 'EEEE, MMM d, yyyy • HH:mm'
        : 'EEEE, MMM d, yyyy • h:mm a';
    return DateFormat(pattern).format(time.toLocal());
  }
}
