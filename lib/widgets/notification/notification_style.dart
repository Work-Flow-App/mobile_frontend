import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Semantic icon and palette for a notification category or event type.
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

/// Shared visual tokens matching HomeDashboard, TaskStatsScreen, AssetCard,
/// and StepInfoSection so notifications feel native to the rest of the app.
abstract final class NotificationStyle {
  static const Color ink = Colors.black;
  static const Color inkSoft = Color(0xFF2B2B2B);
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

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Colors.black, Color(0xFF333333)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static BoxDecoration heroDecoration() => BoxDecoration(
    gradient: heroGradient,
    borderRadius: cardRadius,
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.18),
        blurRadius: 12,
        offset: const Offset(0, 5),
      ),
    ],
  );

  static BoxDecoration cardDecoration({
    bool highlighted = false,
    Color? accentColor,
  }) => BoxDecoration(
    color: Colors.white,
    borderRadius: cardRadius,
    border: Border.all(
      color: highlighted && accentColor != null
          ? accentColor.withOpacity(0.28)
          : Colors.grey.shade200,
      width: 1.5,
    ),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(highlighted ? 0.05 : 0.03),
        blurRadius: highlighted ? 16 : 10,
        offset: const Offset(0, 5),
      ),
    ],
  );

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

  /// Maps backend NotificationType values to Material colors used in
  /// StepInfoSection, AssetCard, and TaskStatsScreen.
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
}
