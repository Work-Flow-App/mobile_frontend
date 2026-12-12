import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_frontend/models/notification/notification_types.dart';
import 'package:mobile_frontend/widgets/notification/notification_style.dart';

/// Mobile horizontal filter bar with iOS/Android adaptive segmented switcher.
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
        Row(
          children: [
            _AdaptiveScopeSwitch(
              unreadOnly: unreadOnly,
              unreadCount: unreadCount,
              onChanged: onUnreadOnlyChanged,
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
                minimumSize: const Size(48, 40),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: markingAll
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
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
        SizedBox(
          height: 38,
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
                    icon: NotificationStyle.iconForGroup(entry.key),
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
                      : 'More',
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
                      showNotificationTypePicker(
                        context: context,
                        selectedType: selectedType,
                        onTypeSelected: onTypeSelected,
                      );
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
}

/// Vertical sidebar filter navigation for tablet and desktop screens.
class NotificationSidebarFilters extends StatelessWidget {
  final bool unreadOnly;
  final int unreadCount;
  final String? selectedType;
  final ValueChanged<bool> onUnreadOnlyChanged;
  final ValueChanged<String?> onTypeSelected;

  const NotificationSidebarFilters({
    super.key,
    required this.unreadOnly,
    required this.unreadCount,
    required this.selectedType,
    required this.onUnreadOnlyChanged,
    required this.onTypeSelected,
  });

  bool get _isSpecificTypeSelected =>
      selectedType != null &&
      !NotificationTypes.groups.containsKey(selectedType);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'VIEW',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.grey.shade500,
              letterSpacing: 1.1,
            ),
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: _AdaptiveScopeSwitch(
            unreadOnly: unreadOnly,
            unreadCount: unreadCount,
            expanded: true,
            onChanged: onUnreadOnlyChanged,
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                'CATEGORIES',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade500,
                  letterSpacing: 1.1,
                ),
              ),
            ),
            const Spacer(),
            if (selectedType != null)
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTypeSelected(null);
                },
                child: Text(
                  'Reset',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _SidebarFilterTile(
          label: 'All updates',
          icon: Icons.all_inbox_rounded,
          accentColor: Colors.black,
          selected: selectedType == null,
          onTap: () => onTypeSelected(null),
        ),
        ...NotificationTypes.groups.entries.map((entry) {
          final isSelected = selectedType == entry.key;
          return _SidebarFilterTile(
            label: entry.value,
            icon: NotificationStyle.iconForGroup(entry.key),
            accentColor: NotificationStyle.colorForGroup(entry.key),
            selected: isSelected,
            onTap: () => onTypeSelected(isSelected ? null : entry.key),
          );
        }),
        const SizedBox(height: 10),
        Divider(height: 1, color: Colors.grey.shade200),
        const SizedBox(height: 10),
        _SidebarFilterTile(
          label: _isSpecificTypeSelected
              ? NotificationTypes.label(selectedType!)
              : 'Specific event...',
          icon: Icons.filter_list_rounded,
          accentColor: Colors.black,
          selected: _isSpecificTypeSelected,
          trailing: _isSpecificTypeSelected
              ? const Icon(Icons.close_rounded, size: 16, color: Colors.white)
              : Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: Colors.grey.shade500,
                ),
          onTap: () {
            if (_isSpecificTypeSelected) {
              onTypeSelected(null);
            } else {
              showNotificationTypePicker(
                context: context,
                selectedType: selectedType,
                onTypeSelected: onTypeSelected,
              );
            }
          },
        ),
      ],
    );
  }
}

/// Shows an adaptive dialog on wide screens and a bottom sheet on phones.
void showNotificationTypePicker({
  required BuildContext context,
  required String? selectedType,
  required ValueChanged<String?> onTypeSelected,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= 700;
  final specificTypes = NotificationTypes.values
      .where((type) => type != 'FORCE_LOGOUT')
      .toList();

  Widget buildBody(
    BuildContext modalContext,
    ScrollController? scrollController,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isWide) ...[
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Filter by Notification Type',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
              ),
              if (selectedType != null)
                TextButton(
                  onPressed: () {
                    Navigator.pop(modalContext);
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
              if (isWide)
                IconButton(
                  onPressed: () => Navigator.pop(modalContext),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                  Navigator.pop(modalContext);
                  onTypeSelected(null);
                },
              ),
              ...NotificationTypes.groups.entries.map((entry) {
                return _SheetOptionTile(
                  icon: NotificationStyle.iconForGroup(entry.key),
                  iconColor: NotificationStyle.colorForGroup(entry.key),
                  iconBg: NotificationStyle.colorForGroup(
                    entry.key,
                  ).withOpacity(0.1),
                  label: entry.value,
                  selected: selectedType == entry.key,
                  onTap: () {
                    Navigator.pop(modalContext);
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
                final visual = NotificationStyle.visualForType(type);
                return _SheetOptionTile(
                  icon: visual.icon,
                  iconColor: visual.color,
                  iconBg: visual.background,
                  label: NotificationTypes.label(type),
                  selected: selectedType == type,
                  onTap: () {
                    Navigator.pop(modalContext);
                    onTypeSelected(type);
                  },
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  if (isWide) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 620),
          child: buildBody(dialogContext, null),
        ),
      ),
    );
    return;
  }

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
              child: buildBody(sheetContext, scrollController),
            ),
          );
        },
      );
    },
  );
}

class _AdaptiveScopeSwitch extends StatelessWidget {
  final bool unreadOnly;
  final int unreadCount;
  final bool expanded;
  final ValueChanged<bool> onChanged;

  const _AdaptiveScopeSwitch({
    required this.unreadOnly,
    required this.unreadCount,
    required this.onChanged,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final badge = unreadCount > 0
        ? (unreadCount > 99 ? '99+' : '$unreadCount')
        : null;

    if (NotificationStyle.isApplePlatform(context)) {
      return CupertinoSlidingSegmentedControl<bool>(
        groupValue: unreadOnly,
        backgroundColor: Colors.grey.shade200,
        thumbColor: Colors.white,
        padding: const EdgeInsets.all(3),
        onValueChanged: (value) {
          if (value != null && value != unreadOnly) {
            HapticFeedback.selectionClick();
            onChanged(value);
          }
        },
        children: {
          false: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Text(
              'All',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.black,
              ),
            ),
          ),
          true: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'Unread',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        },
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade200.withOpacity(0.8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        children: [
          _buildSegment(
            label: 'All',
            selected: !unreadOnly,
            expanded: expanded,
            onTap: () {
              if (unreadOnly) {
                HapticFeedback.selectionClick();
                onChanged(false);
              }
            },
          ),
          _buildSegment(
            label: 'Unread',
            badge: badge,
            selected: unreadOnly,
            expanded: expanded,
            onTap: () {
              if (!unreadOnly) {
                HapticFeedback.selectionClick();
                onChanged(true);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSegment({
    required String label,
    required bool selected,
    required bool expanded,
    required VoidCallback onTap,
    String? badge,
  }) {
    final child = GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
          mainAxisAlignment: MainAxisAlignment.center,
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
                  badge,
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
    return expanded ? Expanded(child: child) : child;
  }
}

class _SidebarFilterTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color accentColor;
  final bool selected;
  final Widget? trailing;
  final VoidCallback onTap;

  const _SidebarFilterTile({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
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
                Icon(
                  icon,
                  size: 18,
                  color: selected ? Colors.white : accentColor,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? Colors.white : Colors.grey.shade800,
                    ),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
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
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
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
