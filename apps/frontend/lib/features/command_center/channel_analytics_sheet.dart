import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ai/ai_inference_router.dart';
import '../../core/ai/ai_provider_registry.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/util/json.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/universal_skeleton.dart';
import '../../data/models/vault_item.dart';
import '../library/vault_provider.dart';
import '../projects/project_provider.dart';
import '../studio/teleprompter_setup_sheet.dart';
import 'cc_widgets.dart';
import 'insights_sections.dart';

final channelOverviewSheetProvider = FutureProvider.autoDispose
    .family<Json, ({String platform, String projectId})>(
  (ref, k) => ref.watch(socialApiProvider).platformOverview(k.platform, k.projectId),
);

/// Opens the unified scrollable per-channel Analytics bottom sheet.
Future<void> showChannelAnalyticsSheet(
  BuildContext context, {
  required String platform,
  required String projectId,
  required String projectName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ChannelAnalyticsSheet(
      platform: platform,
      projectId: projectId,
      projectName: projectName,
    ),
  );
}

/// Opens the scrollable 10-handle Competitor Analyzer bottom sheet for a channel.
Future<void> showCompetitorAnalyzerSheet(
  BuildContext context, {
  required String platform,
  required String projectId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CompetitorAnalyzerSheet(
      platform: platform,
      projectId: projectId,
    ),
  );
}

class _ChannelAnalyticsSheet extends ConsumerWidget {
  const _ChannelAnalyticsSheet({
    required this.platform,
    required this.projectId,
    required this.projectName,
  });

  final String platform;
  final String projectId;
  final String projectName;

