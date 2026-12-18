import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../storage/key_value_store.dart';
import 'ai_connection_tester.dart';
import 'ai_provider_registry.dart';
import 'cloud_byok_client.dart';

class AiSettingsState {
  const AiSettingsState({
    this.routingMode = AiRoutingMode.smartHybrid,
    this.connectedConfig,
    this.hasToken = false,
  });

  final AiRoutingMode routingMode;
  final CloudByokConfig? connectedConfig;
  final bool hasToken;

  bool get isByokConnected => connectedConfig != null && hasToken;

  AiSettingsState copyWith({
    AiRoutingMode? routingMode,
    CloudByokConfig? connectedConfig,
    bool clearConfig = false,
    bool? hasToken,
  }) {
    return AiSettingsState(
      routingMode: routingMode ?? this.routingMode,
      connectedConfig: clearConfig ? null : (connectedConfig ?? this.connectedConfig),
      hasToken: hasToken ?? this.hasToken,
    );
  }
}

/// Persists routing preferences and verified BYOK credentials securely.
///
/// Tokens are stored ONLY in [KeyValueStore] (backed by Android Keystore / iOS Keychain)
/// and NEVER written without a matching [VerifiedConnectionProof].
class AiSettingsRepository extends ChangeNotifier {
  AiSettingsRepository(this._store);

  static const _routingModeKey = 'ai_routing_mode_v1';
  static const _configKey = 'ai_byok_config_v1';
  static const _tokenKey = 'ai_byok_token_v1';

  final KeyValueStore _store;

  AiSettingsState _state = const AiSettingsState();
  AiSettingsState get state => _state;

  Future<void> load() async {
    final modeRaw = await _store.read(_routingModeKey);
    final mode = AiRoutingMode.values.firstWhere(
      (e) => e.name == modeRaw,
      orElse: () => AiRoutingMode.smartHybrid,
    );
    final cfgRaw = await _store.read(_configKey);
    final token = await _store.read(_tokenKey);
    CloudByokConfig? cfg;
    if (cfgRaw != null && cfgRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cfgRaw);
        if (decoded is Map<String, dynamic>) {
          cfg = CloudByokConfig.fromJson(decoded);
        } else if (decoded is Map) {
          cfg = CloudByokConfig.fromJson(decoded.cast<String, dynamic>());
        }
      } catch (_) {}
    }
    _state = AiSettingsState(
      routingMode: mode,
      connectedConfig: cfg,
      hasToken: token != null && token.trim().isNotEmpty,
    );
    notifyListeners();
  }

  Future<void> setRoutingMode(AiRoutingMode mode) async {
    await _store.write(_routingModeKey, mode.name);
    _state = _state.copyWith(routingMode: mode);
    notifyListeners();
  }

  Future<String?> readApiToken() => _store.read(_tokenKey);

  /// Saves the provider configuration and API token ONLY if [proof] matches
  /// the exact `(providerId, protocol, baseUrl, modelId, apiToken)` tuple.
  Future<void> connectAndSave({
    required CloudByokConfig config,
    required String apiToken,
    required VerifiedConnectionProof proof,
  }) async {
    final expected = AiConnectionTester.fingerprintFor(
      config: config,
      apiToken: apiToken,
    );
    if (proof.fingerprint != expected) {
      throw StateError(
        'Refusing to save unverified AI credentials. Run Connection Test first.',
      );
    }
    final stamped = CloudByokConfig(
      providerId: config.providerId,
      protocol: config.protocol,
      baseUrl: config.normalizedBaseUrl,
      modelId: config.modelId.trim(),
      verifiedAtIso: proof.verifiedAtIso,
    );
    await _store.write(_tokenKey, apiToken.trim());
    await _store.write(_configKey, jsonEncode(stamped.toJson()));
    _state = _state.copyWith(
      connectedConfig: stamped,
      hasToken: true,
    );
    notifyListeners();
  }

  Future<void> disconnect() async {
    await _store.delete(_tokenKey);
    await _store.delete(_configKey);
    _state = _state.copyWith(
      clearConfig: true,
      hasToken: false,
    );
    notifyListeners();
  }
}
