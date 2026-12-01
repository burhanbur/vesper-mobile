import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Concise theme-aware surface, status & typography helpers so Clean Modern
/// Fintech UI adapts effortlessly between Light Mode and Dark Mode across
/// every page, card, modal, bottom sheet, and dialog.
extension AppThemeX on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  // ── Surfaces & Canvas ──────────────────────────────────────────────────────
  Color get bg => isDark ? AppColors.darkBackground : AppColors.background;
  Color get surface => isDark ? AppColors.darkSurface : AppColors.surface;
  Color get surfaceVariant =>
      isDark ? AppColors.darkSurfaceVariant : AppColors.surfaceVariant;
  Color get borderColor => isDark ? AppColors.darkBorder : AppColors.border;
  Color get borderSubtleColor =>
      isDark ? AppColors.darkDivider : AppColors.borderSubtle;
  Color get dividerColor => isDark ? AppColors.darkDivider : AppColors.divider;

  // ── Typography ─────────────────────────────────────────────────────────────
  Color get textPrimary =>
      isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
  Color get textSecondary =>
      isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
  Color get textMuted =>
      isDark ? AppColors.darkTextMuted : AppColors.textMuted;

  // ── Brand & Primary Interactive ────────────────────────────────────────────
  Color get brandColor => isDark ? AppColors.accent : AppColors.primary;
  Color get onBrand => isDark ? AppColors.primaryDark : Colors.white;
  Color get brandSoftBg =>
      isDark ? AppColors.accent.withValues(alpha: 0.16) : AppColors.accentLight;
  Color get brandSoftFg => isDark ? AppColors.accent : AppColors.accentDark;

  // ── Semantic Status (Foreground + Soft Pill Background) ────────────────────
  Color get incomeColor =>
      isDark ? const Color(0xFF34D399) : AppColors.income;
  Color get incomeBg => isDark
      ? const Color(0xFF34D399).withValues(alpha: 0.15)
      : AppColors.incomeLight;

  Color get expenseColor =>
      isDark ? const Color(0xFFF87171) : AppColors.expense;
  Color get expenseBg => isDark
      ? const Color(0xFFF87171).withValues(alpha: 0.15)
      : AppColors.expenseLight;

  Color get warningColor =>
      isDark ? const Color(0xFFFBBF24) : AppColors.warning;
  Color get warningBg => isDark
      ? const Color(0xFFFBBF24).withValues(alpha: 0.15)
      : AppColors.warningLight;

  Color get infoColor => isDark ? const Color(0xFF60A5FA) : AppColors.info;
  Color get infoBg => isDark
      ? const Color(0xFF60A5FA).withValues(alpha: 0.15)
      : AppColors.infoLight;

  Color get investColor =>
      isDark ? const Color(0xFFA78BFA) : AppColors.investment;
  Color get investBg => isDark
      ? const Color(0xFFA78BFA).withValues(alpha: 0.15)
      : AppColors.investmentLight;

  /// Elevated borderless card shadows in Light Mode; subtle edge in Dark Mode.
  List<BoxShadow> get softCardShadow => isDark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
          BoxShadow(
            color: Color(0x050F172A),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ];

  BoxDecoration cardDecoration({double radius = 22, Color? color}) {
    return BoxDecoration(
      color: color ?? surface,
      borderRadius: BorderRadius.circular(radius),
      border: isDark
          ? Border.all(color: AppColors.darkBorder.withValues(alpha: 0.85))
          : null,
      boxShadow: softCardShadow,
    );
  }

  ShapeBorder cardShape({double radius = 22}) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: isDark
          ? BorderSide(color: AppColors.darkBorder.withValues(alpha: 0.85))
          : BorderSide.none,
    );
  }
}
