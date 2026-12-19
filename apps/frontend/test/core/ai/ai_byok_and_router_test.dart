import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart' hide CancelToken;
import 'package:flutter_edge_ai/flutter_edge_ai.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:social_studio_mobile/core/ai/ai_connection_tester.dart';
import 'package:social_studio_mobile/core/ai/ai_inference_router.dart';
import 'package:social_studio_mobile/core/ai/ai_provider_registry.dart';
import 'package:social_studio_mobile/core/ai/ai_settings_repository.dart';
import 'package:social_studio_mobile/core/ai/cloud_byok_client.dart';
import 'package:social_studio_mobile/core/ai/device_capability_service.dart';
import 'package:social_studio_mobile/core/ai/local_litert_engine.dart';
import 'package:social_studio_mobile/core/ai/local_model_catalog.dart';
import 'package:social_studio_mobile/core/ai/local_model_manager.dart';
import 'package:social_studio_mobile/core/ai/local_script_generator.dart';
import 'package:social_studio_mobile/core/native_engine/edit_ir.dart';
import 'package:social_studio_mobile/core/network/audio_transcription_service.dart';
import 'package:social_studio_mobile/core/storage/key_value_store.dart';
import 'package:social_studio_mobile/data/models/autopilot.dart';
import 'package:social_studio_mobile/data/models/project.dart';
import 'package:social_studio_mobile/data/models/trend_report.dart';
import 'package:social_studio_mobile/features/director/ai_director_service.dart';
import 'package:social_studio_mobile/features/director/local_director_planner.dart';

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

ResponseBody _jsonBody(Map<String, dynamic> body, int status) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

class _FakeLocalBackend implements LocalLlmBackend {
  _FakeLocalBackend({required this.replyText, this.installedModels = const []});

  String replyText;
  List<InstalledLocalModel> installedModels;
  bool unloaded = false;

  @override
  Future<void> activate(String installationId) async {}

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<String> generateText({
    required LocalModelSpec spec,
    required String systemPrompt,
    required String userPrompt,
    Map<String, Object?>? jsonSchema,
    double temperature = 0.7,
    int maxOutputTokens = 1400,
  }) async {
    return replyText;
  }

  @override
  Future<void> install(
    LocalModelSpec spec, {
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  }) async {
    onProgress(100);
    installedModels = [
      InstalledLocalModel(
        installationId: 'inst_${spec.id}',
        spec: spec,
        isActive: true,
        sizeBytes: spec.sizeBytes,
      ),
    ];
  }

  @override
  Future<List<InstalledLocalModel>> listInstalled() async => installedModels;

  @override
  Future<void> uninstall(String installationId) async {
    installedModels = [];
  }

  @override
  Future<void> unloadModel() async {
    unloaded = true;
  }
}

