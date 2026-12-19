import 'dart:convert';
import 'dart:math' as math;

import '../../data/models/content_calendar.dart';
import '../../data/models/project.dart';
import '../../data/models/trend_report.dart';
import 'agent_skill_packs.g.dart';
import 'ai_inference_router.dart';

/// Lightweight Dart port of `HookScorer` (`packages/domains/ai/src/content/craft/hook-scorer.ts`)
/// so local 2B-4B models can generate 3 candidate hooks and pick the strongest one.
class LocalHookScorer {
  static const _cliches = [
    'stop scrolling',
    'in today\'s fast-paced',
    'you won\'t believe',
    'game changer',
    'unlock the secret',
    'hey guys',
    'what\'s up guys',
  ];

  static int score(String hook) {
    final clean = hook.trim();
    if (clean.isEmpty) return 0;
    final lower = clean.toLowerCase();
    for (final c in _cliches) {
      if (lower.contains(c)) return 25;
    }
    final words = clean.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    var pts = 55;
    // Spoken hooks work best at 5-12 words (< 3 seconds).
    if (words.length >= 5 && words.length <= 12) {
      pts += 20;
    } else if (words.length <= 16) {
      pts += 10;
    } else {
      pts -= 10;
    }
    if (RegExp(r'\d').hasMatch(clean)) pts += 10;
    if (lower.contains('you') || lower.contains('your')) pts += 8;
    if (!clean.endsWith('...') && clean.length >= 18) pts += 7;
    return pts.clamp(0, 100);
  }

  static String pickBest(List<String> candidates, String fallback) {
    var best = fallback;
    var bestScore = score(fallback);
    for (final c in candidates) {
      final s = score(c);
      if (s > bestScore) {
        best = c.trim();
        bestScore = s;
      }
    }
    return best;
  }
}

class LocalScriptOutput {
  const LocalScriptOutput({
    required this.job,
    required this.engineLabel,
    this.fallbackReason,
  });

  final TrendScriptJob job;
  final String engineLabel;
  final String? fallbackReason;
}

/// Generates Trend Lab / creator scripts using the active Cloud BYOK model or
/// on-device Gemma 4 fallback when the backend is unavailable.
class LocalScriptGenerator {
  LocalScriptGenerator(this._router);

  final AiInferenceRouter _router;

  static const Map<String, Object?> _scriptSchema = {
    'type': 'object',
    'properties': {
      'headline': {'type': 'string'},
      'hookCandidates': {
        'type': 'array',
        'items': {'type': 'string'},
        'minItems': 1,
        'maxItems': 3,
      },
      'onScreenHook': {'type': 'string'},
      'scenes': {
        'type': 'array',
        'minItems': 3,
        'maxItems': 8,
        'items': {
          'type': 'object',
          'properties': {
            'purpose': {'type': 'string'},
            'spokenLine': {'type': 'string'},
            'onScreenText': {'type': 'string'},
            'shot': {'type': 'string'},
            'action': {'type': 'string'},
          },
          'required': ['purpose', 'spokenLine', 'onScreenText', 'shot', 'action'],
        },
      },
      'retentionLoop': {'type': 'string'},
      'cta': {'type': 'string'},
      'caption': {'type': 'string'},
      'hashtags': {
        'type': 'array',
        'items': {'type': 'string'},
      },
    },
    'required': [
      'headline',
      'hookCandidates',
      'onScreenHook',
      'scenes',
      'cta',
      'caption',
    ],
  };

