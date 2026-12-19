import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart' as edge_ai show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'package:social_studio_mobile/core/native_engine/device_media_handoff_service.dart';
import 'package:social_studio_mobile/core/storage/key_value_store.dart';
import 'package:social_studio_mobile/data/models/vault_item.dart';
import 'package:social_studio_mobile/features/command_center/channel_analytics_sheet.dart';
import 'package:social_studio_mobile/features/info/more_info_screen.dart';
import 'package:social_studio_mobile/features/library/vault_provider.dart';
import 'package:social_studio_mobile/features/studio/teleprompter_setup_sheet.dart';

import '../support/app_harness.dart';
import '../support/fixtures.dart';

class _MemStore implements KeyValueStore {
  final Map<String, String> data = {};
  @override
  Future<void> delete(String key) async => data.remove(key);
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

DeviceCapabilityService _fakeCapService() => DeviceCapabilityService(
      fetcher: () async => const DeviceCapabilities(
        platform: 'android',
        totalRamBytes: 16 * 1024 * 1024 * 1024,
        availRamBytes: 8 * 1024 * 1024 * 1024,
        freeDiskBytes: 25 * 1024 * 1024 * 1024,
        totalDiskBytes: 128 * 1024 * 1024 * 1024,
        lowMemory: false,
        abis: ['arm64-v8a'],
        deviceModel: 'Pixel Pro',
      ),
    );

class _FakeLocalBackend implements LocalLlmBackend {
  InstalledLocalModel? installedModel;
  String reply = '{"ok":true}';

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<void> activate(String installationId) async {}

  @override
  Future<String> generateText({
    required LocalModelSpec spec,
    required String systemPrompt,
    required String userPrompt,
    Map<String, Object?>? jsonSchema,
    double temperature = 0.7,
    int maxOutputTokens = 1400,
  }) async =>
      reply;

  @override
  Future<void> install(
    LocalModelSpec spec, {
    required void Function(int percent) onProgress,
    edge_ai.CancelToken? cancelToken,
  }) async {
    onProgress(50);
    onProgress(100);
    installedModel = InstalledLocalModel(
      spec: spec,
      installationId: spec.id,
      isActive: true,
      sizeBytes: spec.sizeBytes,
    );
  }

  @override
  Future<List<InstalledLocalModel>> listInstalled() async =>
      installedModel != null ? [installedModel!] : [];

  @override
  Future<void> uninstall(String installationId) async => installedModel = null;

  @override
  Future<void> unloadModel() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Local AI auto-activates after download and prioritizes BYOK when connected', () async {
    final store = _MemStore();
    final settings = AiSettingsRepository(store);
    final backend = _FakeLocalBackend()..reply = 'Generated via Local Gemma 4';
    final manager = LocalModelManager(
      capabilityService: _fakeCapService(),
      backend: backend,
      store: store,
    );
    final router = AiInferenceRouter(
      settings: settings,
      byokClient: CloudByokClient(),
      localModels: manager,
    );

    expect(router.shouldUseDirectLocalOrByok, isFalse);

    // Download Local AI -> should auto-enable routing with zero extra toggle!
    await manager.downloadAndActivate(LocalModelTier.fastCreator);
    expect(manager.state.hasUsableLocalModel, isTrue);
    expect(router.shouldUseDirectLocalOrByok, isTrue);

    var serverCalled = false;
    final res = await router.complete(
      systemPrompt: 'sys',
      userPrompt: 'usr',
      studioServerCall: () async {
        serverCalled = true;
        return 'Server reply';
      },
    );
    expect(serverCalled, isFalse);
    expect(res.source, AiExecutionSource.localGemma4);
    expect(res.text, 'Generated via Local Gemma 4');

