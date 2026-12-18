import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:social_studio_mobile/core/ai/ai_connection_tester.dart';
import 'package:social_studio_mobile/core/ai/ai_settings_repository.dart';
import 'package:social_studio_mobile/core/ai/cloud_byok_client.dart';
import 'package:social_studio_mobile/core/ai/device_capability_service.dart';
import 'package:social_studio_mobile/core/ai/local_litert_engine.dart';
import 'package:social_studio_mobile/core/ai/local_model_catalog.dart';
import 'package:social_studio_mobile/core/ai/local_model_manager.dart';
import 'package:social_studio_mobile/core/providers.dart';
import 'package:social_studio_mobile/core/storage/key_value_store.dart';
import 'package:social_studio_mobile/features/ai/local_ai_onboarding_sheet.dart';
import 'package:social_studio_mobile/features/director/ai_director_service.dart';
import 'package:social_studio_mobile/features/settings/ai_provider_config_sheet.dart';
import 'package:social_studio_mobile/features/studio/timeline_ops.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);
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

class _NoopLocalBackend implements LocalLlmBackend {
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
  }) async =>
      '';
  @override
  Future<void> install(
    LocalModelSpec spec, {
    required void Function(int percent) onProgress,
    cancelToken,
  }) async {}
  @override
  Future<List<InstalledLocalModel>> listInstalled() async => const [];
  @override
  Future<void> uninstall(String installationId) async {}
  @override
  Future<void> unloadModel() async {}
}

void main() {
  testWidgets('AiProviderConfigSheet gates Connect & Save behind passing Test Connection', (tester) async {
    var shouldPass = false;
    final dio = Dio()
      ..httpClientAdapter = _StubAdapter((_) async {
        if (!shouldPass) {
          return ResponseBody.fromString(
            jsonEncode({'error': {'message': 'Bad API token'}}),
            401,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        return ResponseBody.fromString(
          jsonEncode({
            'choices': [
              {'message': {'content': 'OK'}},
            ],
          }),
          200,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      });

    final client = CloudByokClient(dio: dio);
    final store = InMemoryKeyValueStore();
    final repo = AiSettingsRepository(store);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyValueStoreProvider.overrideWithValue(store),
          cloudByokClientProvider.overrideWithValue(client),
          aiConnectionTesterProvider.overrideWithValue(AiConnectionTester(client)),
          aiSettingsRepositoryProvider.overrideWith((_) => repo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AiProviderConfigSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Save button starts disabled.
    FilledButton saveBtn() =>
        tester.widget<FilledButton>(find.byKey(const Key('ai.config.saveBtn')));
    expect(saveBtn().onPressed, isNull);

    // Enter failing token and tap Test Connection.
    await tester.enterText(find.byKey(const Key('ai.config.token')), 'sk-invalid');
    await tester.tap(find.byKey(const Key('ai.config.testBtn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai.config.testError')), findsOneWidget);
    expect(find.textContaining('Bad API token'), findsOneWidget);
    expect(saveBtn().onPressed, isNull);
    expect(repo.state.isByokConnected, isFalse);

    // Fix token, pass test -> Save unlocks.
    shouldPass = true;
    await tester.enterText(find.byKey(const Key('ai.config.token')), 'sk-valid');
    await tester.tap(find.byKey(const Key('ai.config.testBtn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai.config.testSuccess')), findsOneWidget);
    expect(saveBtn().onPressed, isNotNull);

    // Editing model resets verification and locks Save again.
    await tester.enterText(find.byKey(const Key('ai.config.model')), 'gpt-4.1');
    await tester.pumpAndSettle();
    expect(saveBtn().onPressed, isNull);

    // Re-test and save.
    await tester.tap(find.byKey(const Key('ai.config.testBtn')));
    await tester.pumpAndSettle();
    expect(saveBtn().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('ai.config.saveBtn')));
    await tester.pumpAndSettle();

    expect(repo.state.isByokConnected, isTrue);
    expect(repo.state.connectedConfig?.modelId, 'gpt-4.1');
  });

  testWidgets('LocalAiOnboardingSheet recommends E2B and locks E4B on 8 GB phones', (tester) async {
    const gb = 1024 * 1024 * 1024;
    final store = InMemoryKeyValueStore();
    final mgr = LocalModelManager(
      capabilityService: DeviceCapabilityService(
        fetcher: () async => const DeviceCapabilities(
          platform: 'android',
          totalRamBytes: 8 * gb,
          availRamBytes: 4 * gb,
          freeDiskBytes: 25 * gb,
          totalDiskBytes: 128 * gb,
          lowMemory: false,
          abis: ['arm64-v8a'],
          deviceModel: 'Galaxy 8GB',
        ),
      ),
      backend: _NoopLocalBackend(),
      store: store,
    );
    await mgr.refresh();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localModelManagerProvider.overrideWith((_) => mgr),
        ],
        child: const MaterialApp(
          home: Scaffold(body: LocalAiOnboardingSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Fast Creator • Gemma 4 E2B'), findsOneWidget);
    expect(find.textContaining('Pro Director • Gemma 4 E4B'), findsOneWidget);
    expect(find.text('RECOMMENDED'), findsOneWidget);
    expect(find.text('INELIGIBLE'), findsOneWidget);
  });

  test('DirectorResponse treats local_gemma4 and byok as real AI badges, not deterministic rule fallbacks', () {
    final ir = TimelineOps.initial(projectId: 'p1', durationMs: 4000, width: 1080, height: 1920);
    final localResp = DirectorResponse(
      plannerSource: 'local_gemma4',
      plannerReason: 'Local • Gemma 4 E4B',
      summary: 'Added zoom',
      reply: 'Added zoom',
      operations: const [],
      appliedOperations: const ['Added zoom'],
      rejectedOperations: const [],
      warnings: const [],
      requiresConfirmation: false,
      editIrJson: ir.toJson(),
      editIr: ir,
      fallbackCode: 'local_fallback',
      fallbackReason: 'Server offline',
    );
    expect(localResp.isLocalLlm, isTrue);
    expect(localResp.hasCustomAiBadge, isTrue);
    expect(localResp.isFallback, isFalse);
  });
}