  Future<LocalScriptOutput> generateTrendScript({
    required String projectId,
    required TrendCluster cluster,
    required TrendAngle angle,
    required List<String> platforms,
    required String format,
    required int durationSec,
    String? mood,
    String? notes,
  }) async {
    final targetWords = math.max(35, (durationSec * 2.4).round());
    final skillsBlock = AgentSkillPacks.buildPromptBlock(
      format: format == 'carousel' ? 'carousel' : 'reel',
      platforms: platforms,
      maxSkills: 5,
    );
    final systemPrompt = '''
You are an elite short-form video script director for creators.
$skillsBlock
Write punchy, human, non-generic scripts tailored to the active skills above. Never use filler phrases like "Stop scrolling", "Hey guys", or "In today's fast-paced world".
Return ONLY valid JSON matching the requested schema.
''';

    final userPrompt = '''
Create a $format script (~$durationSec seconds, ~$targetWords words total) for ${platforms.join(', ')}.
Topic: ${cluster.title}
Summary: ${cluster.summary}
Why now: ${cluster.whyNow}
Angle: ${angle.title} — ${angle.tension}
Draft hook idea: ${angle.draftHook}
Mood: ${mood ?? 'energetic'}
${notes != null && notes.trim().isNotEmpty ? 'Creator notes: ${notes.trim()}' : ''}
${cluster.audienceQuestions.isNotEmpty ? 'Audience asks: ${cluster.audienceQuestions.take(3).join(' | ')}' : ''}

Output JSON with:
- headline: short title
- hookCandidates: array of 3 distinct spoken hooks (5-12 words each, concrete, no emojis)
- onScreenHook: 3-6 word bold text overlay for second 0
- scenes: 4-6 scenes with purpose (hook|setup|value|proof|cta), spokenLine, onScreenText, shot (talking_head_close|talking_head_medium|b_roll|screen_recording|hands_demo), action
- retentionLoop: mid-video curiosity line
- cta: clear final call to action
- caption: ready-to-post social caption
- hashtags: 4-6 relevant hashtags
''';

    final routed = await _router.complete(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      jsonSchema: _scriptSchema,
      expectJson: true,
      temperature: 0.75,
      maxOutputTokens: 1500,
    );

    final json = AiInferenceRouter.decodeJsonObject(routed.text);
    final rawHooks = ((json['hookCandidates'] as List?) ?? const [])
        .map((e) => '$e'.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final bestHook = LocalHookScorer.pickBest(rawHooks, angle.draftHook);

    final rawScenes = ((json['scenes'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();

    final bodyBeats = <Map<String, dynamic>>[];
    final prodScenes = <Map<String, dynamic>>[];
    var clockSec = 0.0;

    if (rawScenes.isEmpty) {
      rawScenes.addAll([
        {
          'purpose': 'hook',
          'spokenLine': bestHook,
          'onScreenText': json['onScreenHook']?.toString() ?? cluster.title,
          'shot': 'talking_head_close',
          'action': 'Look straight at lens, deliver with energy.',
        },
        {
          'purpose': 'value',
          'spokenLine': cluster.summary,
          'onScreenText': 'Here is why it matters',
          'shot': 'talking_head_medium',
          'action': 'Cut to key point.',
        },
        {
          'purpose': 'cta',
          'spokenLine': json['cta']?.toString() ?? 'Save this for your next shoot.',
          'onScreenText': 'Save this',
          'shot': 'talking_head_close',
          'action': 'Point down to caption.',
        },
      ]);
    }

    for (var i = 0; i < rawScenes.length; i++) {
      final s = rawScenes[i];
      final spoken = (s['spokenLine']?.toString() ?? '').trim();
      final wordsCount =
          spoken.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      final dur = wordsCount > 0 ? math.max(1.5, wordsCount / 2.5) : 2.0;
      final startSec = double.parse(clockSec.toStringAsFixed(1));
      clockSec += dur;
      final endSec = double.parse(clockSec.toStringAsFixed(1));

      if (i > 0 && i < rawScenes.length - 1) {
        bodyBeats.add({
          'beat': spoken,
          'visual': s['action']?.toString() ?? 'Cutaway shot',
          'durationSec': dur.round(),
        });
      }
      prodScenes.add({
        'index': i + 1,
        'purpose': s['purpose']?.toString() ?? (i == 0 ? 'hook' : 'value'),
        'timecode': '${startSec.toStringAsFixed(1)}s–${endSec.toStringAsFixed(1)}s',
        'startSec': startSec,
        'durationSec': double.parse(dur.toStringAsFixed(1)),
        'spokenLine': spoken,
        'onScreenText': s['onScreenText']?.toString() ?? '',
        'shot': s['shot']?.toString() ?? 'talking_head_medium',
        'action': s['action']?.toString() ?? '',
        'framing': 'Vertical 9:16',
        'bRoll': '',
        'editCue': i == 0 ? 'Punch in 110%' : 'Clean jump cut',
        'audioCue': 'Voice forward',
        'delivery': mood ?? 'Confident',
      });
    }

    final pieceId = 'local_script_${DateTime.now().millisecondsSinceEpoch}';
    final hashtags = ((json['hashtags'] as List?) ?? const [])
        .map((e) => '$e'.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final captionText = (json['caption']?.toString() ?? cluster.summary).trim();
    final cta = (json['cta']?.toString() ?? 'Save this and try it today.').trim();
    final retention = (json['retentionLoop']?.toString() ?? '').trim();

    final bestHookScore = LocalHookScorer.score(bestHook);
    final briefPayload = {
      'format': format == 'carousel' ? 'carousel' : 'reel',
      'spokenHook': bestHook,
      'onScreenHook': (json['onScreenHook']?.toString() ?? cluster.title).trim(),
      'hookScore': bestHookScore,
      'script': {
        'hook': bestHook,
        'body': bodyBeats,
        'retentionLoop': retention,
        'cta': cta,
        'estimatedDurationSec': clockSec.round(),
      },
      'productionScript': {
        'schema': 'production-script.v1',
        'platform': platforms.firstOrNull ?? 'instagram',
        'aspect': '9:16',
        'wpm': 150,
        'totalSeconds': clockSec.round(),
        'logline': angle.title,
        'scenes': prodScenes,
      },
      'trend': {
        'title': cluster.title,
        'whyNow': cluster.whyNow,
        'signal': routed.engineLabel,
        'audienceQuestions': cluster.audienceQuestions,
      },
    };

    final pieceJson = {
      'id': pieceId,
      'calendarId': 'local_trend_lab',
      'platform': platforms.firstOrNull ?? 'instagram',
      'contentType': format == 'carousel' ? 'carousel' : 'reel',
      'pillar': cluster.title,
      'headline': (json['headline']?.toString() ?? angle.title).trim(),
      'adCopyFull': captionText,
      'videoScriptOrHooks': jsonEncode(briefPayload),
      'callToAction': cta,
      'hashtags': hashtags,
      'mood': mood,
      'status': 'ready',
      'trend': {
        'title': cluster.title,
        'whyNow': cluster.whyNow,
        'signal': routed.engineLabel,
        'audienceQuestions': cluster.audienceQuestions,
      },
    };

    final job = TrendScriptJob(
      pieceId: pieceId,
      calendarId: 'local_trend_lab',
      status: 'done',
      piece: CalendarPiece.fromJson(pieceJson),
    );

    return LocalScriptOutput(
      job: job,
      engineLabel: routed.engineLabel,
      fallbackReason: routed.fallbackReason,
    );
  }

  static const Map<String, Object?> _sprintSchema = {
    'type': 'object',
    'properties': {
      'pillars': {
        'type': 'array',
        'items': {'type': 'string'},
      },
      'pieces': {
        'type': 'array',
        'minItems': 1,
        'maxItems': 14,
        'items': {
          'type': 'object',
          'properties': {
            'headline': {'type': 'string'},
            'platform': {'type': 'string'},
            'contentType': {'type': 'string'},
            'pillar': {'type': 'string'},
            'hookCandidates': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'bodyBeats': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'cta': {'type': 'string'},
            'caption': {'type': 'string'},
            'hashtags': {
              'type': 'array',
              'items': {'type': 'string'},
            },
          },
          'required': ['headline', 'platform', 'contentType', 'hookCandidates', 'bodyBeats', 'cta', 'caption'],
        },
      },
    },
    'required': ['pieces'],
  };

  static const Map<String, Object?> _trendReportSchema = {
    'type': 'object',
    'properties': {
      'verdictSummary': {'type': 'string'},
      'clusters': {
        'type': 'array',
        'minItems': 1,
        'maxItems': 3,
        'items': {
          'type': 'object',
          'properties': {
            'title': {'type': 'string'},
            'summary': {'type': 'string'},
            'whyNow': {'type': 'string'},
            'audienceQuestions': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'angles': {
              'type': 'array',
              'minItems': 2,
              'maxItems': 3,
              'items': {
                'type': 'object',
                'properties': {
                  'title': {'type': 'string'},
                  'tension': {'type': 'string'},
                  'draftHook': {'type': 'string'},
                },
                'required': ['title', 'tension', 'draftHook'],
              },
            },
          },
          'required': ['title', 'summary', 'whyNow', 'angles'],
        },
      },
    },
    'required': ['clusters'],
  };

  /// Generates a structured Trend Lab research report via BYOK or on-device Gemma 4
  /// when the 180 backend is unavailable or configured for local/BYOK mode.
  Future<({TrendReportJob job, String engineLabel})> generateTrendReport({
    required String topic,
    Project? project,
  }) async {
    final skillsBlock = AgentSkillPacks.buildPromptBlock(
      format: 'trend',
      platforms: const ['instagram', 'youtube', 'linkedin'],
      brandType: project?.brandVoice?.brandType,
      maxSkills: 4,
    );
    final brandCtx = project?.brandVoice != null
        ? 'Brand: ${project!.name} | Industry: ${project.brandVoice!.industry ?? ''} | Audience: ${project.brandVoice!.targetAudience} | Positioning: ${project.brandVoice!.mission ?? ''}'
        : 'Brand: ${project?.name ?? 'Creator Studio'}';
    final systemPrompt = '''
You are a senior audience trend strategist.
$skillsBlock
Translate the topic into real creator-ready audience tensions, questions, and shootable content angles without fabricating fake study stats.
Return ONLY valid JSON matching the schema.
''';
    final userPrompt = '''
Topic: $topic
$brandCtx

Generate 2 distinct trend clusters for this topic. Each cluster needs:
- title
- summary (what audience cares about right now)
- whyNow (timely relevance)
- audienceQuestions (2-3 real questions people ask)
- angles (2 distinct angles, each with title, tension, and draftHook under 12 words).
''';

    final routed = await _router.complete(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      jsonSchema: _trendReportSchema,
      expectJson: true,
      temperature: 0.7,
      maxOutputTokens: 1500,
    );

    final json = AiInferenceRouter.decodeJsonObject(routed.text);
    final rawClusters = ((json['clusters'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();
    final reportId = 'local_trend_${DateTime.now().millisecondsSinceEpoch}';
    final clustersJson = <Map<String, dynamic>>[];
    for (var i = 0; i < rawClusters.length; i++) {
      final c = rawClusters[i];
      final rawAngles = ((c['angles'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
      clustersJson.add({
        'id': 'cl_${i + 1}',
        'title': c['title']?.toString() ?? topic,
        'summary': c['summary']?.toString() ?? 'High audience interest around $topic.',
        'whyNow': c['whyNow']?.toString() ?? 'Active creator demand in this niche.',
        'verdict': 'create_now',
        'metrics': {'opportunityScore': 84 - (i * 6), 'sourceCount': 3},
        'audienceQuestions': ((c['audienceQuestions'] as List?) ?? const [])
            .map((e) => '$e')
            .toList(),
        'angles': [
          for (var aIdx = 0; aIdx < rawAngles.length; aIdx++)
            {
              'id': 'ang_${i + 1}_${aIdx + 1}',
              'title': rawAngles[aIdx]['title']?.toString() ?? 'Angle ${aIdx + 1}',
              'tension': rawAngles[aIdx]['tension']?.toString() ?? '',
              'draftHook': LocalHookScorer.pickBest(
                [rawAngles[aIdx]['draftHook']?.toString() ?? ''],
                'Here is what most creators miss about $topic.',
              ),
            },
        ],
      });
    }

    final job = TrendReportJob.fromJson({
      'reportId': reportId,
      'topic': topic,
      'status': 'done',
      'progress': 100,
      'detail': 'Generated via ${routed.engineLabel}',
      'report': {
        'reportId': reportId,
        'topic': topic,
        'verdictSummary': json['verdictSummary']?.toString() ?? 'Generated via ${routed.engineLabel}',
        'clusters': clustersJson,
        'sources': const [],
        'statuses': [
          {'source': routed.engineLabel, 'status': 'ok'},
        ],
      },
    });

    return (job: job, engineLabel: routed.engineLabel);
  }

  /// Generates a local/BYOK content sprint calendar when offline or using BYOK.
  Future<({ContentCalendar calendar, String engineLabel, String? fallbackReason})>
      generateAutopilotSprint({
    required Project project,
    required int days,
    required DateTime startDate,
    required List<String> platforms,
    required List<String> goals,
    required int dailyReels,
    required int dailyCarousels,
    required int targetReelDurationSec,
    int carouselSlideCount = 5,
    String? name,
    String? directives,
    String? referenceInspirations,
  }) async {
    final totalRequested = math.min(12, math.max(3, (days / 3).round() * (dailyReels + dailyCarousels)).clamp(3, 12));
    final skillsBlock = AgentSkillPacks.buildPromptBlock(
      format: dailyCarousels > 0 && dailyReels == 0 ? 'carousel' : 'reel',
      platforms: platforms,
      brandType: project.brandVoice?.brandType,
      maxSkills: 5,
    );
    final brand = project.brandVoice;
    final brandSummary = brand != null
        ? 'Industry: ${brand.industry ?? 'General'} | Positioning: ${brand.mission ?? project.description ?? 'Creator'} | Goal: ${brand.primaryGoal ?? ''} | Tone: ${brand.tone} | Audience: ${brand.targetAudience} | Pillars: ${brand.contentPillars.join(', ')} | Avoid words: ${brand.forbiddenWords.join(', ')}'
        : (project.description ?? 'Creator brand');
    final systemPrompt = '''
You are an elite multi-platform content strategist and video scriptwriter.
$skillsBlock
Create concrete, non-generic content pieces tailored strictly to the brand, campaign inputs, and active skills.
Return ONLY valid JSON matching the schema.
''';
    final userPrompt = '''
Project: ${project.name}
Campaign: ${name?.trim().isNotEmpty == true ? name!.trim() : '${project.name} Content Sprint'}
Brand Context: $brandSummary
Platforms: ${platforms.join(', ')}
Sprint length: $days days (generate $totalRequested flagship pieces spread across the sprint)
Goals: ${goals.isEmpty ? 'Audience growth and saves' : goals.join(', ')}
${directives != null && directives.trim().isNotEmpty ? 'Structure Directives: ${directives.trim()}' : ''}
${referenceInspirations != null && referenceInspirations.trim().isNotEmpty ? 'Reference & Inspirations (neutralize boring notes into sharp tension): ${referenceInspirations.trim()}' : ''}
Target reel length: ${targetReelDurationSec}s
Target carousel slides: $carouselSlideCount slides per carousel
Include reels ($dailyReels/day ratio) and carousels ($dailyCarousels/day ratio).
Each piece must include 3 concrete spoken hookCandidates, ${math.max(3, carouselSlideCount - 2)} bodyBeats, cta, caption, and hashtags.
''';

    final routed = await _router.complete(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      jsonSchema: _sprintSchema,
      expectJson: true,
      temperature: 0.75,
      maxOutputTokens: 2000,
    );

    final json = AiInferenceRouter.decodeJsonObject(routed.text);
    final rawPieces = ((json['pieces'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();
    final pillars = ((json['pillars'] as List?) ?? const [])
        .map((e) => '$e'.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final calId = 'local_cal_${DateTime.now().millisecondsSinceEpoch}';
    final pieces = <CalendarPiece>[];
    final stepDays = math.max(1, (days / math.max(1, rawPieces.length)).floor());

    for (var i = 0; i < rawPieces.length; i++) {
      final p = rawPieces[i];
      final hooks = ((p['hookCandidates'] as List?) ?? const [])
          .map((e) => '$e'.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final headline = (p['headline']?.toString() ?? 'Content Piece ${i + 1}').trim();
      final bestHook = LocalHookScorer.pickBest(hooks, headline);
      final beats = ((p['bodyBeats'] as List?) ?? const [])
          .map((e) => '$e'.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final cta = (p['cta']?.toString() ?? 'Save this post.').trim();
      final caption = (p['caption']?.toString() ?? headline).trim();
      final type = (p['contentType']?.toString().toLowerCase().contains('carousel') ?? false)
          ? 'carousel'
          : 'reel';
      final platform = (p['platform']?.toString() ?? platforms.first).trim();
      final sched = startDate.add(Duration(days: math.min(days - 1, i * stepDays)));
      final hashtags = ((p['hashtags'] as List?) ?? const [])
          .map((e) => '$e'.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      final briefPayload = {
        'format': type,
        'spokenHook': bestHook,
        'onScreenHook': headline,
        'hookScore': LocalHookScorer.score(bestHook),
        'script': {
          'hook': bestHook,
          'body': [for (final b in beats) {'beat': b}],
          'cta': cta,
          'estimatedDurationSec': targetReelDurationSec,
        },
        if (type == 'carousel')
          'carouselBrief': {
            'title': headline,
            'slides': [
              {'role': 'hook', 'headline': bestHook, 'body': ''},
              for (var sIdx = 0; sIdx < beats.length; sIdx++)
                {'role': 'point', 'headline': 'Point ${sIdx + 1}', 'body': beats[sIdx]},
              {'role': 'cta', 'headline': cta, 'body': ''},
            ],
          },
      };

      pieces.add(CalendarPiece.fromJson({
        'id': '${calId}_piece_$i',
        'calendarId': calId,
        'weekNumber': (i * stepDays ~/ 7) + 1,
        'dateScheduled': sched.toIso8601String(),
        'platform': platform,
        'contentType': type,
        'pillar': p['pillar']?.toString() ?? (pillars.isNotEmpty ? pillars.first : 'Core'),
        'headline': headline,
        'adCopyFull': caption,
        'videoScriptOrHooks': jsonEncode(briefPayload),
        'callToAction': cta,
        'hashtags': hashtags,
        'status': 'ready',
        'trend': {
          'title': project.name,
          'whyNow': 'Generated via ${routed.engineLabel}',
          'signal': routed.engineLabel,
        },
      }));
    }

    final cal = ContentCalendar(
      id: calId,
      name: (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : '${project.name} Sprint (${routed.engineLabel})',
      status: CalendarStatus.active,
      brandName: project.name,
      platforms: platforms,
      calendarDuration: '$days days',
      contentPillars: pillars,
      totalPieces: pieces.length,
      reelsCount: pieces.where((p) => p.contentType == 'reel').length,
      carouselsCount: pieces.where((p) => p.contentType == 'carousel').length,
      projectId: project.id,
      startDate: startDate,
      endDate: startDate.add(Duration(days: days)),
      createdAt: DateTime.now(),
      pieces: pieces,
    );

    return (
      calendar: cal,
      engineLabel: routed.engineLabel,
      fallbackReason: routed.fallbackReason,
    );
  }
}
