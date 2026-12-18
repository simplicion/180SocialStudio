import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import '../config/app_config.dart';
import 'device_capability_service.dart';
import 'local_model_catalog.dart';

/// Represents one installed local tier on disk.
class InstalledLocalModel {
  const InstalledLocalModel({
    required this.installationId,
    required this.spec,
    required this.isActive,
    required this.sizeBytes,
  });

  final String installationId;
  final LocalModelSpec spec;
  final bool isActive;
  final int sizeBytes;
}

/// Abstract seam over the native LiteRT-LM runtime so tests can mock it cleanly.
abstract class LocalLlmBackend {
  Future<void> ensureInitialized();
  Future<List<InstalledLocalModel>> listInstalled();
  Future<void> install(
    LocalModelSpec spec, {
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  });
  Future<void> activate(String installationId);
  Future<void> uninstall(String installationId);
  Future<void> unloadModel();
  Future<String> generateText({
    required LocalModelSpec spec,
    required String systemPrompt,
    required String userPrompt,
    Map<String, Object?>? jsonSchema,
    double temperature = 0.7,
    int maxOutputTokens = 1400,
  });
}

/// Production LiteRT-LM backend backed by `flutter_edge_ai` + `flutter_edge_ai_litertlm`.
class FlutterEdgeAiLitertBackend implements LocalLlmBackend {
  bool _initialized = false;
  Future<void>? _initFuture;
  InferenceModel? _loadedModel;
  String? _loadedModelId;

  // Serialize inference/lifecycle so two concurrent prompts never contend for NPU/GPU memory.
  Future<void> _serial = Future.value();

  Future<T> _runSerial<T>(Future<T> Function() fn) {
    final completer = Completer<T>();
    _serial = _serial.then((_) async {
      try {
        completer.complete(await fn());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  @override
  Future<void> ensureInitialized() {
    if (kIsWeb) {
      throw UnsupportedError('On-device LiteRT-LM models require Android or iOS.');
    }
    if (_initialized) return Future.value();
    return _initFuture ??= FlutterEdgeAi.initialize(
      inferenceEngines: const [LiteRtLmEngine(backendFallback: true)],
    ).then((_) {
      _initialized = true;
    }).catchError((Object e) {
      _initFuture = null;
      throw e;
    });
  }

  @override
  Future<List<InstalledLocalModel>> listInstalled() async {
    if (kIsWeb) return const [];
    await ensureInitialized();
    final infos = await FlutterEdgeAi.listInstallations(
      type: ModelManagementType.inference,
    );
    final out = <InstalledLocalModel>[];
    for (final info in infos) {
      if (info.state == InstallationState.damaged) continue;
      final spec = LocalModelCatalog.matchVariant(
        info.catalogVariant,
        info.displayName,
      );
      if (spec == null) continue;
      out.add(InstalledLocalModel(
        installationId: info.installationId,
        spec: spec,
        isActive: info.isActive,
        sizeBytes: info.sizeBytes ?? spec.sizeBytes,
      ));
    }
    return out;
  }

  @override
  Future<void> install(
    LocalModelSpec spec, {
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  }) async {
    await ensureInitialized();
    final mirrorBase = AppConfig.localModelMirrorBaseUrl
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
    if (mirrorBase.isNotEmpty) {
      final mirrorUrl = '$mirrorBase/${spec.variant.file.installFilename}';
      try {
        final mirrorBuilder = FlutterEdgeAi.installModel(
          modelType: spec.variant.modelType,
          fileType: spec.variant.fileType,
        )
            .fromNetwork(
              mirrorUrl,
              foreground: true,
              filename: spec.variant.file.installFilename,
              expectedSize: spec.sizeBytes,
            )
            .withProgress(onProgress);
        if (cancelToken != null) {
          mirrorBuilder.withCancelToken(cancelToken);
        }
        await mirrorBuilder.install();
        return;
      } on DownloadCancelledException {
        rethrow;
      } catch (_) {
        // Fall through to pinned Hugging Face catalog source.
      }
    }

    final builder = FlutterEdgeAi.installModelFromCatalog(
      spec.variant,
      foreground: true,
    ).withProgress(onProgress);
    if (cancelToken != null) {
      builder.withCancelToken(cancelToken);
    }
    await builder.install();
  }

  @override
  Future<void> activate(String installationId) async {
    await unloadModel();
    await ensureInitialized();
    await FlutterEdgeAi.activateModel(installationId);
  }

  @override
  Future<void> uninstall(String installationId) async {
    await unloadModel();
    await ensureInitialized();
    await FlutterEdgeAi.uninstallModel(installationId);
  }

  @override
  Future<void> unloadModel() async {
    final model = _loadedModel;
    _loadedModel = null;
    _loadedModelId = null;
    if (model != null && !model.isClosed) {
      try {
        await model.close();
      } catch (_) {}
    }
  }

  Future<InferenceModel> _obtainModel(LocalModelSpec spec) async {
    final cached = _loadedModel;
    if (cached != null && !cached.isClosed && _loadedModelId == spec.id) {
      return cached;
    }
    await unloadModel();
    // Keep vision/audio encoders unloaded by default for text/JSON script & director tasks
    // so 8 GB and 16 GB devices preserve maximum memory headroom.
    final model = await FlutterEdgeAi.getActiveModel(
      defaults: spec.variant.runtimeDefaults,
      maxTokens: 4096,
      preferredBackend: PreferredBackend.gpu,
      supportImage: false,
      supportAudio: false,
      maxConcurrentSessions: 1,
    );
    _loadedModel = model;
    _loadedModelId = spec.id;
    return model;
  }

  @override
  Future<String> generateText({
    required LocalModelSpec spec,
    required String systemPrompt,
    required String userPrompt,
    Map<String, Object?>? jsonSchema,
    double temperature = 0.7,
    int maxOutputTokens = 1400,
  }) {
    return _runSerial(() async {
      await ensureInitialized();
      final model = await _obtainModel(spec);
      ResponseFormat? format;
      if (jsonSchema != null) {
        final candidate = ResponseFormat.jsonSchema(jsonSchema, name: 'response');
        if (model.refusalFor(candidate) == null) {
          format = candidate;
        }
      }
      final session = await model.openSession(
        systemInstruction: systemPrompt,
        temperature: temperature,
        maxOutputTokens: maxOutputTokens,
        enableThinking: false,
        responseFormat: format,
      );
      try {
        await session.addQueryChunk(Message.text(text: userPrompt, isUser: true));
        final out = await session.getResponse();
        return out.trim();
      } finally {
        await session.close();
      }
    });
  }
}

/// Helper to pick the best installed tier given device eligibility.
LocalModelTier? pickPreferredInstalledTier(
  List<InstalledLocalModel> installed, {
  LocalModelTier? preferred,
}) {
  if (installed.isEmpty) return null;
  if (preferred != null && installed.any((m) => m.spec.tier == preferred)) {
    return preferred;
  }
  final active = installed.where((m) => m.isActive).firstOrNull;
  if (active != null) return active.spec.tier;
  return installed.first.spec.tier;
}
