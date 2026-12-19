import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart' show CancelToken, DownloadCancelledException;

import '../storage/key_value_store.dart';
import 'device_capability_service.dart';
import 'local_litert_engine.dart';
import 'local_model_catalog.dart';

enum LocalModelInstallState {
  idle,
  downloading,
  ready,
  error,
}

class LocalModelState {
  const LocalModelState({
    this.eligibility,
    this.checkingEligibility = false,
    this.installed = const [],
    this.selectedTier,
    this.installState = LocalModelInstallState.idle,
    this.downloadingTier,
    this.downloadPercent = 0,
    this.errorMessage,
    this.exportBusy = false,
  });

  final DeviceEligibilityReport? eligibility;
  final bool checkingEligibility;
  final List<InstalledLocalModel> installed;
  final LocalModelTier? selectedTier;
  final LocalModelInstallState installState;
  final LocalModelTier? downloadingTier;
  final int downloadPercent;
  final String? errorMessage;
  final bool exportBusy;

  InstalledLocalModel? get activeInstalled {
    if (installed.isEmpty) return null;
    if (selectedTier != null) {
      final match = installed.where((m) => m.spec.tier == selectedTier).firstOrNull;
      if (match != null) return match;
    }
    return installed.where((m) => m.isActive).firstOrNull ?? installed.first;
  }

  bool isTierInstalled(LocalModelTier tier) =>
      installed.any((m) => m.spec.tier == tier);

  bool get hasUsableLocalModel => activeInstalled != null && !exportBusy;

  LocalModelState copyWith({
    DeviceEligibilityReport? eligibility,
    bool? checkingEligibility,
    List<InstalledLocalModel>? installed,
    LocalModelTier? selectedTier,
    bool clearSelectedTier = false,
    LocalModelInstallState? installState,
    LocalModelTier? downloadingTier,
    bool clearDownloadingTier = false,
    int? downloadPercent,
    String? errorMessage,
    bool clearError = false,
    bool? exportBusy,
  }) {
    return LocalModelState(
      eligibility: eligibility ?? this.eligibility,
      checkingEligibility: checkingEligibility ?? this.checkingEligibility,
      installed: installed ?? this.installed,
      selectedTier: clearSelectedTier ? null : (selectedTier ?? this.selectedTier),
      installState: installState ?? this.installState,
      downloadingTier: clearDownloadingTier ? null : (downloadingTier ?? this.downloadingTier),
      downloadPercent: downloadPercent ?? this.downloadPercent,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      exportBusy: exportBusy ?? this.exportBusy,
    );
  }
}

/// Manages device eligibility, model download/activation/deletion, and Media3 RAM handoff.
class LocalModelManager extends ChangeNotifier {
  LocalModelManager({
    required DeviceCapabilityService capabilityService,
    required LocalLlmBackend backend,
    required KeyValueStore store,
  })  : _capabilityService = capabilityService,
        _backend = backend,
        _store = store;

  static const _onboardingPromptedKey = 'local_ai_onboarding_prompted_v1';
  static const _selectedTierKey = 'local_ai_selected_tier_v1';

  final DeviceCapabilityService _capabilityService;
  final LocalLlmBackend _backend;
  final KeyValueStore _store;

  LocalModelState _state = const LocalModelState();
  LocalModelState get state => _state;

  CancelToken? _cancelToken;
  bool _initialized = false;

  void _setState(LocalModelState next) {
    _state = next;
    notifyListeners();
  }

  Future<void> refresh({bool forceEligibility = false}) async {
    if (_state.checkingEligibility && !forceEligibility) return;
    _setState(_state.copyWith(checkingEligibility: true, clearError: true));
    try {
      final report = await _capabilityService.evaluate();
      List<InstalledLocalModel> installed = const [];
      if (report.hasAnyEligibleTier) {
        try {
          installed = await _backend.listInstalled();
        } catch (e) {
          debugPrint('[LocalModelManager] listInstalled skipped: $e');
        }
      }
      final savedTierRaw = await _store.read(_selectedTierKey);
      final savedTier = savedTierRaw == LocalModelTier.proDirector.name
          ? LocalModelTier.proDirector
          : savedTierRaw == LocalModelTier.fastCreator.name
              ? LocalModelTier.fastCreator
              : null;
      final activeTier = pickPreferredInstalledTier(installed, preferred: savedTier);

      _setState(_state.copyWith(
        eligibility: report,
        checkingEligibility: false,
        installed: installed,
        selectedTier: activeTier,
        clearSelectedTier: activeTier == null,
        installState: installed.isNotEmpty
            ? LocalModelInstallState.ready
            : (_state.installState == LocalModelInstallState.downloading
                ? LocalModelInstallState.downloading
                : LocalModelInstallState.idle),
      ));
      _initialized = true;
    } catch (e) {
      _setState(_state.copyWith(
        checkingEligibility: false,
        errorMessage: 'Failed to check device eligibility: $e',
      ));
    }
  }

  Future<bool> shouldShowPostInstallPopup() async {
    final alreadyPrompted = await _store.read(_onboardingPromptedKey);
    if (alreadyPrompted == '1') return false;
    if (!_initialized || _state.eligibility == null) {
      await refresh();
    }
    if (_state.installed.isNotEmpty) {
      await markOnboardingPrompted();
      return false;
    }
    return _state.eligibility?.hasAnyEligibleTier ?? false;
  }

