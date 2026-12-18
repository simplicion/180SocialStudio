import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'cloud_byok_client.dart';

/// Cryptographic proof that a specific `(providerId, baseUrl, modelId, token)`
/// passed a live completion test.
class VerifiedConnectionProof {
  const VerifiedConnectionProof({
    required this.fingerprint,
    required this.verifiedAtIso,
    required this.latencyMs,
    required this.sampleReply,
  });

  final String fingerprint;
  final String verifiedAtIso;
  final int latencyMs;
  final String sampleReply;
}

class ConnectionTestResult {
  const ConnectionTestResult._({
    required this.ok,
    this.proof,
    this.errorReason,
    this.statusCode,
  });

  final bool ok;
  final VerifiedConnectionProof? proof;
  final String? errorReason;
  final int? statusCode;

  factory ConnectionTestResult.success(VerifiedConnectionProof proof) =>
      ConnectionTestResult._(ok: true, proof: proof);

  factory ConnectionTestResult.failure({
    required String reason,
    int? statusCode,
  }) =>
      ConnectionTestResult._(
        ok: false,
        errorReason: reason,
        statusCode: statusCode,
      );
}

/// Runs a live completion probe against the chosen AI model + API token.
///
/// Only a passing probe produces a [VerifiedConnectionProof] accepted by
/// `AiSettingsRepository.connectAndSave`.
class AiConnectionTester {
  AiConnectionTester(this._client);

  final CloudByokClient _client;

  static String fingerprintFor({
    required CloudByokConfig config,
    required String apiToken,
  }) {
    final canonical =
        '${config.providerId}|${config.protocol.name}|${config.normalizedBaseUrl}|${config.modelId.trim()}|${apiToken.trim()}';
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  Future<ConnectionTestResult> verify({
    required CloudByokConfig config,
    required String apiToken,
  }) async {
    final base = config.normalizedBaseUrl;
    final model = config.modelId.trim();
    final token = apiToken.trim();

    if (base.isEmpty) {
      return ConnectionTestResult.failure(
        reason: 'Base URL is required.',
      );
    }
    final uri = Uri.tryParse(base);
    if (uri == null || !uri.hasScheme || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return ConnectionTestResult.failure(
        reason: 'Base URL must start with https:// or http://.',
      );
    }
    if (model.isEmpty) {
      return ConnectionTestResult.failure(
        reason: 'Select or enter a Model ID to test.',
      );
    }
    if (token.isEmpty) {
      return ConnectionTestResult.failure(
        reason: 'API token cannot be empty.',
      );
    }

    final sw = Stopwatch()..start();
    try {
      final reply = await _client.complete(
        config: config,
        apiToken: token,
        systemPrompt: 'You are a connection health probe. Reply concisely.',
        userPrompt: 'Reply with OK.',
        expectJson: false,
        temperature: 0,
        maxOutputTokens: 24,
        timeout: const Duration(seconds: 20),
      );
      sw.stop();
      if (reply.trim().isEmpty) {
        return ConnectionTestResult.failure(
          reason: 'Provider responded with an empty completion.',
        );
      }
      return ConnectionTestResult.success(
        VerifiedConnectionProof(
          fingerprint: fingerprintFor(config: config, apiToken: token),
          verifiedAtIso: DateTime.now().toUtc().toIso8601String(),
          latencyMs: sw.elapsedMilliseconds,
          sampleReply: reply.trim(),
        ),
      );
    } on CloudByokException catch (e) {
      return ConnectionTestResult.failure(
        reason: e.message,
        statusCode: e.statusCode,
      );
    } catch (e) {
      return ConnectionTestResult.failure(
        reason: 'Connection test failed: $e',
      );
    }
  }
}
