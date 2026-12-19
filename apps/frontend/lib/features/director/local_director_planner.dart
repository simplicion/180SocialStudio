import 'dart:math' as math;

import '../../core/ai/agent_skill_packs.g.dart';
import '../../core/ai/ai_inference_router.dart';
import '../../core/native_engine/edit_ir.dart';
import '../../core/network/audio_transcription_service.dart';
import 'ai_director_service.dart';

/// Executes AI Director edits locally (via Cloud BYOK or on-device Gemma 4)
/// using a scoped subset of operations and compiling directly onto [MobileEditIr].
class LocalDirectorPlanner {
  LocalDirectorPlanner(this._router);

  final AiInferenceRouter _router;

  static const Map<String, Object?> _directorPlanSchema = {
    'type': 'object',
    'properties': {
      'reply': {'type': 'string'},
      'summary': {'type': 'string'},
      'operations': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'type': {
              'type': 'string',
              'enum': [
                'removeSilences',
                'autoCaptions',
                'styleCaption',
                'addZoom',
                'addText',
                'changeSpeed',
                'applyFilter',
                'adjustVolume',
                'trimClip',
              ],
            },
            'startSec': {'type': 'number'},
            'durationSec': {'type': 'number'},
            'scale': {'type': 'number'},
            'text': {'type': 'string'},
            'preset': {'type': 'string'},
            'speed': {'type': 'number'},
            'volumeDb': {'type': 'number'},
            'startTrimSec': {'type': 'number'},
            'endTrimSec': {'type': 'number'},
            'reason': {'type': 'string'},
          },
          'required': ['type'],
        },
      },
    },
    'required': ['reply', 'summary', 'operations'],
  };

  Future<DirectorResponse> plan({
    required String prompt,
    required List<DirectorTurn> history,
    required MediaAnalysis media,
    required MobileEditIr currentIr,
  }) async {
    final scopedOps = _scopeOperationsForPrompt(prompt);
    final transcriptSnippet = media.words
        .take(60)
        .map((w) => '${(w.startMs / 1000).toStringAsFixed(1)}s:${w.text}')
        .join(' ');
    final silencesSnippet = (media.silences ?? const [])
        .take(15)
        .map((s) =>
            '${(s.startMs / 1000).toStringAsFixed(1)}-${(s.endMs / 1000).toStringAsFixed(1)}s')
        .join(', ');
    final recentHistory = history
        .skip(math.max(0, history.length - 4))
        .map((t) => '${t.role}: ${t.content}')
        .join('\n');

    final skillBlock = AgentSkillPacks.buildPromptBlock(
      format: 'director',
      maxSkills: 4,
    );
    final systemPrompt = '''
You are the 180 Social Studio AI Video Director running on-device.
$skillBlock
Plan clean, creator-ready video edits using ONLY the allowed operations below:
${scopedOps.join(', ')}

Operation rules:
- removeSilences: removes silent gaps detected in the clip.
- autoCaptions: generates timed captions from the clip transcript; optional preset (SPOTLIGHT_WORD, CLEAN_MINIMAL, IMPACT_BOLD).
- styleCaption: updates caption preset (SPOTLIGHT_WORD, CLEAN_MINIMAL, IMPACT_BOLD).
- addZoom: punch-in zoom; requires startSec (>=0), durationSec (>0.3), scale (1.08..1.6).
- addText: title overlay; requires text, startSec (>=0), durationSec (>0.5).
- changeSpeed: clip playback speed (0.5..2.0).
- applyFilter: preset (NORMAL, CINEMATIC, WARM, COOL, BW, VIVID).
- adjustVolume: volumeDb (-24..6).
- trimClip: startTrimSec (>=0), endTrimSec (>=0).

Return ONLY valid JSON: {"reply":"...","summary":"...","operations":[...]}.
If the user is asking a question without requesting an edit, return operations: [].
''';

    final userPrompt = '''
Creator request: "$prompt"
Timeline: ${(currentIr.durationMs / 1000).toStringAsFixed(1)}s (${currentIr.canvas.aspect}), ${currentIr.clips.length} clip(s), ${currentIr.captions.length} caption(s), ${currentIr.zooms.length} zoom(s).
${silencesSnippet.isNotEmpty ? 'Silences: $silencesSnippet' : 'Silences: none detected'}
${transcriptSnippet.isNotEmpty ? 'Transcript sample: $transcriptSnippet' : 'Transcript: none'}
${recentHistory.isNotEmpty ? 'Recent turns:\n$recentHistory' : ''}
''';

    final routed = await _router.complete(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      jsonSchema: _directorPlanSchema,
      expectJson: true,
      temperature: 0.4,
      maxOutputTokens: 1200,
    );

    final json = AiInferenceRouter.decodeJsonObject(routed.text);
    final rawOps = ((json['operations'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();

    final applied = _applyOperationsLocally(
      ir: currentIr,
      ops: rawOps,
      media: media,
    );

    final baseReply = (json['reply']?.toString() ?? '').trim();
    final summary = (json['summary']?.toString() ??
            (applied.applied.isEmpty
                ? 'No timeline changes made.'
                : applied.applied.join(' · ')))
        .trim();

    final replyText = baseReply.isNotEmpty ? baseReply : summary;
    final plannerSource = routed.source == AiExecutionSource.byokCloud
        ? 'byok'
        : 'local_gemma4';

    final warnings = <String>[
      'Planned by ${routed.engineLabel}.',
      if (routed.fallbackReason != null)
        'Auto-fallback active: ${routed.fallbackReason}',
    ];

    return DirectorResponse(
      plannerSource: plannerSource,
      plannerReason: routed.engineLabel,
      summary: summary,
      reply: replyText,
      message: replyText,
      phase: 'done',
      operations: rawOps,
      appliedOperations: applied.applied,
      rejectedOperations: applied.rejected,
      warnings: warnings,
      requiresConfirmation: false,
      autoApplied: true,
      editIrJson: applied.ir.toJson(),
      editIr: applied.ir,
      fallbackCode: routed.usedFallback ? 'local_fallback' : null,
      fallbackReason: routed.fallbackReason,
    );
  }

  static List<String> _scopeOperationsForPrompt(String prompt) {
    final p = prompt.toLowerCase();
    final ops = <String>{};
    if (p.contains('caption') || p.contains('subtitle') || p.contains('text')) {
      ops.addAll(['autoCaptions', 'styleCaption', 'addText']);
    }
    if (p.contains('silence') || p.contains('pause') || p.contains('trim') || p.contains('cut')) {
      ops.addAll(['removeSilences', 'trimClip']);
    }
    if (p.contains('zoom') || p.contains('punch') || p.contains('dynamic')) {
      ops.add('addZoom');
    }
    if (p.contains('color') || p.contains('filter') || p.contains('look') || p.contains('cinematic')) {
      ops.add('applyFilter');
    }
    if (p.contains('speed') || p.contains('fast') || p.contains('slow')) {
      ops.add('changeSpeed');
    }
    if (p.contains('volume') || p.contains('loud') || p.contains('audio') || p.contains('quiet')) {
      ops.add('adjustVolume');
    }
    if (ops.isEmpty) {
      return [
        'removeSilences',
        'autoCaptions',
        'styleCaption',
        'addZoom',
        'addText',
        'applyFilter',
        'changeSpeed',
        'adjustVolume',
      ];
    }
    return ops.toList();
  }

  static ({MobileEditIr ir, List<String> applied, List<String> rejected})
      _applyOperationsLocally({
    required MobileEditIr ir,
    required List<Map<String, dynamic>> ops,
    required MediaAnalysis media,
  }) {
    var working = ir;
    final applied = <String>[];
    final rejected = <String>[];

    for (var i = 0; i < ops.length; i++) {
      final op = ops[i];
      final type = op['type']?.toString() ?? '';

      switch (type) {
        case 'addZoom':
          final startMs = (((op['startSec'] as num?)?.toDouble() ?? 0) * 1000)
              .round()
              .clamp(0, math.max(0, working.durationMs - 300))
              .toInt();
          final durMs = (((op['durationSec'] as num?)?.toDouble() ?? 1.5) * 1000)
              .round()
              .clamp(300, math.max(300, working.durationMs - startMs))
              .toInt();
          final scale = ((op['scale'] as num?)?.toDouble() ?? 1.25).clamp(1.05, 1.8).toDouble();
          final face = media.faces?.firstOrNull;
          final zoom = EditIrZoom(
            id: 'z_local_${DateTime.now().millisecondsSinceEpoch}_$i',
            startMs: startMs,
            endMs: startMs + durMs,
            scale: scale,
            centerX: face?.x ?? 0.5,
            centerY: face?.y ?? 0.45,
          );
          working = working.copyWith(zooms: [...working.zooms, zoom]);
          applied.add(
              'Added ${(scale).toStringAsFixed(2)}x zoom at ${(startMs / 1000).toStringAsFixed(1)}s');

        case 'autoCaptions':
          if (media.words.isEmpty) {
            rejected.add('autoCaptions: no transcript words available yet');
            break;
          }
          final preset = op['preset']?.toString() ?? 'SPOTLIGHT_WORD';
          final captions = _captionsFromWords(media.words, preset);
          final keptLocked =
              working.captions.where((c) => working.isLocked(c.id)).toList();
          working = working.copyWith(captions: [...keptLocked, ...captions]);
          applied.add('Generated ${captions.length} caption segments ($preset)');

        case 'styleCaption':
          final preset = op['preset']?.toString() ?? 'SPOTLIGHT_WORD';
          if (working.captions.isEmpty) {
            rejected.add('styleCaption: no captions on timeline');
            break;
          }
          final updated = [
            for (final c in working.captions)
              working.isLocked(c.id)
                  ? c
                  : EditIrCaption(
                      id: c.id,
                      kind: c.kind,
                      startMs: c.startMs,
                      endMs: c.endMs,
                      text: c.text,
                      words: c.words,
                      language: c.language,
                      style: {...c.style, 'preset': preset},
                    ),
          ];
          working = working.copyWith(captions: updated);
          applied.add('Styled captions with $preset');

        case 'addText':
          final text = (op['text']?.toString() ?? '').trim();
          if (text.isEmpty) {
            rejected.add('addText: empty text');
            break;
          }
          final startMs = (((op['startSec'] as num?)?.toDouble() ?? 0) * 1000)
              .round()
              .clamp(0, math.max(0, working.durationMs - 400))
              .toInt();
          final durMs = (((op['durationSec'] as num?)?.toDouble() ?? 2.5) * 1000)
              .round()
              .clamp(400, math.max(400, working.durationMs - startMs))
              .toInt();
          final title = EditIrCaption(
            id: 'txt_local_${DateTime.now().millisecondsSinceEpoch}_$i',
            kind: 'title',
            startMs: startMs,
            endMs: startMs + durMs,
            text: text,
            style: const {'preset': 'IMPACT', 'fontSizePx': 68},
          );
          working = working.copyWith(captions: [...working.captions, title]);
          applied.add('Added title "$text"');

        case 'applyFilter':
          final preset = (op['preset']?.toString() ?? 'CINEMATIC').toUpperCase();
          final filter = _filterPreset(preset);
          final clips = [
            for (final c in working.clips)
              working.isLocked(c.id) ? c : _copyClip(c, filter: filter),
          ];
          working = working.copyWith(clips: clips);
          applied.add('Applied $preset look');

        case 'changeSpeed':
          final speed = ((op['speed'] as num?)?.toDouble() ?? 1.15).clamp(0.5, 2.5);
          var cursor = 0;
          final clips = <EditIrClip>[];
          for (final c in working.clips) {
            if (working.isLocked(c.id)) {
              clips.add(c);
              cursor = math.max(cursor, c.timelineEndMs);
              continue;
            }
            final srcDur = math.max(100, c.sourceEndMs - c.sourceStartMs);
            final nextDur = math.max(100, (srcDur / speed).round());
            clips.add(_copyClip(
              c,
              speed: speed,
              timelineStartMs: cursor,
              timelineEndMs: cursor + nextDur,
            ));
            cursor += nextDur;
          }
          working = working.copyWith(
            clips: clips,
            durationMs: math.max(100, cursor),
          );
          applied.add('Set playback speed to ${speed.toStringAsFixed(2)}x');

        case 'adjustVolume':
          final db = ((op['volumeDb'] as num?)?.toDouble() ?? 0).clamp(-24.0, 6.0);
          final clips = [
            for (final c in working.clips)
              working.isLocked(c.id) ? c : _copyClip(c, volumeDb: db),
          ];
          working = working.copyWith(
            clips: clips,
            audio: EditIrAudio(
              originalVolumeDb: db,
              music: working.audio.music,
              sfx: working.audio.sfx,
              voiceovers: working.audio.voiceovers,
              speechRangesMs: working.audio.speechRangesMs,
            ),
          );
          applied.add('Adjusted voice volume to ${db.toStringAsFixed(1)} dB');

        case 'trimClip':
          if (working.clips.isEmpty) {
            rejected.add('trimClip: no clips on timeline');
            break;
          }
          final headMs =
              (((op['startTrimSec'] as num?)?.toDouble() ?? 0) * 1000).round();
          final tailMs =
              (((op['endTrimSec'] as num?)?.toDouble() ?? 0) * 1000).round();
          final first = working.clips.first;
          if (working.isLocked(first.id)) {
            rejected.add('trimClip: first clip is locked');
            break;
          }
          final newSrcStart = first.sourceStartMs + math.max(0, headMs).toInt();
          final newSrcEnd = first.sourceEndMs - math.max(0, tailMs).toInt();
          if (newSrcEnd - newSrcStart < 300) {
            rejected.add('trimClip: resulting clip would be too short');
            break;
          }
          final newDur = ((newSrcEnd - newSrcStart) / first.speed).round();
          final updatedFirst = _copyClip(
            first,
            sourceStartMs: newSrcStart,
            sourceEndMs: newSrcEnd,
            timelineStartMs: 0,
            timelineEndMs: newDur,
          );
          working = working.copyWith(
            clips: [updatedFirst, ...working.clips.skip(1)],
            durationMs: newDur,
          );
          applied.add('Trimmed clip');

        case 'removeSilences':
          final silences = media.silences ?? const [];
          if (silences.isEmpty) {
            rejected.add('removeSilences: no silence ranges detected');
            break;
          }
          if (working.clips.length != 1 || working.isLocked(working.clips.first.id)) {
            rejected.add('removeSilences: only supported on a single unlocked clip');
            break;
          }
          final base = working.clips.first;
          var cursor = base.sourceStartMs;
          var tlCursor = 0;
          final kept = <EditIrClip>[];
          for (final s in silences) {
            if (s.startMs > cursor + 250 && s.startMs <= base.sourceEndMs) {
              final end = math.min(s.startMs, base.sourceEndMs);
              final dur = ((end - cursor) / base.speed).round();
              kept.add(_copyClip(
                base,
                id: '${base.id}_${kept.length}',
                sourceStartMs: cursor,
                sourceEndMs: end,
                timelineStartMs: tlCursor,
                timelineEndMs: tlCursor + dur,
              ));
              tlCursor += dur;
            }
            cursor = math.max(cursor, s.endMs);
          }
          if (cursor < base.sourceEndMs - 250) {
            final dur = ((base.sourceEndMs - cursor) / base.speed).round();
            kept.add(_copyClip(
              base,
              id: '${base.id}_${kept.length}',
              sourceStartMs: cursor,
              sourceEndMs: base.sourceEndMs,
              timelineStartMs: tlCursor,
              timelineEndMs: tlCursor + dur,
            ));
            tlCursor += dur;
          }
          if (kept.isNotEmpty) {
            working = working.copyWith(
              clips: kept,
              durationMs: math.max(300, tlCursor),
            );
            applied.add('Removed ${silences.length} silent pause(s)');
          } else {
            rejected.add('removeSilences: clip has no speech outside silences');
          }

        default:
          rejected.add('$type: unsupported in local planner');
      }
    }

    return (ir: working, applied: applied, rejected: rejected);
  }

  static List<EditIrCaption> _captionsFromWords(
    List<TranscriptWord> words,
    String preset,
  ) {
    final segments = <EditIrCaption>[];
    for (var i = 0; i < words.length; i += 4) {
      final chunk = words.skip(i).take(4).toList();
      final text = chunk.map((w) => w.text.trim()).join(' ').trim();
      if (text.isEmpty) continue;
      segments.add(EditIrCaption(
        id: 'cap_local_${segments.length}',
        startMs: chunk.first.startMs,
        endMs: math.max(chunk.first.startMs + 200, chunk.last.endMs),
        text: text,
        words: [
          for (final w in chunk)
            EditIrWord(text: w.text, startMs: w.startMs, endMs: w.endMs),
        ],
        style: {'preset': preset},
      ));
    }
    return segments;
  }

  static EditIrFilter _filterPreset(String preset) {
    switch (preset) {
      case 'CINEMATIC':
        return EditIrFilter(preset: 'CINEMATIC', contrast: 1.12, saturation: 0.92, vignette: 0.25);
      case 'WARM':
        return EditIrFilter(preset: 'WARM', temperature: 0.25, saturation: 1.08);
      case 'COOL':
        return EditIrFilter(preset: 'COOL', temperature: -0.25, contrast: 1.05);
      case 'BW':
        return EditIrFilter(preset: 'BW', saturation: 0, contrast: 1.18);
      case 'VIVID':
        return EditIrFilter(preset: 'VIVID', saturation: 1.22, contrast: 1.08);
      default:
        return EditIrFilter(preset: 'NORMAL');
    }
  }

  static EditIrClip _copyClip(
    EditIrClip c, {
    String? id,
    int? sourceStartMs,
    int? sourceEndMs,
    int? timelineStartMs,
    int? timelineEndMs,
    double? speed,
    double? volumeDb,
    EditIrFilter? filter,
  }) =>
      EditIrClip(
        id: id ?? c.id,
        assetId: c.assetId,
        sourceStartMs: sourceStartMs ?? c.sourceStartMs,
        sourceEndMs: sourceEndMs ?? c.sourceEndMs,
        timelineStartMs: timelineStartMs ?? c.timelineStartMs,
        timelineEndMs: timelineEndMs ?? c.timelineEndMs,
        speed: speed ?? c.speed,
        volumeDb: volumeDb ?? c.volumeDb,
        crop: c.crop,
        filter: filter ?? c.filter,
        transitionIn: c.transitionIn,
        rotationDeg: c.rotationDeg,
        flipH: c.flipH,
        audioFadeInMs: c.audioFadeInMs,
        audioFadeOutMs: c.audioFadeOutMs,
        voiceCleanup: c.voiceCleanup,
        process: c.process,
        cropKeyframes: c.cropKeyframes,
        audioLeadMs: c.audioLeadMs,
        audioLagMs: c.audioLagMs,
      );
}
