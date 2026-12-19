import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'app_decorations.dart';
import 'app_theme.dart';
import 'app_tokens.dart';

/// Compact inline info button (`i`) placed alongside section headers.
/// Deep-links directly to `/more-info?topic=<topicId>` for full documentation.
class AppInfoButton extends StatelessWidget {
  const AppInfoButton({
    super.key,
    required this.topicId,
    this.tooltip = 'More info',
    this.size = 17,
  });

  final String topicId;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        borderRadius: AppRadius.pillAll,
        onTap: () => context.push('/more-info?topic=${Uri.encodeComponent(topicId)}'),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            Icons.info_outline_rounded,
            size: size,
            color: AppTheme.textMuted,
          ),
        ),
      ),
    );
  }
}

/// Consistent section header with optional inline [AppInfoButton] and trailing action widget.
class AppSectionTitleBar extends StatelessWidget {
  const AppSectionTitleBar({
    super.key,
    required this.title,
    this.infoTopicId,
    this.trailing,
    this.uppercase = true,
  });

  final String title;
  final String? infoTopicId;
  final Widget? trailing;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Flexible(
            child: Text(
              uppercase ? title.toUpperCase() : title,
              style: uppercase
                  ? AppTextStyles.sectionLabel(AppTheme.textMuted)
                  : AppTextStyles.sectionTitle(AppTheme.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (infoTopicId != null) ...[
            const SizedBox(width: 4),
            AppInfoButton(topicId: infoTopicId!),
          ],
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

/// Centered drag pill shown at the top of custom sheets.
class AppSheetGrabHandle extends StatelessWidget {
  const AppSheetGrabHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: AppTheme.border,
          borderRadius: AppRadius.pillAll,
        ),
      ),
    );
  }
}

/// Concise compact metric/status badge pill.
class AppStatPill extends StatelessWidget {
  const AppStatPill({
    super.key,
    required this.label,
    this.icon,
    this.color,
  });

  final String label;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? AppTheme.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: AppDecorations.pill(
        color: color != null ? tone.withValues(alpha: 0.12) : AppTheme.surface,
        borderColor: color != null ? tone.withValues(alpha: 0.35) : AppTheme.border,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: tone),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tone),
          ),
        ],
      ),
    );
  }
}
