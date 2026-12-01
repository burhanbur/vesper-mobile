import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme_ext.dart';

class AppSegmentOption<T> {
  final T value;
  final String label;
  final Key? key;
  final IconData? icon;

  const AppSegmentOption({
    required this.value,
    required this.label,
    this.key,
    this.icon,
  });
}

/// Modern Wise/Apple-inspired segmented control with tactile active pill.
class AppSegmentedControl<T> extends StatelessWidget {
  final List<AppSegmentOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onChanged;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const AppSegmentedControl({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    this.padding = const EdgeInsets.all(4),
    this.borderRadius = 16,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.surfaceVariant,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: _SegmentPill(
                key: option.key,
                label: option.label,
                icon: option.icon,
                selected: option.value == selectedValue,
                radius: (borderRadius - 4).clamp(10.0, 14.0),
                onTap: () {
                  if (option.value == selectedValue) return;
                  HapticFeedback.selectionClick();
                  onChanged(option.value);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final double radius;
  final VoidCallback onTap;

  const _SegmentPill({
    super.key,
    required this.label,
    required this.selected,
    required this.radius,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final selectedBg = isDark ? AppColors.accent : AppColors.primary;
    final selectedFg = isDark ? AppColors.primaryDark : Colors.white;
    final unselectedFg = context.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? selectedBg : Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: selected && !isDark
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: 15,
                      color: selected ? selectedFg : unselectedFg,
                    ),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selected ? selectedFg : unselectedFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
