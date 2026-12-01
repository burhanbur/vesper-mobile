import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Standardized fintech typography built on Plus Jakarta Sans.
/// Use [money] or [tabular] for all Rupiah amounts, balances, and percentages
/// so numeric columns stay aligned and never jitter during updates.
class AppTextStyles {
  AppTextStyles._();

  static const String fontFamily = 'PlusJakartaSans';

  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  // ── Hierarchy Scale (6 levels, no text < 11px) ─────────────────────────────
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6,
    height: 1.15,
    color: AppColors.textPrimary,
  );

  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    height: 1.25,
    color: AppColors.textPrimary,
  );

  static const TextStyle section = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    height: 1.3,
    color: AppColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: AppColors.textSecondary,
  );

  static const TextStyle badge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
    height: 1.2,
    color: AppColors.textSecondary,
  );

  // ── Tabular Money & Numeric Helpers ────────────────────────────────────────
  static TextStyle money({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w700,
    Color color = AppColors.textPrimary,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing ?? (fontSize >= 22 ? -0.5 : -0.2),
      height: height,
      fontFeatures: tabular,
    );
  }

  static TextStyle heroMoney({
    double fontSize = 26,
    Color color = Colors.white,
  }) => money(
    fontSize: fontSize,
    fontWeight: FontWeight.w800,
    color: color,
    letterSpacing: -0.6,
    height: 1.15,
  );
}
