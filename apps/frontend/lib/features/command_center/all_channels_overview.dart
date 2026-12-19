import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/util/json.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/universal_skeleton.dart';
import '../../data/models/platform.dart';
import '../../data/models/project.dart';
import '../workspace/analytics_tab.dart';
import 'cc_widgets.dart';
import 'channel_analytics_sheet.dart';

/// Unified All-Channels Overview & Intelligence Dashboard.
/// Consolidates macro workspace analytics, monthly script quotas, 24-hour AI agent intelligence,
/// cross-channel pipeline health, and direct operational shortcuts into a single cockpit.
class AllChannelsOverview extends ConsumerStatefulWidget {
  const AllChannelsOverview({
    super.key,
    required this.project,
    required this.onSelectPlatform,
  });

  final Project project;
  final ValueChanged<String> onSelectPlatform;

  @override
  ConsumerState<AllChannelsOverview> createState() => _AllChannelsOverviewState();
}

class _AllChannelsOverviewState extends ConsumerState<AllChannelsOverview> {
  String _range = '30d';

  Future<void> _handleRefresh() async {
    HapticFeedback.lightImpact();
    final key = (widget.project.id, _range);
    ref.invalidate(projectAnalyticsProvider(key));
    try {
      await ref.read(projectAnalyticsProvider(key).future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final key = (widget.project.id, _range);
    final data = ref.watch(projectAnalyticsProvider(key));
    final m = widget.project.metrics;
    final accounts = widget.project.socialAccounts;
    final attentionAccounts = accounts.where((a) => a.needsAttention).toList();

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: ListView(
        key: const Key('cc-all-channels-list'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          // ── Header & Subtitle ─────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.project.name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Cross-Channel Intelligence & Studio Analytics',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Critical Token Attention Alert Banner ─────────────────────────
          if (attentionAccounts.isNotEmpty) ...[
            _buildAttentionBanner(context, attentionAccounts),
            const SizedBox(height: 12),
          ],

          // ── Time Range Selector ───────────────────────────────────────────
          Center(
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: '7d', label: Text('7 Days')),
                ButtonSegment(value: '30d', label: Text('30 Days')),
                ButtonSegment(value: '90d', label: Text('90 Days')),
              ],
              selected: {_range},
              onSelectionChanged: (s) => setState(() => _range = s.first),
            ),
          ),
          const SizedBox(height: 16),

          if (!data.hasValue && data.isLoading) ...[
            const Padding(
              padding: EdgeInsets.all(16),
              child: UniversalSkeleton(type: SkeletonType.metrics, itemCount: 6),
            ),
          ] else if (!data.hasValue && data.hasError) ...[
            ErrorView(
              error: data.error!,
              compact: true,
              onRetry: _handleRefresh,
            ),
          ] else ...[
            Builder(
              builder: (context) {
                final j = data.valueOrNull ?? const {};
                final a = jMap(j['analytics'] ?? j['data'] ?? j);
                final postsPublished = (a['postsPublished'] as num?)?.toInt() ?? 0;
                final postsCreated = (a['postsCreated'] as num?)?.toInt() ?? 0;
                final postsScheduledInRange = (a['postsScheduledInRange'] as num?)?.toInt() ?? 0;
                final postsScheduledUpcoming = (a['postsScheduledUpcoming'] as num?)?.toInt() ?? 0;
                final postsAwaitingApproval = (a['postsAwaitingApproval'] as num?)?.toInt() ?? 0;
                final engagementActiveRules = (a['engagementActiveRules'] as num?)?.toInt() ?? 0;
                final engagementInteractionsInRange = (a['engagementInteractionsInRange'] as num?)?.toInt() ?? 0;

                // Approval stats
                final sessionsSent = (a['reviewSessionsSent'] as num?)?.toInt() ?? 0;
                final sessionsApproved = (a['reviewSessionsApproved'] as num?)?.toInt() ?? 0;
                final sessionsPending = (a['reviewSessionsPending'] as num?)?.toInt() ?? 0;
                final sessionsRevisions = (a['reviewSessionsRevisionsRequested'] as num?)?.toInt() ?? 0;
                final avgHours = (a['approvalTurnaroundHoursAvg'] as num?)?.toDouble();
                final medianHours = (a['approvalTurnaroundHoursMedian'] as num?)?.toDouble();

                // Inbox / Leads
                final conversations = (a['inboxConversations'] as num?)?.toInt() ?? 0;
                final unread = (a['inboxUnread'] as num?)?.toInt() ?? 0;
                final convertedLeads = (a['inboxConvertedToLeads'] as num?)?.toInt() ?? 0;

                // Milestones & Viral Recognition
                final milestones = (a['milestones'] as List?) ?? const [];
                final topPostViews = (a['topPostViews'] as num?)?.toInt() ?? 0;
                final topPostTitle = (a['topPostTitle'] as String?) ?? '';

                // Platform distribution
                final platforms = <SocialPlatform, int>{};
                for (final p in SocialPlatform.values) {
                  final count = (a['published_${p.id}'] as num?)?.toInt() ?? 0;
                  if (count > 0) platforms[p] = count;
                }

                // Monthly script quotas (Target standard: 30 scripts/posts per month)
                const monthlyTarget = 30;
                final scriptsDone = postsCreated;
                final scriptsLeft = max(0, monthlyTarget - scriptsDone);
                final progress = (scriptsDone / monthlyTarget).clamp(0.0, 1.0);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── SECTION 0: Creator Milestone & Algorithmic Momentum ──
                    _buildCreatorMilestoneCard(
                      context,
                      milestones: milestones,
                      topPostViews: topPostViews,
                      topPostTitle: topPostTitle,
                    ),
                    const SizedBox(height: 12),

                    // ── SECTION 1: Monthly Capacity & Scripts Quota Strip ───
                    _buildMonthlyCapacityCard(
                      scriptsDone: scriptsDone,
                      scriptsLeft: scriptsLeft,
                      target: monthlyTarget,
                      progress: progress,
                      scheduledUpcoming: postsScheduledUpcoming,
                      publishedTotal: postsPublished,
                    ),
                    const SizedBox(height: 12),

                    // ── SECTION 2: Quick Operations Bar ─────────────────────
                    _buildQuickOperationsBar(context),
                    const SizedBox(height: 16),

                  // ── Spotlight: Pending Approvals Warning ────────────────
                  if (postsAwaitingApproval > 0) ...[
                    _buildPendingReviewSpotlight(context, postsAwaitingApproval),
                    const SizedBox(height: 16),
                  ],

                  // ── SECTION 3: Cross-Channel Pipeline KPIs ──────────────
                  AppSectionTitleBar(title: 'Publishing Pipeline ($_range)', infoTopicId: 'agent_24h'),
                  Row(
                    children: [
                      Expanded(
                        child: _kpiCard(
                          'Published',
                          '$postsPublished',
                          Icons.rocket_launch_rounded,
                          AppTheme.success,
                          subtitle: '$postsCreated created',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _kpiCard(
                          'Scheduled',
                          '$postsScheduledInRange',
                          Icons.calendar_today_rounded,
                          AppTheme.accentBlue,
                          subtitle: '$postsScheduledUpcoming queued',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _kpiCard(
                          'Drafts',
                          '$postsCreated',
                          Icons.edit_note_rounded,
                          AppTheme.accent,
                          subtitle: '$scriptsLeft left',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ── SECTION 4: Publishing by Channel ────────────────────
                  AppSectionTitleBar(
                    title: 'Publishing by Channel',
                    infoTopicId: 'competitor_analyzer',
                    trailing: Text(
                      'Tap channel',
                      style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    ),
                  ),
                  _buildChannelDistributionCard(
                    platforms: platforms,
                    totalPublished: postsPublished,
                    accounts: accounts,
                  ),
                  const SizedBox(height: 16),

                  // ── SECTION 6: Client Review Velocity ───────────────────
                  SectionHeader('Client Review Velocity'),
                  SectionCard(
                    child: Column(
                      children: [
                        _metricRow('Review Sessions Sent', '$sessionsSent'),
                        const Divider(height: 16),
                        _metricRow('Sessions Approved', '$sessionsApproved'),
                        if (sessionsPending > 0) ...[
                          const Divider(height: 16),
                          _metricRow('Pending Review', '$sessionsPending', highlightColor: AppTheme.warning),
                        ],
                        if (sessionsRevisions > 0) ...[
                          const Divider(height: 16),
                          _metricRow('Revisions Requested', '$sessionsRevisions', highlightColor: AppTheme.error),
                        ],
                        const Divider(height: 16),
                        _metricRow(
                          'Average Turnaround',
                          avgHours != null ? '${avgHours.toStringAsFixed(1)} hours' : 'N/A',
                        ),
                        if (medianHours != null) ...[
                          const Divider(height: 16),
                          _metricRow('Median Turnaround', '${medianHours.toStringAsFixed(1)} hours'),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── SECTION 7: Social CRM & Inbound Leads ───────────────
                  SectionHeader('Inquiries & Community Automation'),
                  SectionCard(
                    child: Column(
                      children: [
                        _metricRow('Total Conversations', '$conversations'),
                        const Divider(height: 16),
                        _metricRow(
                          'Unread Inbound Messages',
                          '$unread',
                          highlightColor: unread > 0 ? AppTheme.warning : null,
                        ),
                        const Divider(height: 16),
                        _metricRow(
                          'Converted to CRM Leads',
                          '$convertedLeads',
                          highlightColor: convertedLeads > 0 ? AppTheme.success : null,
                        ),
                        if (engagementActiveRules > 0) ...[
                          const Divider(height: 16),
                          _metricRow('Active AI Engagement Rules', '$engagementActiveRules'),
                        ],
                        if (engagementInteractionsInRange > 0) ...[
                          const Divider(height: 16),
                          _metricRow('AI Assisted Interactions', '$engagementInteractionsInRange', highlightColor: AppTheme.primary),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: 16),

          // ── SECTION 8: All-Time Project Summary ─────────────────
          SectionHeader('All-Time Project Summary'),
          SectionCard(
            child: Column(
              children: [
                _metricRow('Total posts', '${m.totalPosts}'),
                const Divider(height: 16),
                _metricRow('Published posts', '${m.publishedPosts}'),
                const Divider(height: 16),
                _metricRow('Scheduled posts', '${m.scheduledPosts}'),
                const Divider(height: 16),
                _metricRow('Pending approvals', '${m.pendingApprovals}'),
                const Divider(height: 16),
                _metricRow('Outstanding tasks', '${m.outstandingTasks}'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Critical Token Attention Alert Banner ──────────────────────────────────
  Widget _buildAttentionBanner(BuildContext context, List<dynamic> accounts) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppTheme.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${accounts.length} Channel Token(s) Need Reauthorization',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.warning),
                ),
                const SizedBox(height: 2),
                Text(
                  'Refresh tokens to prevent automated posting disruptions.',
                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => context.push('/projects/${widget.project.id}/accounts'),
            child: Text('Reconnect', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.warning)),
          ),
        ],
      ),
    );
  }

  // ── Quick Operations Bar ──────────────────────────────────────────────────
  Widget _buildQuickOperationsBar(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _actionButton(
            context,
            icon: Icons.add_circle_outline_rounded,
            label: 'New Post',
            onTap: () => context.push('/posts/new'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _actionButton(
            context,
            icon: Icons.calendar_month_rounded,
            label: 'Calendar',
            onTap: () => context.push('/projects/${widget.project.id}/calendar'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _actionButton(
            context,
            icon: Icons.forum_rounded,
            label: 'Inbox',
            onTap: () => context.push('/inbox'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _actionButton(
            context,
            icon: Icons.hub_rounded,
            label: 'Channels',
            onTap: () => context.push('/projects/${widget.project.id}/accounts'),
          ),
        ),
      ],
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: AppTheme.primary),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── Pending Review Spotlight ──────────────────────────────────────────────
  Widget _buildPendingReviewSpotlight(BuildContext context, int count) {
    return SectionCard(
      padding: const EdgeInsets.all(12),
      borderColor: AppTheme.warning.withValues(alpha: 0.5),
      onTap: () => context.push('/projects/${widget.project.id}/content'),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.rate_review_outlined, color: AppTheme.warning, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count post(s) awaiting approval',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  'Client review required before posts can enter the publishing queue.',
                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.textMuted),
        ],
      ),
    );
  }

  // ── Monthly Capacity Card ─────────────────────────────────────────────────
  Widget _buildMonthlyCapacityCard({
    required int scriptsDone,
    required int scriptsLeft,
    required int target,
    required double progress,
    required int scheduledUpcoming,
    required int publishedTotal,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.auto_stories_rounded, color: AppTheme.accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Monthly Content & Script Capacity',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$scriptsLeft scripts remaining for this month\'s target',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scriptsLeft == 0 ? AppTheme.success.withValues(alpha: 0.15) : AppTheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$scriptsDone / $target Target',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scriptsLeft == 0 ? AppTheme.success : AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: AppTheme.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(
                progress >= 1.0 ? AppTheme.success : AppTheme.primary,
              ),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '${(progress * 100).toInt()}% goal achieved',
                style: TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
              ),
              Text(
                '$scheduledUpcoming ready in queue · $publishedTotal live',
                style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Channel Distribution Card ─────────────────────────────────────────────
  Widget _buildChannelDistributionCard({
    required Map<SocialPlatform, int> platforms,
    required int totalPublished,
    required List<dynamic> accounts,
  }) {
    const supportedChannelIds = {'instagram', 'linkedin', 'youtube', 'facebook'};
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in commandPlatforms.where((cp) => supportedChannelIds.contains(cp.id))) ...[
            Builder(builder: (context) {
              final sp = SocialPlatform.values.where((s) => s.id == p.id).firstOrNull;
              final count = sp != null ? (platforms[sp] ?? 0) : 0;
              final percent = totalPublished > 0 ? (count / totalPublished) : 0.0;
              final isConnected = accounts.any((a) => (a.platform.id ?? '') == p.id);

              return InkWell(
                borderRadius: AppRadius.smAll,
                onTap: () => showChannelAnalyticsSheet(
                  context,
                  platform: p.id,
                  projectId: widget.project.id,
                  projectName: widget.project.name,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(p.icon, size: 18, color: AppTheme.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.label,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  isConnected ? 'Connected' : 'Not linked',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isConnected ? AppTheme.success : AppTheme.textMuted,
                                    fontWeight: isConnected ? FontWeight.w600 : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '$count posts',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.chevron_right_rounded, size: 16, color: AppTheme.textMuted),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: percent,
                          backgroundColor: AppTheme.surfaceElevated,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            sp?.color ?? AppTheme.primary,
                          ),
                          minHeight: 6,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color, {String? subtitle}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.5),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 10, color: AppTheme.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCreatorMilestoneCard(
    BuildContext context, {
    required List milestones,
    required int topPostViews,
    required String topPostTitle,
  }) {
    // If a post has crossed a milestone, celebrate it!
    final hasAchievedMilestone = milestones.isNotEmpty || topPostViews >= 10000;
    final latestMilestone = milestones.isNotEmpty ? (milestones.first as Map) : null;
    final milestoneLabel = latestMilestone != null
        ? (latestMilestone['label'] as String? ?? '10K Views Club')
        : (topPostViews >= 100000
            ? '100K Views Supernova'
            : (topPostViews >= 50000
                ? '50K Views Viral Wave'
                : (topPostViews >= 20000
                    ? '20K Views Milestone'
                    : '10K Views Milestone')));

    // Next milestone goal calculation
    final nextTarget = topPostViews >= 100000
        ? 250000
        : (topPostViews >= 50000
            ? 100000
            : (topPostViews >= 20000
                ? 50000
                : (topPostViews >= 10000
                    ? 20000
                    : 10000)));

    final targetProgress = (topPostViews / nextTarget).clamp(0.0, 1.0);
    final targetPercent = (targetProgress * 100).toInt();

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: hasAchievedMilestone
              ? [
                  const Color(0xFFE5A93C).withValues(alpha: 0.18),
                  AppTheme.accent.withValues(alpha: 0.08),
                  AppTheme.surface,
                ]
              : [
                  AppTheme.surfaceElevated,
                  AppTheme.surface,
                ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasAchievedMilestone
              ? const Color(0xFFE5A93C).withValues(alpha: 0.4)
              : AppTheme.border,
          width: hasAchievedMilestone ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: hasAchievedMilestone
                      ? const Color(0xFFE5A93C).withValues(alpha: 0.2)
                      : AppTheme.accent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  hasAchievedMilestone ? Icons.workspace_premium_rounded : Icons.trending_up_rounded,
                  color: hasAchievedMilestone ? const Color(0xFFE5A93C) : AppTheme.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            hasAchievedMilestone ? '🎉 $milestoneLabel!' : '🚀 Creator Viral Goal',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: hasAchievedMilestone ? const Color(0xFFE5A93C) : AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.success.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            hasAchievedMilestone ? 'RISING' : 'TRACKING',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.success),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      topPostTitle.isNotEmpty
                          ? 'Asset: "$topPostTitle"'
                          : 'Next Milestone: ${nextTarget >= 1000 ? '${nextTarget ~/ 1000}K' : nextTarget} Views Target',
                      style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (topPostViews > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${topPostViews >= 1000 ? '${(topPostViews / 1000).toStringAsFixed(1)}K' : topPostViews} views',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Progress to next milestone
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Next Milestone: ${nextTarget >= 1000 ? '${nextTarget ~/ 1000}K' : nextTarget} Views',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
              Text(
                '$targetPercent%',
                style: TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: targetProgress,
              minHeight: 6,
              backgroundColor: AppTheme.border,
              color: hasAchievedMilestone ? const Color(0xFFE5A93C) : AppTheme.accent,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const AppInfoButton(topicId: 'home_overview'),
              FilledButton.tonalIcon(
                onPressed: () => context.push('/studio'),
                icon: const Icon(Icons.movie_creation_outlined, size: 14),
                label: const Text('Studio', style: TextStyle(fontSize: 11)),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricRow(String label, String value, {Color? highlightColor}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: highlightColor,
          ),
        ),
      ],
    );
  }
}
