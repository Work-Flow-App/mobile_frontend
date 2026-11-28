/// Exact values of the backend NotificationType enum. The notification inbox
/// filters locally because GET /notifications does not accept a type parameter.
class NotificationTypes {
  NotificationTypes._();

  static const List<String> values = [
    'FORCE_LOGOUT',
    'VISIT_LOG_ADDED',
    'STEP_STATUS_CHANGED',
    'STEP_COMPLETED',
    'STEP_COMMENT_ADDED',
    'STEP_ATTACHMENT_ADDED',
    'STEP_COMMENT_UPDATED',
    'STEP_ATTACHMENT_UPDATED',
    'WORKER_ASSIGNED',
    'WORKER_UNASSIGNED',
    'ASSET_SLA_BREACHED',
    'STEP_SLA_BREACHED',
    'USER_MENTIONED',
    'MENTION_SENT',
    'FORM_ASSIGNED',
    'FORM_UNASSIGNED',
    'FORM_SUBMITTED',
    'ASSET_ASSIGNED',
    'ASSET_RETURNED',
    'ASSET_ASSIGNMENT_UPDATED',
    'ASSET_LOCATION_UPDATED',
  ];

  static const Map<String, String> groups = {
    'group:forms': 'Forms',
    'group:assets': 'Assets',
    'group:workflows': 'Workflow & steps',
    'group:discussion': 'Comments, files & mentions',
    'group:alerts': 'SLA alerts',
  };

  static bool matches(String type, String? filter) {
    if (filter == null) return true;
    switch (filter) {
      case 'group:forms':
        return type.startsWith('FORM_');
      case 'group:assets':
        return type.startsWith('ASSET_');
      case 'group:workflows':
        return (type.startsWith('STEP_') &&
                !type.contains('COMMENT') &&
                !type.contains('ATTACHMENT') &&
                !type.contains('SLA')) ||
            type.startsWith('WORKER_') || type == 'VISIT_LOG_ADDED';
      case 'group:discussion':
        return type.contains('COMMENT') || type.contains('ATTACHMENT') ||
            type == 'USER_MENTIONED' || type == 'MENTION_SENT';
      case 'group:alerts':
        return type.endsWith('SLA_BREACHED');
      default:
        return type == filter;
    }
  }

  static bool isUnassignment(String type) =>
      type == 'FORM_UNASSIGNED' || type == 'WORKER_UNASSIGNED';

  static bool isForm(String type) => type.startsWith('FORM_');

  static bool isAsset(String type) => type.startsWith('ASSET_');

  static bool isDiscussion(String type) =>
      type.contains('COMMENT') || type.contains('ATTACHMENT') ||
      type == 'USER_MENTIONED' || type == 'MENTION_SENT';

  static String label(String type) {
    if (type == 'USER_MENTIONED') return 'You were mentioned';
    if (type == 'MENTION_SENT') return 'Mention sent';
    return type.split('_').map((part) {
      if (part == 'SLA') return 'SLA';
      return part.isEmpty ? '' : '${part[0]}${part.substring(1).toLowerCase()}';
    }).join(' ');
  }

  static String filterLabel(String? filter) =>
      filter == null ? 'All types' : (groups[filter] ?? label(filter));
}
