import 'package:flutter/material.dart';

/// Centralized spacing scale used across all screens, sheets, and cards.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  static const EdgeInsets screenPadding = EdgeInsets.fromLTRB(md, sm, md, xxl);
  static const EdgeInsets sheetPadding = EdgeInsets.fromLTRB(lg, md, lg, xl);
  static const EdgeInsets cardPadding = EdgeInsets.all(md);
  static const EdgeInsets compactCardPadding = EdgeInsets.all(sm);
}

/// Centralized corner-radius scale.
abstract final class AppRadius {
  static const double xs = 6;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
  static const double pill = 999;

  static BorderRadius get smAll => BorderRadius.circular(sm);
  static BorderRadius get mdAll => BorderRadius.circular(md);
  static BorderRadius get lgAll => BorderRadius.circular(lg);
  static BorderRadius get xlAll => BorderRadius.circular(xl);
  static BorderRadius get sheetTop => const BorderRadius.vertical(top: Radius.circular(xl));
  static BorderRadius get pillAll => BorderRadius.circular(pill);
}

/// Centralized typography helpers matching Obsidian & Zinc design rules.
abstract final class AppTextStyles {
  static TextStyle sheetTitle(Color color) => TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: -0.2,
      );

  static TextStyle sectionTitle(Color color) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: -0.1,
      );

  static TextStyle sectionLabel(Color color) => TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: 0.7,
      );

  static TextStyle body(Color color) => TextStyle(
        fontSize: 13.5,
        height: 1.4,
        color: color,
      );

  static TextStyle caption(Color color) => TextStyle(
        fontSize: 12,
        height: 1.35,
        color: color,
      );
}