  Future<void> markOnboardingPrompted() => _store.write(_onboardingPromptedKey, '1');

  Future<void> downloadAndActivate(LocalModelTier tier) async {
    if (_state.installState == LocalModelInstallState.downloading) return;
    final report = _state.eligibility ?? await _capabilityService.evaluate();
    final elig = report.forTier(tier);
    if (!elig.eligible) {
      _setState(_state.copyWith(
        eligibility: report,
        installState: LocalModelInstallState.error,
        errorMessage: elig.reason ?? 'This device is not eligible for ${LocalModelCatalog.byTier(tier).modelLabel}.',
      ));
      return;
    }

    final spec = LocalModelCatalog.byTier(tier);
    final token = CancelToken();
    _cancelToken = token;
    _setState(_state.copyWith(
      eligibility: report,
      installState: LocalModelInstallState.downloading,
      downloadingTier: tier,
      downloadPercent: 0,
      clearError: true,
    ));

    try {
      await _backend.install(
        spec,
        cancelToken: token,
        onProgress: (p) {
          final clamped = p.clamp(0, 100);
          if (clamped != _state.downloadPercent ||
              _state.installState != LocalModelInstallState.downloading) {
            _setState(_state.copyWith(
              downloadPercent: clamped,
            ));
          }
        },
      );
      await _store.write(_selectedTierKey, tier.name);
      await markOnboardingPrompted();
      final installed = await _backend.listInstalled();
      _cancelToken = null;
      _setState(_state.copyWith(
        installed: installed,
        selectedTier: tier,
        installState: LocalModelInstallState.ready,
        clearDownloadingTier: true,
        downloadPercent: 100,
        clearError: true,
      ));
    } on DownloadCancelledException {
      _cancelToken = null;
      _setState(_state.copyWith(
        installState: _state.installed.isNotEmpty
            ? LocalModelInstallState.ready
            : LocalModelInstallState.idle,
        clearDownloadingTier: true,
        downloadPercent: 0,
      ));
    } catch (e) {
      _cancelToken = null;
      _setState(_state.copyWith(
        installState: LocalModelInstallState.error,
        clearDownloadingTier: true,
        errorMessage: _friendlyInstallError(e),
      ));
    }
  }

  void cancelDownload() {
    _cancelToken?.cancel('Cancelled by user');
    _cancelToken = null;
  }

  Future<void> switchActiveTier(LocalModelTier tier) async {
    final match = _state.installed.where((m) => m.spec.tier == tier).firstOrNull;
    if (match == null) return;
    await _backend.activate(match.installationId);
    await _store.write(_selectedTierKey, tier.name);
    final installed = await _backend.listInstalled();
    _setState(_state.copyWith(
      installed: installed,
      selectedTier: tier,
      installState: LocalModelInstallState.ready,
      clearError: true,
    ));
  }

  Future<void> uninstallTier(LocalModelTier tier) async {
    final match = _state.installed.where((m) => m.spec.tier == tier).firstOrNull;
    if (match == null) return;
    await _backend.uninstall(match.installationId);
    final installed = await _backend.listInstalled();
    final nextTier = pickPreferredInstalledTier(installed);
    if (nextTier == null) {
      await _store.delete(_selectedTierKey);
    } else {
      await _store.write(_selectedTierKey, nextTier.name);
    }
    _setState(_state.copyWith(
      installed: installed,
      selectedTier: nextTier,
      clearSelectedTier: nextTier == null,
      installState: installed.isNotEmpty
          ? LocalModelInstallState.ready
          : LocalModelInstallState.idle,
    ));
  }

  /// Releases native LLM RAM before Media3 Transformer begins a heavy video render.
  Future<void> unloadForExport() async {
    _setState(_state.copyWith(exportBusy: true));
    await _backend.unloadModel();
  }

  void markExportFinished() {
    if (_state.exportBusy) {
      _setState(_state.copyWith(exportBusy: false));
    }
  }

  Future<void> handleMemoryPressure() => _backend.unloadModel();

  Future<String> generate({
    required String systemPrompt,
    required String userPrompt,
    Map<String, Object?>? jsonSchema,
    double temperature = 0.7,
    int maxOutputTokens = 1400,
  }) async {
    if (_state.exportBusy) {
      throw StateError('Video export is using device memory; local LLM paused.');
    }
    final active = _state.activeInstalled;
    if (active == null) {
      throw StateError('No local Gemma 4 model installed.');
    }
    return _backend.generateText(
      spec: active.spec,
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      jsonSchema: jsonSchema,
      temperature: temperature,
      maxOutputTokens: maxOutputTokens,
    );
  }

  static String _friendlyInstallError(Object e) {
    final msg = '$e';
    if (msg.contains('SocketException') || msg.contains('NetworkError')) {
      return 'Network error while downloading model. Check Wi-Fi/internet and retry.';
    }
    if (msg.contains('No space') || msg.contains('ENOSPC')) {
      return 'Not enough free storage space to store the model file.';
    }
    return msg;
  }
}
