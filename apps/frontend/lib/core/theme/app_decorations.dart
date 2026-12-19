import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'app_tokens.dart';

/// Centralized container, surface, pill, and sheet decorations.
/// Feature screens should compose these helpers rather than declaring ad-hoc inline BoxDecorations.
abstract final class AppDecorations {
  static BoxDecoration card({
    Color? color,
    Color? borderColor,
    double radius = AppRadius.md,
  }) {
    return BoxDecoration(
      color: color ?? AppTheme.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? AppTheme.border),
    );
  }

  static BoxDecoration elevatedCard({
    Color? color,
    Color? borderColor,
    double radius = AppRadius.lg,
  }) {
    return BoxDecoration(
      color: color ?? AppTheme.surfaceElevated,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? AppTheme.border.withValues(alpha: 0.8)),
    );
  }

  static BoxDecoration sheet({Color? color}) {
    return BoxDecoration(
      color: color ?? AppTheme.surfaceElevated,
      borderRadius: AppRadius.sheetTop,
      border: Border.all(color: AppTheme.border.withValues(alpha: 0.7)),
    );
  }

  static BoxDecoration statusBanner(Color tone, {double radius = AppRadius.sm}) {
    return BoxDecoration(
      color: tone.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: tone.withValues(alpha: 0.35)),
    );
  }

  static BoxDecoration pill({
    Color? color,
    Color? borderColor,
  }) {
    return BoxDecoration(
      color: color ?? AppTheme.surface,
      borderRadius: AppRadius.pillAll,
      border: Border.all(color: borderColor ?? AppTheme.border),
    );
  }

  static BoxDecoration iconBadge(Color tone, {double radius = AppRadius.sm}) {
    return BoxDecoration(
      color: tone.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: tone.withValues(alpha: 0.25)),
    );
  }

  /// Monochrome Black & White folder tile used cleanly in Library grids.
  static BoxDecoration monochromeFolderTile({bool selected = false}) {
    final isLight = ThemeData.estimateBrightnessForColor(AppTheme.background) == Brightness.light;
    final fill = selected
        ? (isLight ? const Color(0xFFE4E4E7) : const Color(0xFF27272A))
        : AppTheme.surface;
    final stroke = selected
        ? AppTheme.textPrimary
        : (isLight ? const Color(0xFFD4D4D8) : const Color(0xFF27272A));
    return BoxDecoration(
      color: fill,
      borderRadius: AppRadius.mdAll,
      border: Border.all(color: stroke, width: selected ? 1.5 : 1),
    );
  }
}