void main() {
  const gb = 1024 * 1024 * 1024;

  CloudByokConfig sampleConfig() => const CloudByokConfig(
        providerId: 'openai',
        protocol: AiWireProtocol.openAiCompatible,
        baseUrl: 'https://api.openai.com/v1',
        modelId: 'gpt-4o',
      );

  test('ConnectionTester reports exact failure reason and blocks saving untested tokens', () async {
    var statusToReturn = 401;
    var bodyToReturn = <String, dynamic>{
      'error': {'message': 'Incorrect API key provided'},
    };

    final dio = Dio()
      ..httpClientAdapter = _FakeHttpAdapter(
        (_) async => _jsonBody(bodyToReturn, statusToReturn),
      );
    final tester = AiConnectionTester(CloudByokClient(dio: dio));
    final repo = AiSettingsRepository(InMemoryKeyValueStore());

    final fail401 = await tester.verify(config: sampleConfig(), apiToken: 'sk-bad');
    expect(fail401.ok, isFalse);
    expect(fail401.statusCode, 401);
    expect(fail401.errorReason, contains('Incorrect API key provided'));

    // Now test 200 OK
    statusToReturn = 200;
    bodyToReturn = {
      'choices': [
        {
          'message': {'content': 'OK'},
        },
      ],
    };
    final pass = await tester.verify(config: sampleConfig(), apiToken: 'sk-good');
    expect(pass.ok, isTrue);
    expect(pass.proof, isNotNull);

    // Changing token invalidates proof and repository refuses to save!
    await expectLater(
      () => repo.connectAndSave(
        config: sampleConfig(),
        apiToken: 'sk-tampered',
        proof: pass.proof!,
      ),
      throwsStateError,
    );
    expect(repo.state.isByokConnected, isFalse);

    // Matching proof saves token securely.
    await repo.connectAndSave(
      config: sampleConfig(),
      apiToken: 'sk-good',
      proof: pass.proof!,
    );
    expect(repo.state.isByokConnected, isTrue);
    expect(await repo.readApiToken(), 'sk-good');
  });

  test('AiInferenceRouter falls back to Local Gemma 4 when Cloud BYOK fails with 429', () async {
    final store = InMemoryKeyValueStore();
    final dio = Dio()
      ..httpClientAdapter = _FakeHttpAdapter((opts) async {
        // First call from ConnectionTester succeeds; second call returns 429 rate limit.
        if (opts.data is Map && (opts.data['max_tokens'] == 24)) {
          return _jsonBody({
            'choices': [
              {'message': {'content': 'OK'}},
            ],
          }, 200);
        }
        return _jsonBody({
          'error': {'message': 'Quota exceeded'},
        }, 429);
      });

    final byokClient = CloudByokClient(dio: dio);
    final tester = AiConnectionTester(byokClient);
    final repo = AiSettingsRepository(store);
    final proof = (await tester.verify(config: sampleConfig(), apiToken: 'sk-valid')).proof!;
    await repo.connectAndSave(config: sampleConfig(), apiToken: 'sk-valid', proof: proof);

    final backend = _FakeLocalBackend(
      replyText: 'Fallback response from Gemma 4',
      installedModels: [
        InstalledLocalModel(
          installationId: 'inst_e4b',
          spec: LocalModelCatalog.proDirector,
          isActive: true,
          sizeBytes: LocalModelCatalog.proDirector.sizeBytes,
        ),
      ],
    );
    final localMgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 16 * gb,
          availRamBytes: 10 * gb,
          freeDiskBytes: 40 * gb,
          totalDiskBytes: 256 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Pixel Pro',
        ),
      ),
      backend: backend,
      store: store,
    );
    await localMgr.refresh();

    final router = AiInferenceRouter(
      settings: repo,
      byokClient: byokClient,
      localModels: localMgr,
    );

    final res = await router.complete(
      systemPrompt: 'sys',
      userPrompt: 'write hook',
    );
    expect(res.source, AiExecutionSource.localGemma4);
    expect(res.text, 'Fallback response from Gemma 4');
    expect(res.usedFallback, isTrue);
    expect(res.fallbackReason, contains('429'));
  });

  test('LocalScriptGenerator scores hooks and builds TrendScriptJob offline', () async {
    final store = InMemoryKeyValueStore();
    final repo = AiSettingsRepository(store);
    await repo.setRoutingMode(AiRoutingMode.localOnly);

    final backend = _FakeLocalBackend(
      replyText: jsonEncode({
        'headline': '3 Camera Angles That Triple Retention',
        'hookCandidates': [
          'Stop scrolling guys this is a game changer',
          'Why 80% of creators lose viewers in 2 seconds',
          'Fix your talking head framing before your next reel',
        ],
        'onScreenHook': 'Fix your framing',
        'scenes': [
          {
            'purpose': 'hook',
            'spokenLine': 'Why 80% of creators lose viewers in 2 seconds.',
            'onScreenText': '80% drop off here',
            'shot': 'talking_head_close',
            'action': 'Lean into lens',
          },
          {
            'purpose': 'value',
            'spokenLine': 'Lower your lens to eye level and leave minimal headroom.',
            'onScreenText': 'Eye level framing',
            'shot': 'talking_head_medium',
            'action': 'Show tripod height',
          },
          {
            'purpose': 'cta',
            'spokenLine': 'Save this checklist before you shoot tomorrow.',
            'onScreenText': 'Save checklist',
            'shot': 'talking_head_close',
            'action': 'Point down',
          },
        ],
        'retentionLoop': 'Wait until you see the third angle.',
        'cta': 'Save this checklist before you shoot tomorrow.',
        'caption': 'Better framing equals higher watch time.',
        'hashtags': ['#filmmaking', '#reels'],
      }),
      installedModels: [
        InstalledLocalModel(
          installationId: 'inst_e2b',
          spec: LocalModelCatalog.fastCreator,
          isActive: true,
          sizeBytes: LocalModelCatalog.fastCreator.sizeBytes,
        ),
      ],
    );
    final localMgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 8 * gb,
          availRamBytes: 4 * gb,
          freeDiskBytes: 20 * gb,
          totalDiskBytes: 128 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Pixel 8',
        ),
      ),
      backend: backend,
      store: store,
    );
    await localMgr.refresh();

    final router = AiInferenceRouter(
      settings: repo,
      byokClient: CloudByokClient(),
      localModels: localMgr,
    );
    final gen = LocalScriptGenerator(router);

    final cluster = TrendCluster.fromJson({
      'id': 'c1',
      'title': 'Creator Framing',
      'summary': 'Framing tips for short videos',
      'whyNow': 'High watch-time impact',
      'angles': [
        {
          'id': 'a1',
          'title': 'Framing mistakes',
          'tension': 'Creators lose viewers in 2s',
          'draftHook': 'Stop doing this',
          'format': 'reel',
        },
      ],
    });

    final out = await gen.generateTrendScript(
      projectId: 'p1',
      cluster: cluster,
      angle: cluster.angles.first,
      platforms: const ['instagram'],
      format: 'video',
      durationSec: 30,
    );

    expect(out.job.status, 'done');
    final brief = PieceBrief.parse(out.job.piece!.videoScriptOrHooks);
    expect(brief?.spokenHook, 'Why 80% of creators lose viewers in 2 seconds');
    expect(brief?.productionScript?.scenes, hasLength(3));
    expect(out.engineLabel, contains('Gemma 4 E2B'));
  });

  test('LocalDirectorPlanner applies scoped operations onto MobileEditIr', () async {
    final store = InMemoryKeyValueStore();
    final repo = AiSettingsRepository(store);
    await repo.setRoutingMode(AiRoutingMode.localOnly);

    final backend = _FakeLocalBackend(
      replyText: jsonEncode({
        'reply': 'Added punch-in zoom and cinematic color.',
        'summary': 'Zoom + Cinematic filter',
        'operations': [
          {'type': 'addZoom', 'startSec': 1.0, 'durationSec': 1.5, 'scale': 1.3},
          {'type': 'applyFilter', 'preset': 'CINEMATIC'},
        ],
      }),
      installedModels: [
        InstalledLocalModel(
          installationId: 'inst_e4b',
          spec: LocalModelCatalog.proDirector,
          isActive: true,
          sizeBytes: LocalModelCatalog.proDirector.sizeBytes,
        ),
      ],
    );
    final localMgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 16 * gb,
          availRamBytes: 10 * gb,
          freeDiskBytes: 40 * gb,
          totalDiskBytes: 256 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Flagship',
        ),
      ),
      backend: backend,
      store: store,
    );
    await localMgr.refresh();

    final router = AiInferenceRouter(
      settings: repo,
      byokClient: CloudByokClient(),
      localModels: localMgr,
    );
    final planner = LocalDirectorPlanner(router);

    final ir = MobileEditIr(
      projectId: 'p1',
      canvas: EditIrCanvas(),
      durationMs: 10000,
      clips: [
        EditIrClip(
          id: 'c1',
          sourceStartMs: 0,
          sourceEndMs: 10000,
          timelineStartMs: 0,
          timelineEndMs: 10000,
        ),
      ],
    );

    final res = await planner.plan(
      prompt: 'Add a zoom at 1s and cinematic look',
      history: const [],
      media: MediaAnalysis(durationMs: 10000, width: 1080, height: 1920),
      currentIr: ir,
    );

    expect(res.plannerSource, 'local_gemma4');
    expect(res.isFallback, isFalse);
    expect(res.isLocalLlm, isTrue);
    expect(res.editIr.zooms, hasLength(1));
    expect(res.editIr.zooms.first.scale, 1.3);
    expect(res.editIr.clips.first.filter?.preset, 'CINEMATIC');
  });

  test('CloudByokClient supports Anthropic, Gemini, Cohere, and /models fetch', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeHttpAdapter((opts) async {
        final url = opts.uri.toString();
        if (opts.method == 'GET' && url.endsWith('/models') && opts.headers.containsKey('Authorization')) {
          return _jsonBody({
            'data': [
              {'id': 'openai/gpt-4o'},
              {'id': 'anthropic/claude-sonnet-4.5'},
            ],
          }, 200);
        }
        if (url.contains('/messages')) {
          return _jsonBody({
            'content': [
              {'type': 'text', 'text': 'Claude OK'},
            ],
          }, 200);
        }
        if (url.contains(':generateContent')) {
          return _jsonBody({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Gemini OK'},
                  ],
                },
              },
            ],
          }, 200);
        }
        if (url.contains('api.cohere.com')) {
          return _jsonBody({
            'message': {
              'content': [
                {'type': 'text', 'text': 'Cohere OK'},
              ],
            },
          }, 200);
        }
        return _jsonBody({}, 404);
      });

    final client = CloudByokClient(dio: dio);

    final models = await client.fetchAvailableModels(
      preset: AiProviderRegistry.byId('openrouter'),
      baseUrl: 'https://openrouter.ai/api/v1',
      apiToken: 'sk-or-test',
    );
    expect(models, ['anthropic/claude-sonnet-4.5', 'openai/gpt-4o']);

    final anthropicReply = await client.complete(
      config: const CloudByokConfig(
        providerId: 'anthropic',
        protocol: AiWireProtocol.anthropic,
        baseUrl: 'https://api.anthropic.com/v1',
        modelId: 'claude-sonnet-4-5',
      ),
      apiToken: 'sk-ant-test',
      systemPrompt: 'sys',
      userPrompt: 'hi',
    );
    expect(anthropicReply, 'Claude OK');

    final geminiReply = await client.complete(
      config: const CloudByokConfig(
        providerId: 'gemini',
        protocol: AiWireProtocol.gemini,
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        modelId: 'gemini-2.5-flash',
      ),
      apiToken: 'AIza-test',
      systemPrompt: 'sys',
      userPrompt: 'hi',
    );
    expect(geminiReply, 'Gemini OK');

    final cohereReply = await client.complete(
      config: const CloudByokConfig(
        providerId: 'cohere',
        protocol: AiWireProtocol.cohere,
        baseUrl: 'https://api.cohere.com/v2',
        modelId: 'command-a-03-2025',
      ),
      apiToken: 'cohere-test',
      systemPrompt: 'sys',
      userPrompt: 'hi',
    );
    expect(cohereReply, 'Cohere OK');
  });

  test('AiInferenceRouter respects cloudOnly vs smartHybrid server fallback', () async {
    final store = InMemoryKeyValueStore();
    final repo = AiSettingsRepository(store);
    final backend = _FakeLocalBackend(
      replyText: 'Local Gemma 4 backup',
      installedModels: [
        InstalledLocalModel(
          installationId: 'inst_e2b',
          spec: LocalModelCatalog.fastCreator,
          isActive: true,
          sizeBytes: LocalModelCatalog.fastCreator.sizeBytes,
        ),
      ],
    );
    final localMgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 8 * gb,
          availRamBytes: 4 * gb,
          freeDiskBytes: 20 * gb,
          totalDiskBytes: 128 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Pixel 8',
        ),
      ),
      backend: backend,
      store: store,
    );
    await localMgr.refresh();

    final router = AiInferenceRouter(
      settings: repo,
      byokClient: CloudByokClient(),
      localModels: localMgr,
    );

    // smartHybrid without BYOK auto-activates Local Gemma 4 directly without waiting for server failure.
    final autoLocalRes = await router.complete(
      systemPrompt: 'sys',
      userPrompt: 'hi',
      studioServerCall: () async => throw Exception('Connection refused'),
    );
    expect(autoLocalRes.source, AiExecutionSource.localGemma4);
    expect(autoLocalRes.text, 'Local Gemma 4 backup');
    expect(autoLocalRes.usedFallback, isFalse);

    // cloudOnly: refuses to fall back to local.
    await repo.setRoutingMode(AiRoutingMode.cloudOnly);
    await expectLater(
      () => router.complete(
        systemPrompt: 'sys',
        userPrompt: 'hi',
        studioServerCall: () async => throw Exception('Connection refused'),
      ),
      throwsA(isA<AiRouterUnavailableException>()),
    );
  });

  test('LocalModelManager lifecycle: download, export RAM unload, and uninstall', () async {
    final store = InMemoryKeyValueStore();
    final backend = _FakeLocalBackend(replyText: 'ok');
    final mgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 16 * gb,
          availRamBytes: 10 * gb,
          freeDiskBytes: 40 * gb,
          totalDiskBytes: 256 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Flagship',
        ),
      ),
      backend: backend,
      store: store,
    );
    await mgr.refresh();
    expect(mgr.state.installed, isEmpty);

    await mgr.downloadAndActivate(LocalModelTier.proDirector);
    expect(mgr.state.installState, LocalModelInstallState.ready);
    expect(mgr.state.activeInstalled?.spec.tier, LocalModelTier.proDirector);

    // Unloading for Media3 export frees native model and blocks local generation until finished.
    await mgr.unloadForExport();
    expect(backend.unloaded, isTrue);
    expect(mgr.state.hasUsableLocalModel, isFalse);
    await expectLater(
      () => mgr.generate(systemPrompt: 's', userPrompt: 'u'),
      throwsStateError,
    );

    mgr.markExportFinished();
    expect(mgr.state.hasUsableLocalModel, isTrue);

    await mgr.uninstallTier(LocalModelTier.proDirector);
    expect(mgr.state.installed, isEmpty);
  });

  test('LocalScriptGenerator.generateAutopilotSprint builds full ContentCalendar', () async {
    final store = InMemoryKeyValueStore();
    final repo = AiSettingsRepository(store);
    await repo.setRoutingMode(AiRoutingMode.localOnly);

    final backend = _FakeLocalBackend(
      replyText: jsonEncode({
        'pillars': ['Behind the Scenes', 'Creator Gear'],
        'pieces': [
          {
            'headline': 'Mic Setup Under \$50',
            'platform': 'instagram',
            'contentType': 'reel',
            'pillar': 'Creator Gear',
            'hookCandidates': [
              'Stop scrolling guys',
              'Why your \$50 mic sounds like a \$500 studio',
            ],
            'bodyBeats': ['Clip mic 6 inches from chin', 'Cut room echo with a blanket'],
            'cta': 'Save this audio setup.',
            'caption': 'Audio beats camera quality every time.',
            'hashtags': ['#creator', '#audio'],
          },
        ],
      }),
      installedModels: [
        InstalledLocalModel(
          installationId: 'inst_e2b',
          spec: LocalModelCatalog.fastCreator,
          isActive: true,
          sizeBytes: LocalModelCatalog.fastCreator.sizeBytes,
        ),
      ],
    );
    final localMgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 8 * gb,
          availRamBytes: 4 * gb,
          freeDiskBytes: 20 * gb,
          totalDiskBytes: 128 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Pixel 8',
        ),
      ),
      backend: backend,
      store: store,
    );
    await localMgr.refresh();

    final gen = LocalScriptGenerator(
      AiInferenceRouter(
        settings: repo,
        byokClient: CloudByokClient(),
        localModels: localMgr,
      ),
    );

    final res = await gen.generateAutopilotSprint(
      project: Project(id: 'proj_1', name: '180 Creator Lab'),
      days: 7,
      startDate: DateTime(2026, 12, 20),
      platforms: const ['instagram'],
      goals: const ['Saves'],
      dailyReels: 1,
      dailyCarousels: 0,
      targetReelDurationSec: 45,
    );

    expect(res.calendar.pieces, hasLength(1));
    final brief = PieceBrief.parse(res.calendar.pieces.first.videoScriptOrHooks);
    expect(brief?.spokenHook, 'Why your \$50 mic sounds like a \$500 studio');
    expect(brief?.body, hasLength(2));
  });

  test('LocalDirectorPlanner handles removeSilences, autoCaptions, changeSpeed, and trimClip', () async {
    final store = InMemoryKeyValueStore();
    final repo = AiSettingsRepository(store);
    await repo.setRoutingMode(AiRoutingMode.localOnly);

    final backend = _FakeLocalBackend(
      replyText: jsonEncode({
        'reply': 'Cleaned pauses, added captions, and sped up slightly.',
        'summary': 'Silences removed + captions + 1.2x speed',
        'operations': [
          {'type': 'removeSilences'},
          {'type': 'autoCaptions', 'preset': 'SPOTLIGHT_WORD'},
          {'type': 'changeSpeed', 'speed': 1.2},
        ],
      }),
      installedModels: [
        InstalledLocalModel(
          installationId: 'inst_e4b',
          spec: LocalModelCatalog.proDirector,
          isActive: true,
          sizeBytes: LocalModelCatalog.proDirector.sizeBytes,
        ),
      ],
    );
    final localMgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 16 * gb,
          availRamBytes: 10 * gb,
          freeDiskBytes: 40 * gb,
          totalDiskBytes: 256 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Flagship',
        ),
      ),
      backend: backend,
      store: store,
    );
    await localMgr.refresh();

    final planner = LocalDirectorPlanner(
      AiInferenceRouter(
        settings: repo,
        byokClient: CloudByokClient(),
        localModels: localMgr,
      ),
    );
    final ir = MobileEditIr(
      projectId: 'p1',
      canvas: EditIrCanvas(),
      durationMs: 6000,
      clips: [
        EditIrClip(
          id: 'c1',
          sourceStartMs: 0,
          sourceEndMs: 6000,
          timelineStartMs: 0,
          timelineEndMs: 6000,
        ),
      ],
    );
    final media = MediaAnalysis(
      durationMs: 6000,
      width: 1080,
      height: 1920,
      silences: [SilenceRange(2000, 3000)],
      words: [
        TranscriptWord(text: 'Hello', startMs: 100, endMs: 400),
        TranscriptWord(text: 'creators', startMs: 500, endMs: 900),
      ],
    );

    final res = await planner.plan(
      prompt: 'Remove pauses, add captions, speed up',
      history: const [],
      media: media,
      currentIr: ir,
    );

    expect(res.appliedOperations, hasLength(3));
    expect(res.editIr.clips, hasLength(2));
    expect(res.editIr.captions, isNotEmpty);
    expect(res.editIr.clips.first.speed, 1.2);
  });
}
