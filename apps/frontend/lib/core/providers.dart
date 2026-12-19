import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/content_calendar.dart';
import '../data/models/trend_report.dart';
import '../features/director/ai_director_service.dart';
import '../features/director/local_director_planner.dart';
import '../features/director/vision_service.dart';
import 'ai/ai_connection_tester.dart';
import 'ai/ai_inference_router.dart';
import 'ai/ai_settings_repository.dart';
import 'ai/cloud_byok_client.dart';
import 'ai/device_capability_service.dart';
import 'ai/local_litert_engine.dart';
import 'ai/local_model_manager.dart';
import 'ai/local_script_generator.dart';
import 'network/api_client.dart';
import 'network/audio_transcription_service.dart';
import 'network/device_registration.dart';
import 'network/social_api_client.dart';
import 'offline/outbox.dart';
import 'routing/deep_links.dart';
import 'storage/key_value_store.dart';
import 'storage/token_store.dart';

/// Overridden in tests with [InMemoryKeyValueStore].
final keyValueStoreProvider = Provider<KeyValueStore>((ref) => SecureKeyValueStore());

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore(ref.watch(keyValueStoreProvider)));

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(tokens: ref.watch(tokenStoreProvider)));

final outboxStorageProvider = Provider<OutboxStorage>((ref) => kIsWeb ? MemoryOutboxStorage() : FileOutboxStorage());

/// The signed-in user id, published by the session controller for the outbox.
final currentUserIdProvider = StateProvider<String?>((ref) => null);

final outboxProvider = ChangeNotifierProvider<Outbox>((ref) {
  final api = ref.watch(apiClientProvider);
  final outbox = Outbox(
    api: api,
    storage: ref.watch(outboxStorageProvider),
    currentUserId: () => ref.read(currentUserIdProvider),
  );
  api.onReachability = outbox.reportReachable;
  outbox.init();
  return outbox;
});

final deviceRegistrationProvider =
    Provider<DeviceRegistration>((ref) => DeviceRegistration(ref.watch(apiClientProvider)));

final socialApiProvider = Provider<SocialApi>((ref) => SocialApi(
      ref.watch(apiClientProvider),
      // `.notifier`: the API needs the outbox instance, not a rebuild on every sync-state change
      // (that reloaded every screen whenever the device went on/offline).
      outbox: ref.watch(outboxProvider.notifier),
      device: ref.watch(deviceRegistrationProvider),
    ));

final transcriptionServiceProvider = Provider<AudioTranscriptionService>(
    (ref) => AudioTranscriptionService(ref.watch(apiClientProvider), ref.watch(deviceRegistrationProvider)));

final shotLogServiceProvider = Provider<ShotLogService>(
    (ref) => ShotLogService(ref.watch(apiClientProvider), ref.watch(deviceRegistrationProvider)));

final deviceCapabilityServiceProvider = Provider<DeviceCapabilityService>(
    (ref) => DeviceCapabilityService());

final localLlmBackendProvider = Provider<LocalLlmBackend>(
    (ref) => FlutterEdgeAiLitertBackend());

final localModelManagerProvider = ChangeNotifierProvider<LocalModelManager>((ref) {
  final mgr = LocalModelManager(
    capabilityService: ref.watch(deviceCapabilityServiceProvider),
    backend: ref.watch(localLlmBackendProvider),
    store: ref.watch(keyValueStoreProvider),
  );
  return mgr;
});

final cloudByokClientProvider = Provider<CloudByokClient>((ref) => CloudByokClient());

final aiConnectionTesterProvider = Provider<AiConnectionTester>(
    (ref) => AiConnectionTester(ref.watch(cloudByokClientProvider)));

final aiSettingsRepositoryProvider = ChangeNotifierProvider<AiSettingsRepository>((ref) {
  final repo = AiSettingsRepository(ref.watch(keyValueStoreProvider));
  repo.load();
  return repo;
});

final aiInferenceRouterProvider = Provider<AiInferenceRouter>((ref) {
  // Watch settings & local models so downstream services stay updated on state changes.
  final settings = ref.watch(aiSettingsRepositoryProvider);
  final localModels = ref.watch(localModelManagerProvider);
  return AiInferenceRouter(
    settings: settings,
    byokClient: ref.watch(cloudByokClientProvider),
    localModels: localModels,
  );
});

final localScriptGeneratorProvider = Provider<LocalScriptGenerator>(
    (ref) => LocalScriptGenerator(ref.watch(aiInferenceRouterProvider)));

final localDirectorPlannerProvider = Provider<LocalDirectorPlanner>(
    (ref) => LocalDirectorPlanner(ref.watch(aiInferenceRouterProvider)));

/// Stores locally generated Trend Lab reports (BYOK or Local Gemma 4 fallback).
final localTrendReportsProvider =
    StateProvider<Map<String, TrendReportJob>>((ref) => const {});

/// Stores locally generated Trend Lab scripts (BYOK or Local Gemma 4 fallback).
final localTrendScriptsProvider =
    StateProvider<Map<String, TrendScriptJob>>((ref) => const {});

/// Stores locally generated Autopilot sprint calendars (BYOK or Local Gemma 4 fallback).
final localCalendarsProvider =
    StateProvider<Map<String, ContentCalendar>>((ref) => const {});

final aiDirectorServiceProvider = Provider<AiDirectorService>((ref) => AiDirectorService(
      ref.watch(apiClientProvider),
      ref.watch(deviceRegistrationProvider),
      settings: ref.watch(aiSettingsRepositoryProvider),
      localModels: ref.watch(localModelManagerProvider),
      localPlanner: ref.watch(localDirectorPlannerProvider),
    ));

final deepLinksProvider = Provider<DeepLinkService>((ref) {
  final s = DeepLinkService();
  ref.onDispose(s.dispose);
  return s;
});