  static IconData _iconFor(String platform) =>
      commandPlatforms.where((p) => p.id == platform).firstOrNull?.icon ?? Icons.public_rounded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (platform: platform, projectId: projectId);
    final overview = ref.watch(channelOverviewSheetProvider(key));
    final label = platformLabel(platform);

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollCtl) => Container(
        decoration: AppDecorations.sheet(),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.sm, AppSpacing.xs),
              child: Column(
                children: [
                  const AppSheetGrabHandle(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(_iconFor(platform), color: AppTheme.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          style: AppTextStyles.sheetTitle(AppTheme.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      AppInfoButton(topicId: 'platform_rewards_$platform'),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: AppTheme.textMuted),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(color: AppTheme.border, height: 1),
            Expanded(
              child: overview.when(
                loading: () => ListView(
                  controller: scrollCtl,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: const [UniversalSkeleton(type: SkeletonType.metrics, itemCount: 4)],
                ),
                error: (e, _) => ListView(
                  controller: scrollCtl,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: [
                    ErrorView(
                      error: e,
                      compact: true,
                      onRetry: () => ref.invalidate(channelOverviewSheetProvider(key)),
                    ),
                  ],
                ),
                data: (o) => _buildBody(context, ref, scrollCtl, o, key),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    ScrollController scrollCtl,
    Json o,
    ({String platform, String projectId}) key,
  ) {
    final label = platformLabel(platform);
    final accounts = jList(o['accounts'], (m) => m);

    // Clean minimal empty state when not connected
    if (accounts.isEmpty) {
      return ListView(
        controller: scrollCtl,
        padding: AppSpacing.sheetPadding,
        children: [
          const SizedBox(height: 16),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(_iconFor(platform), size: 32, color: AppTheme.textMuted),
                const SizedBox(height: 12),
                Text(
                  'No $label account connected',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.sectionTitle(AppTheme.textPrimary),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.push('/projects/$projectId/accounts');
                  },
                  child: Text('Connect $label'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final pipeline = jMap(o['pipeline']);
    final queue = jList(o['queue'], (m) => m);
    final inbox = jMap(o['inbox']);
    final buckets = jMap(inbox['bucketCounts']);
    final priority = jList(inbox['priority'], (m) => m);
    final metrics = jList(o['metrics'], (m) => m);
    final avg = jInt(o['queueCraftScoreAvg']);

    return ListView(
      controller: scrollCtl,
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.xxl),
      children: [
        // Top CTA: Analyze Competitors
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          ),
          icon: const Icon(Icons.query_stats_rounded, size: 19),
          label: const Text('Analyze Competitors', style: TextStyle(fontWeight: FontWeight.w700)),
          onPressed: () => showCompetitorAnalyzerSheet(
            context,
            platform: platform,
            projectId: projectId,
          ),
        ),
        const SizedBox(height: 12),

        // Connected Account Identity & Account Numbers
        for (final a in accounts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SectionCard(
              padding: const EdgeInsets.all(12),
              borderColor: jBool(a['reauthRequired']) ? AppTheme.warning : null,
              onTap: jBool(a['reauthRequired'])
                  ? () {
                      Navigator.of(context).pop();
                      context.push('/projects/$projectId/accounts');
                    }
                  : null,
              child: Row(
                children: [
                  Icon(Icons.account_circle_outlined, color: AppTheme.textSecondary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          jStrOr(a['accountName'], jStrOr(a['username'], label)),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (jStr(a['username']) case final u? when u.isNotEmpty)
                          Text('@$u', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  StatusChip(
                    label: jBool(a['reauthRequired']) ? 'Reconnect' : 'Connected',
                    color: jBool(a['reauthRequired']) ? AppTheme.warning : AppTheme.success,
                  ),
                ],
              ),
            ),
          ),

        for (final m in metrics) _ChannelMetricTile(metric: m),

        // Published & Scheduled (Failed removed)
        const SectionHeader('Publishing (30 days)'),
        Row(
          children: [
            Expanded(
              child: StatTile(label: 'Published', value: '${jInt(pipeline['published30d']) ?? 0}'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(label: 'Scheduled', value: '${jInt(pipeline['scheduledUpcoming']) ?? 0}'),
            ),
          ],
        ),

        // Top Posts / Post Ranks
        OwnPostsSection(
          platform: platform,
          projectId: projectId,
          ownPosts: jMap(o['ownPosts']),
          connected: true,
          onRefreshed: () => ref.invalidate(channelOverviewSheetProvider(key)),
        ),

        // Waiting to Go Out
        SectionHeader(
          'Waiting to go out',
          trailing: avg == null ? null : ScoreBadge(score: avg, label: 'avg craft'),
        ),
        if (queue.isEmpty)
          SectionCard(
            child: Text(
              'Nothing queued for $label.',
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
          )
        else
          for (final q in queue) _SheetQueueTile(post: q),

        // Inbox Triage
        SectionHeader(
          'Inbox triage',
          trailing: (jInt(inbox['unread']) ?? 0) > 0
              ? StatusChip(label: '${jInt(inbox['unread'])} unread', color: AppTheme.accent)
              : null,
        ),
        if ((jInt(inbox['sampled']) ?? 0) == 0)
          SectionCard(
            child: Text(
              'No messages in $label inbox yet.',
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final b in const [
                ('LEAD', 'Leads'),
                ('KEYWORD', 'Keyword'),
                ('QUESTION', 'Questions'),
                ('SUPPORT', 'Support'),
              ])
                StatTile(
                  label: b.$2,
                  value: '${jInt(buckets[b.$1]) ?? 0}',
                  color: b.$1 == 'LEAD' && (jInt(buckets[b.$1]) ?? 0) > 0 ? AppTheme.success : null,
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final c in priority)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SectionCard(
                padding: const EdgeInsets.all(12),
                onTap: () => context.push('/inbox/${jStrOr(c['conversationId'], '')}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusChip(
                          label: jStrOr(c['bucket'], ''),
                          color: jStr(c['bucket']) == 'LEAD' ? AppTheme.success : AppTheme.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            jStrOr(c['author'], ''),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                        Text(
                          timeAgo(jDate(c['lastMessageAt'])),
                          style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      jStrOr(c['text'], ''),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => showReplyDrafts(
                          context,
                          platform: platform,
                          projectId: projectId,
                          conversationId: jStrOr(c['conversationId'], ''),
                          author: jStrOr(c['author'], ''),
                          message: jStrOr(c['text'], ''),
                        ),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                        label: const Text('Draft reply'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _ChannelMetricTile extends StatelessWidget {
  const _ChannelMetricTile({required this.metric});
  final Json metric;

  @override
  Widget build(BuildContext context) {
    final source = jStrOr(metric['source'], 'unavailable');
    final unavailable = jMap(metric['unavailable']);
    final tiles = [
      for (final f in const [
        ('followersCount', 'Followers'),
        ('reach', 'Reach'),
        ('views', 'Views'),
        ('impressions', 'Impressions'),
        ('engagements', 'Engagements'),
      ])
        if (jInt(metric[f.$1]) case final v?) StatTile(label: f.$2, value: '$v'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SectionCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Account metrics', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ),
                Text(
                  source == 'live' ? 'Live' : source == 'stored' ? 'Saved' : 'Unavailable',
                  style: TextStyle(
                    fontSize: 11,
                    color: source == 'live' ? AppTheme.success : AppTheme.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (tiles.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: tiles),
            if (tiles.isEmpty || source == 'unavailable')
              Text(
                jStr(unavailable['message']) ?? 'Metrics unavailable.',
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
          ],
        ),
      ),
    );
  }
}

class _SheetQueueTile extends StatelessWidget {
  const _SheetQueueTile({required this.post});
  final Json post;

  @override
  Widget build(BuildContext context) {
    final score = jInt(post['craftScore']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SectionCard(
        padding: const EdgeInsets.all(12),
        onTap: () => context.push('/posts/${jStrOr(post['postId'], '')}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    jStrOr(post['title'], 'Untitled'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (score != null) ScoreBadge(score: score),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              [
                jStrOr(post['status'], ''),
                if (jDate(post['scheduledFor']) case final d?) fmtDateTime(d),
              ].where((s) => s.isNotEmpty).join(' · '),
              style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompetitorAnalyzerSheet extends ConsumerStatefulWidget {
  const _CompetitorAnalyzerSheet({required this.platform, required this.projectId});
  final String platform;
  final String projectId;

  @override
  ConsumerState<_CompetitorAnalyzerSheet> createState() => _CompetitorAnalyzerSheetState();
}

class _CompetitorAnalyzerSheetState extends ConsumerState<_CompetitorAnalyzerSheet> {
  final _handleCtl = TextEditingController();
  bool _loading = true;
  bool _analyzing = false;
  Object? _error;
  List<String> _handles = [];
  Json? _analysis;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _handleCtl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(socialApiProvider).radar(widget.platform, widget.projectId);
      final handles = jStrList(r['handles']);
      if (mounted) {
        setState(() {
          _handles = handles;
          _loading = false;
        });
      }
      if (handles.isNotEmpty) {
        await _runAnalysis();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  Future<void> _updateHandles(List<String> next) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(socialApiProvider).setRadarHandles(widget.platform, widget.projectId, next);
      _handleCtl.clear();
      final savedHandles = jStrList(res['handles']);
      if (mounted) {
        setState(() {
          _handles = savedHandles;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  Future<void> _addHandle() async {
    final clean = _handleCtl.text.trim().replaceAll('@', '');
    if (clean.isEmpty) return;
    if (_handles.length >= 10) {
      showError(context, 'Maximum 10 competitor handles per channel.');
      return;
    }
    if (_handles.contains(clean.toLowerCase())) {
      _handleCtl.clear();
      return;
    }
    await _updateHandles([..._handles, clean]);
  }

  Future<void> _runAnalysis() async {
    if (_handles.isEmpty) {
      showError(context, 'Add at least 1 competitor handle first.');
      return;
    }
    setState(() {
      _analyzing = true;
      _error = null;
    });
    try {
      final router = ref.read(aiInferenceRouterProvider);
      if (router.shouldUseDirectLocalOrByok) {
        final localData = await _analyzeWithAiRouter();
        if (mounted) setState(() => _analysis = localData);
        return;
      }

      try {
        final res = await ref.read(socialApiProvider).analyzeRadarIdeas(widget.platform, widget.projectId);
        if (mounted) setState(() => _analysis = res);
      } catch (e) {
        final aiSettings = ref.read(aiSettingsRepositoryProvider).state;
        if (aiSettings.routingMode != AiRoutingMode.cloudOnly &&
            (aiSettings.isByokConnected || ref.read(localModelManagerProvider).state.hasUsableLocalModel)) {
          final fallbackData = await _analyzeWithAiRouter();
          if (mounted) setState(() => _analysis = fallbackData);
        } else {
          rethrow;
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<Json> _analyzeWithAiRouter() async {
    Json? scan;
    try {
      final radarData = await ref.read(socialApiProvider).radar(widget.platform, widget.projectId);
      scan = radarData['scan'] is Map ? jMap(radarData['scan']) : null;
    } catch (_) {}

    final topPosts = jList(scan?['top'], (m) => m).take(6).toList();
    final views = [for (final p in topPosts) if (jInt(p['views']) case final v?) v];
    final likes = [for (final p in topPosts) if (jInt(p['likes']) case final v?) v];
    final comments = [for (final p in topPosts) if (jInt(p['comments']) case final v?) v];
    int? avg(List<int> list) => list.isEmpty ? null : (list.reduce((a, b) => a + b) / list.length).round();

    final benchmarks = <String, dynamic>{
      'handlesCount': _handles.length,
      'scannedPostsCount': topPosts.length,
      'avgViews': avg(views),
      'avgLikes': avg(likes),
      'avgComments': avg(comments),
      'dataSource': topPosts.isNotEmpty ? 'scanned_competitors' : 'handles_configured',
    };

    final project = ref.read(activeProjectProvider).valueOrNull;
    final evidence = topPosts.isNotEmpty
        ? topPosts
            .map((p) => '- @${p['account']} (${p['outlierMultiple']}x): ${p['hook']}')
            .join('\n')
        : 'Watched competitor accounts: ${_handles.map((h) => '@$h').join(', ')}';

    final prompt = '''
Generate 3 top viral content ideas and complete ready-to-shoot scripts for ${platformLabel(widget.platform)}.
Brand: ${project?.name ?? 'Creator Studio'}
Competitors:
$evidence

Return ONLY JSON:
{"ideas":[{"title":"...","hook":"...","script":"full spoken teleprompter script","cta":"...","expectedViews":${benchmarks['avgViews'] ?? 'null'},"expectedEngagementRate":"","whyItBeatsCompetitors":"..."}]}
''';

    final res = await ref.read(aiInferenceRouterProvider).complete(
          systemPrompt: 'You are a viral content strategist returning concise JSON.',
          userPrompt: prompt,
          expectJson: true,
          maxOutputTokens: 1200,
        );
    final decoded = AiInferenceRouter.decodeJsonObject(res.text);
    final rawIdeas = decoded['ideas'] is List ? decoded['ideas'] as List : const [];
    return {
      'platform': widget.platform,
      'handles': _handles,
      'benchmarks': benchmarks,
      'ideas': rawIdeas.take(3).toList(),
      'engineLabel': res.engineLabel,
    };
  }

  @override
  Widget build(BuildContext context) {
    final label = platformLabel(widget.platform);
    final benchmarks = jMap(_analysis?['benchmarks']);
    final ideas = jList(_analysis?['ideas'], (m) => m);
    final avgViews = jInt(benchmarks['avgViews']);
    final avgLikes = jInt(benchmarks['avgLikes']);
    final avgComments = jInt(benchmarks['avgComments']);
    final scannedCount = jInt(benchmarks['scannedPostsCount']) ?? 0;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (ctx, scrollCtl) => Container(
        decoration: AppDecorations.sheet(),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.xs,
              ),
              child: Column(
                children: [
                  const AppSheetGrabHandle(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.query_stats_rounded, color: AppTheme.primary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Competitor Analyzer · $label',
                          style: AppTextStyles.sheetTitle(AppTheme.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const AppInfoButton(topicId: 'competitor_analyzer'),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: AppTheme.textMuted),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(color: AppTheme.border, height: 1),
            Expanded(
              child: ListView(
                controller: scrollCtl,
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xxl,
                ),
                children: [
                  // Handle entry (max 10)
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Competitor Handles (${_handles.length}/10)',
                                style: AppTextStyles.sectionTitle(AppTheme.textPrimary),
                              ),
                            ),
                          ],
                        ),
                        if (_handles.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final h in _handles)
                                InputChip(
                                  label: Text('@$h'),
                                  onDeleted: (_loading || _analyzing)
                                      ? null
                                      : () => _updateHandles(_handles.where((x) => x != h).toList()),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _handleCtl,
                                enabled: !_loading && !_analyzing && _handles.length < 10,
                                decoration: fieldDecoration('Add handle', hint: '@competitor'),
                                onSubmitted: (_) => _addHandle(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              onPressed: (_loading || _analyzing || _handles.length >= 10) ? null : _addHandle,
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                        if (_handles.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _analyzing ? null : _runAnalysis,
                            icon: _analyzing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Icon(Icons.auto_awesome_rounded, size: 18),
                            label: Text(_analyzing ? 'Analyzing competitors...' : 'Generate 3 Top Ideas & Scripts'),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    ErrorView(error: _error!, compact: true, onRetry: _runAnalysis),
                  ],

                  if (_loading) ...[
                    const SizedBox(height: 16),
                    const UniversalSkeleton(type: SkeletonType.activity, itemCount: 2),
                  ],

                  if (_analysis != null) ...[
                    const SizedBox(height: 12),
                    if (scannedCount > 0 || avgViews != null || avgLikes != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (scannedCount > 0)
                              AppStatPill(label: '$scannedCount posts scanned', icon: Icons.analytics_outlined),
                            if (avgViews != null)
                              AppStatPill(label: '$avgViews avg views', icon: Icons.visibility_outlined, color: AppTheme.primary),
                            if (avgLikes != null)
                              AppStatPill(label: '$avgLikes avg likes', icon: Icons.favorite_border_rounded, color: AppTheme.success),
                            if (avgComments != null)
                              AppStatPill(label: '$avgComments avg comments', icon: Icons.chat_bubble_outline_rounded, color: AppTheme.accent),
                          ],
                        ),
                      ),

                    const SectionHeader('Top 3 Scripts to Beat Competitors'),
                    for (var i = 0; i < ideas.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _CompetitorIdeaCard(
                          index: i + 1,
                          idea: ideas[i],
                          projectId: widget.projectId,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompetitorIdeaCard extends ConsumerWidget {
  const _CompetitorIdeaCard({
    required this.index,
    required this.idea,
    required this.projectId,
  });

  final int index;
  final Json idea;
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = jStrOr(idea['title'], 'Viral Idea $index');
    final hook = jStrOr(idea['hook'], '');
    final script = jStrOr(idea['script'], '');
    final cta = jStrOr(idea['cta'], '');
    final expectedViews = jInt(idea['expectedViews']);
    final expectedEngagement = jStrOr(idea['expectedEngagementRate'], '');
    final edge = jStrOr(idea['whyItBeatsCompetitors'], '');
    final fullScript = [if (hook.isNotEmpty) hook, if (script.isNotEmpty) script, if (cta.isNotEmpty) cta].join('\n\n');

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppStatPill(label: '#$index', color: AppTheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: AppTextStyles.sectionTitle(AppTheme.textPrimary)),
              ),
            ],
          ),
          if (expectedViews != null || expectedEngagement.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (expectedViews != null)
                  AppStatPill(label: '~$expectedViews views', icon: Icons.visibility_outlined, color: AppTheme.success),
                if (expectedEngagement.isNotEmpty)
                  AppStatPill(label: '$expectedEngagement eng.', icon: Icons.trending_up_rounded, color: AppTheme.accentBlue),
              ],
            ),
          ],
          if (edge.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(edge, style: AppTextStyles.caption(AppTheme.accent)),
          ],
          if (hook.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Hook: $hook', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ],
          if (script.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: AppDecorations.card(color: AppTheme.background, radius: AppRadius.sm),
              child: Text(script, style: AppTextStyles.body(AppTheme.textSecondary)),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                  label: const Text('Save Script'),
                  onPressed: () async {
                    await ref.read(vaultItemsProvider.notifier).addItem(
                          name: title,
                          type: VaultItemType.note,
                          noteCategory: VaultNoteCategory.script,
                          noteContent: fullScript,
                          tags: const ['competitor-script'],
                        );
                    if (context.mounted) showSuccess(context, 'Saved to Library');
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.videocam_rounded, size: 16),
                  label: const Text('Teleprompter'),
                  onPressed: () {
                    showTeleprompterSetupSheet(
                      context,
                      projectId: projectId,
                      prefillHook: hook.isNotEmpty ? hook : title,
                      prefillScript: fullScript,
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
