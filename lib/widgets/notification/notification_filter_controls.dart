import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

class NotificationFilterControls extends StatelessWidget {
  final bool unreadOnly;
  final int unreadCount;
  final String? selectedType;
  final bool markingAll;
  final ValueChanged<bool> onUnreadOnlyChanged;
  final ValueChanged<String?> onTypeSelected;
  final VoidCallback onMarkAllRead;

  const NotificationFilterControls({
    super.key,
    required this.unreadOnly,
    required this.unreadCount,
    required this.selectedType,
    required this.markingAll,
    required this.onUnreadOnlyChanged,
    required this.onTypeSelected,
    required this.onMarkAllRead,
  });

  bool get _isSpecificTypeSelected =>
      selectedType != null &&
      !NotificationTypes.groups.containsKey(selectedType);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Row 1: All / Unread segmented control + Read all action
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.grey.shade200.withOpacity(0.75),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SegmentTab(
                    label: 'All',
                    selected: !unreadOnly,
                    onTap: () {
                      if (unreadOnly) {
                        HapticFeedback.selectionClick();
                        onUnreadOnlyChanged(false);
                      }
                    },
                  ),
                  _SegmentTab(
                    label: 'Unread',
                    badge: unreadCount > 0
                        ? (unreadCount > 99 ? '99+' : '$unreadCount')
                        : null,
                    selected: unreadOnly,
                    onTap: () {
                      if (!unreadOnly) {
                        HapticFeedback.selectionClick();
                        onUnreadOnlyChanged(true);
                      }
                    },
                  ),
                ],
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: unreadCount == 0 || markingAll ? null : onMarkAllRead,
              style: TextButton.styleFrom(
                foregroundColor: Colors.black,
                disabledForegroundColor: Colors.grey.shade400,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: const Size(48, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: markingAll
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.done_all_rounded, size: 18),
              label: const Text(
                'Read all',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Row 2: Horizontal quick-category chips + Specific event sheet trigger
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _FilterPill(
                label: 'All types',
                selected: selectedType == null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTypeSelected(null);
                },
              ),
              ...NotificationTypes.groups.entries.map((entry) {
                final isSelected = selectedType == entry.key;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _FilterPill(
                    label: entry.value,
                    icon: _iconForGroup(entry.key),
                    selected: isSelected,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onTypeSelected(isSelected ? null : entry.key);
                    },
                  ),
                );
              }),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _FilterPill(
                  label: _isSpecificTypeSelected
                      ? NotificationTypes.label(selectedType!)
                      : 'More filters',
                  icon: Icons.tune_rounded,
                  trailingIcon: _isSpecificTypeSelected
                      ? Icons.close_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  selected: _isSpecificTypeSelected,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    if (_isSpecificTypeSelected) {
                      onTypeSelected(null);
                    } else {
                      _showTypePickerSheet(context);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  IconData _iconForGroup(String key) => switch (key) {
    'group:forms' => Icons.assignment_outlined,
    'group:assets' => Icons.inventory_2_outlined,
    'group:workflows' => Icons.task_alt_rounded,
    'group:discussion' => Icons.forum_outlined,
    'group:alerts' => Icons.warning_amber_rounded,
    _ => Icons.filter_list_rounded,
  };

  void _showTypePickerSheet(BuildContext context) {
    final specificTypes = NotificationTypes.values
        .where((type) => type != 'FORCE_LOGOUT')
        .toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.45,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Filter by Notification Type',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                          ),
                          if (selectedType != null)
                            TextButton(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                onTypeSelected(null);
                              },
                              child: const Text(
                                'Reset',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 8, bottom: 8),
                            child: Text(
                              'CATEGORIES',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey.shade500,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          _SheetOptionTile(
                            icon: Icons.all_inbox_rounded,
                            iconColor: Colors.black,
                            iconBg: Colors.grey.shade200,
                            label: 'All types',
                            selected: selectedType == null,
                            onTap: () {
                              Navigator.pop(sheetContext);
                              onTypeSelected(null);
                            },
                          ),
                          ...NotificationTypes.groups.entries.map((entry) {
                            return _SheetOptionTile(
                              icon: _iconForGroup(entry.key),
                              iconColor: Colors.black87,
                              iconBg: Colors.grey.shade200,
                              label: entry.value,
                              selected: selectedType == entry.key,
                              onTap: () {
                                Navigator.pop(sheetContext);
                                onTypeSelected(entry.key);
                              },
                            );
                          }),
                          const SizedBox(height: 16),
                          Padding(
                            padding: const EdgeInsets.only(left: 8, bottom: 8),
                            child: Text(
                              'SPECIFIC EVENTS',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey.shade500,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          ...specificTypes.map((type) {
                            final visual = NotificationStyle.visualForType(
                              type,
                            );
                            return _SheetOptionTile(
                              icon: visual.icon,
                              iconColor: visual.color,
                              iconBg: visual.background,
                              label: NotificationTypes.label(type),
                              selected: selectedType == type,
                              onTap: () {
                                Navigator.pop(sheetContext);
                                onTypeSelected(type);
                              },
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SegmentTab extends StatelessWidget {
  final String label;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? Colors.black : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.12),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.grey.shade700,
                fontSize: 13,
                fontWeight: selected ? FontWeight.bold : FontWeight.w600,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withOpacity(0.22)
                      : Colors.black.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.black87,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.black : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? Colors.black : Colors.grey.shade300,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: selected ? Colors.white : Colors.grey.shade700,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.black87,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 4),
                Icon(
                  trailingIcon,
                  size: 16,
                  color: selected ? Colors.white : Colors.grey.shade700,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SheetOptionTile({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: selected ? Colors.black.withOpacity(0.06) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? Colors.black : Colors.grey.shade200,
        ),
      ),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        title: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: Colors.black87,
          ),
        ),
        trailing: selected
            ? const Icon(
                Icons.check_circle_rounded,
                color: Colors.black,
                size: 20,
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}