    // Connect a verified BYOK key -> prioritizes BYOK over Local
    const cfg = CloudByokConfig(
      providerId: 'openai',
      protocol: AiWireProtocol.openAiCompatible,
      baseUrl: 'https://api.openai.com/v1',
      modelId: 'gpt-4o-mini',
    );
    final fp = AiConnectionTester.fingerprintFor(config: cfg, apiToken: 'sk-test-token');
    await settings.connectAndSave(
      config: cfg,
      apiToken: 'sk-test-token',
      proof: VerifiedConnectionProof(
        fingerprint: fp,
        verifiedAtIso: DateTime.now().toUtc().toIso8601String(),
        latencyMs: 120,
        sampleReply: 'ok',
      ),
    );
    expect(settings.state.isByokConnected, isTrue);
    expect(router.shouldUseDirectLocalOrByok, isTrue);
  });

  test('DeviceMediaHandoffService setKeepScreenOn safely communicates on device channel', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.workspace180.socialmanager/device'), (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('com.workspace180.socialmanager/device'), null);
    });

    await DeviceMediaHandoffService.setKeepScreenOn(true);
    await DeviceMediaHandoffService.setKeepScreenOn(false);
    expect(calls.length, 2);
    expect(calls[0].method, 'setKeepScreenOn');
    expect((calls[0].arguments as Map)['enabled'], isTrue);
    expect((calls[1].arguments as Map)['enabled'], isFalse);
  });

  testWidgets('TeleprompterSetupSheet removes Folder Color picker and YouTube Reel example clutter', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultFoldersProvider.overrideWith(() => _StaticFolders([
                VaultFolder(id: 'f1', name: 'Launch Takes', createdAt: DateTime(2026)),
              ])),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showTeleprompterSetupSheet(context, projectId: 'p1'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Teleprompter Camera'), findsOneWidget);
    expect(find.text('New Folder'), findsOneWidget);
    expect(find.text('Existing Folder'), findsOneWidget);
    expect(find.textContaining('Folder Color'), findsNothing);
    expect(find.textContaining('YouTube Reel'), findsNothing);
    expect(find.textContaining('Shoot takes, scroll script'), findsNothing);
  });

  testWidgets('MoreInfoScreen supports live search, category filter chips, and topic highlight', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MoreInfoScreen(initialTopicId: 'competitor_analyzer'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('More Info'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Competitor Watch & Counter-Scripts'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Competitor Watch & Counter-Scripts'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Gemma');
    await tester.pump();
    expect(find.text('Hybrid AI Routing (BYOK + Local Gemma 4)'), findsOneWidget);
    expect(find.text('What Instagram Rewards'), findsNothing);
  });

  appTest('LibraryScreen displays 4-column monochrome folder grid, full-screen folder view without bottom nav, and video export options', (tester) async {
    final defaultFolder = VaultFolder(id: 'f0', name: 'Mono Check');
    expect(defaultFolder.colorValue, 0xFF18181B);

    final h = await pumpApp(tester, seededBackend(), location: '/library');
    late VaultFolder created;
    for (var i = 1; i <= 4; i++) {
      final f = await h.container.read(vaultFoldersProvider.notifier).createFolder(name: 'Folder $i');
      if (i == 1) created = f;
    }
    await h.container.read(vaultItemsProvider.notifier).addItem(
          folderId: created.id,
          name: 'Take 1.mp4',
          type: VaultItemType.video,
          localPath: '/tmp/take1.mp4',
        );
    await settle(tester);

    expect(find.text('Folder 1'), findsOneWidget);
    expect(find.text('Folder 4'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.longPress(find.text('Folder 1'));
    await settle(tester);
    expect(find.text('Shoot with Teleprompter'), findsOneWidget);
    expect(find.text('Rename Folder'), findsOneWidget);
    Navigator.of(tester.element(find.text('Rename Folder'))).pop();
    await settle(tester);

    // Entering a folder switches to full-screen view (no bottom NavigationBar, no Vault Root)
    await tester.tap(find.text('Folder 1'));
    await settle(tester);
    expect(find.text('Vault Root'), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Take 1.mp4'), findsOneWidget);

    // Tapping video item shows Open in Instagram Edits & Share / Open in Other App
    await tester.tap(find.text('Take 1.mp4'));
    await settle(tester);
    expect(find.text('Open in Instagram Edits'), findsOneWidget);
    expect(find.text('Share / Open in Other App'), findsOneWidget);
  });

  appTest('Home screen hides Overview, In progress, and hardcoded 12 days left text', (tester) async {
    await pumpApp(tester, seededBackend(), location: '/home');
    await settle(tester);

    expect(find.text('Overview'), findsNothing);
    expect(find.text('In progress'), findsNothing);
    expect(find.textContaining('12 days left'), findsNothing);
  });

  appTest('ChannelAnalyticsSheet shows clean disconnected state and /command-center redirects to analytics', (tester) async {
    final b = seededBackend()
      ..json('GET', '$sm/projects/:id/analytics', {'success': true, 'analytics': {'postsPublished': 0}})
      ..json('GET', '$sm/platform-team/:platform/overview', {
        'success': true,
        'data': {'platform': 'instagram', 'connected': false, 'accounts': []},
      });
    await pumpApp(tester, b, location: '/command-center');
    await settle(tester);

    // Redirected from legacy Command Center into merged Analytics
    expect(find.text('Analytics'), findsWidgets);

    final ctx = tester.element(find.byType(Scaffold).last);
    showChannelAnalyticsSheet(
      ctx,
      platform: 'instagram',
      projectId: 'p1',
      projectName: 'Demo Brand',
    );
    await settle(tester);

    expect(find.text('Instagram'), findsWidgets);
    expect(find.text('No Instagram account connected'), findsOneWidget);
    expect(find.text('Connect Instagram'), findsOneWidget);
    expect(find.text('24h AI Agent'), findsNothing);
  });
}

class _StaticFolders extends VaultFoldersNotifier {
  _StaticFolders(this._folders);
  final List<VaultFolder> _folders;
  @override
  Future<List<VaultFolder>> build() async => _folders;
}
