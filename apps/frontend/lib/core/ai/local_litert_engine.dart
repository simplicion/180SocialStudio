import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_edge_ai/flutter_edge_ai.dart' hide CancelToken;
import 'package:flutter_edge_ai/flutter_edge_ai.dart' as edge_ai show CancelToken;
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:path_provider/path_provider.dart';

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
    edge_ai.CancelToken? cancelToken,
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
///
/// Uses a direct byte-resumable HTTP Range downloader (`Dio`) instead of
/// `background_downloader`'s 9-minute WorkManager slice loop (which drops weak-ETag
/// Hugging Face downloads and can exhaust mobile data or crash on Android 14/15).
class FlutterEdgeAiLitertBackend implements LocalLlmBackend {
  FlutterEdgeAiLitertBackend({Dio? http})
      : _dio = http ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(minutes: 5),
              followRedirects: true,
              maxRedirects: 8,
            ));

  final Dio _dio;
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

  List<String> _candidateUrls(LocalModelSpec spec) {
    final mirrorBase = AppConfig.localModelMirrorBaseUrl
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
    final hfUrl =
        'https://huggingface.co/${spec.variant.file.repo}/resolve/${spec.variant.file.revision}/${spec.variant.file.path}';
    return [
      if (mirrorBase.isNotEmpty) '$mirrorBase/${spec.variant.file.installFilename}',
      hfUrl,
    ];
  }

  @override
  Future<void> install(
    LocalModelSpec spec, {
    required void Function(int percent) onProgress,
    edge_ai.CancelToken? cancelToken,
  }) async {
    await ensureInitialized();
    cancelToken?.throwIfCancelled();

    final supportDir = await getApplicationSupportDirectory();
    final downloadDir = Directory(
      '${supportDir.path}${Platform.pathSeparator}local_models${Platform.pathSeparator}downloads',
    );
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }

    final finalFile = File(
      '${downloadDir.path}${Platform.pathSeparator}${spec.variant.file.installFilename}',
    );
    final partFile = File('${finalFile.path}.part');
    final expectedSize = spec.variant.file.sizeBytes;

    // 1. Download into a resumable .part file if not already complete on disk.
    final alreadyComplete = await finalFile.exists() &&
        (expectedSize <= 0 || await finalFile.length() == expectedSize);

    if (!alreadyComplete) {
      await _downloadWithRangeResume(
        urls: _candidateUrls(spec),
        partFile: partFile,
        finalFile: finalFile,
        expectedSize: expectedSize,
        onProgress: (pct) => onProgress(pct.clamp(0, 96)),
        cancelToken: cancelToken,
      );
    } else {
      onProgress(96);
    }

    cancelToken?.throwIfCancelled();

    // 2. Register and verify the local artifact with LiteRT-LM V2 storage.
    onProgress(97);
    final builder = FlutterEdgeAi.installModel(
      modelType: spec.variant.modelType,
      fileType: spec.variant.fileType,
    )
        .fromFile(finalFile.path)
        .withProgress((p) {
          final mapped = 97 + ((p.clamp(0, 100) * 3) ~/ 100);
          onProgress(mapped.clamp(97, 100));
        });
    if (cancelToken != null) {
      builder.withCancelToken(cancelToken);
    }
    await builder.install();
    onProgress(100);

    // Clean up temporary staging file now that V2 storage owns the verified bundle.
    try {
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
    } catch (_) {}
  }

  Future<void> _downloadWithRangeResume({
    required List<String> urls,
    required File partFile,
    required File finalFile,
    required int expectedSize,
    required void Function(int percent) onProgress,
    edge_ai.CancelToken? cancelToken,
  }) async {
    Object? lastError;

    for (final url in urls) {
      cancelToken?.throwIfCancelled();

      // Allow up to 3 transparent resume attempts per mirror on transient network blips.
      for (var attempt = 0; attempt < 3; attempt++) {
        cancelToken?.throwIfCancelled();
        final dioCancel = CancelToken();
        StreamSubscription<void>? cancelPoll;
        if (cancelToken != null) {
          cancelPoll = Stream<void>.periodic(const Duration(milliseconds: 250)).listen((_) {
            if (cancelToken.isCancelled && !dioCancel.isCancelled) {
              dioCancel.cancel('Cancelled by user');
            }
          });
        }

        RandomAccessFile? raf;
        try {
          var existingBytes = await partFile.exists() ? await partFile.length() : 0;
          if (expectedSize > 0 && existingBytes > expectedSize) {
            await partFile.delete();
            existingBytes = 0;
          }

          if (expectedSize > 0 && existingBytes == expectedSize) {
            await partFile.rename(finalFile.path);
            return;
          }

          final headers = <String, dynamic>{
            if (existingBytes > 0) 'Range': 'bytes=$existingBytes-',
          };

          final response = await _dio.get<ResponseBody>(
            url,
            cancelToken: dioCancel,
            options: Options(
              responseType: ResponseType.stream,
              headers: headers,
              validateStatus: (s) => s != null && (s == 200 || s == 206 || s == 416),
            ),
          );

          final statusCode = response.statusCode ?? 0;
          if (statusCode == 416 && expectedSize > 0 && existingBytes >= expectedSize) {
            await partFile.rename(finalFile.path);
            return;
          }

          // If server ignored Range and returned 200 OK, start clean from byte 0.
          final isResume = statusCode == 206 && existingBytes > 0;
          var downloaded = isResume ? existingBytes : 0;

          final contentLength = int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
          final totalBytes = expectedSize > 0
              ? expectedSize
              : (isResume ? existingBytes + contentLength : contentLength);

          raf = await partFile.open(mode: isResume ? FileMode.append : FileMode.write);
          var lastReportedPct = totalBytes > 0 ? ((downloaded * 100) ~/ totalBytes).clamp(0, 99) : 0;
          onProgress(lastReportedPct);

          final stream = response.data?.stream;
          if (stream == null) {
            throw StateError('Empty response stream from model host');
          }

          await for (final chunk in stream) {
            cancelToken?.throwIfCancelled();
            await raf.writeFrom(chunk);
            downloaded += chunk.length;
            if (totalBytes > 0) {
              final pct = ((downloaded * 100) ~/ totalBytes).clamp(0, 99);
              if (pct != lastReportedPct) {
                lastReportedPct = pct;
                onProgress(pct);
              }
            }
          }
          await raf.close();
          raf = null;

          if (expectedSize > 0 && downloaded < expectedSize) {
            lastError = StateError(
              'Download interrupted at ${(downloaded / (1024 * 1024)).toStringAsFixed(0)} MB / ${(expectedSize / (1024 * 1024)).toStringAsFixed(0)} MB.',
            );
            continue;
          }

          if (await finalFile.exists()) {
            await finalFile.delete();
          }
          await partFile.rename(finalFile.path);
          return;
        } on DioException catch (e) {
          if (CancelToken.isCancel(e) || cancelToken?.isCancelled == true) {
            cancelToken?.throwIfCancelled();
            rethrow;
          }
          final status = e.response?.statusCode;
          debugPrint('[LocalLitertEngine] Download error from $url (HTTP $status): ${e.message}');
          lastError = e;
          if (status == 404 || status == 403 || status == 401) break;
          await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
        } on DownloadCancelledException {
          rethrow;
        } catch (e) {
          debugPrint('[LocalLitertEngine] Unexpected download error from $url: $e');
          lastError = e;
          await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
        } finally {
          await cancelPoll?.cancel();
          try {
            await raf?.close();
          } catch (_) {}
        }
      }
    }

    throw lastError ?? StateError('Failed to download ${finalFile.path}');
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
