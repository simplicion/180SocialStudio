import 'dart:convert';

import 'package:dio/dio.dart';

import 'ai_provider_registry.dart';

class CloudByokConfig {
  const CloudByokConfig({
    required this.providerId,
    required this.protocol,
    required this.baseUrl,
    required this.modelId,
    this.verifiedAtIso,
  });

  final String providerId;
  final AiWireProtocol protocol;
  final String baseUrl;
  final String modelId;
  final String? verifiedAtIso;

  String get normalizedBaseUrl =>
      baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, dynamic> toJson() => {
        'providerId': providerId,
        'protocol': protocol.name,
        'baseUrl': normalizedBaseUrl,
        'modelId': modelId.trim(),
        if (verifiedAtIso != null) 'verifiedAtIso': verifiedAtIso,
      };

  factory CloudByokConfig.fromJson(Map<String, dynamic> j) {
    final pName = j['protocol']?.toString() ?? 'openAiCompatible';
    final protocol = AiWireProtocol.values.firstWhere(
      (e) => e.name == pName,
      orElse: () => AiWireProtocol.openAiCompatible,
    );
    return CloudByokConfig(
      providerId: j['providerId']?.toString() ?? 'openai',
      protocol: protocol,
      baseUrl: j['baseUrl']?.toString() ?? '',
      modelId: j['modelId']?.toString() ?? '',
      verifiedAtIso: j['verifiedAtIso']?.toString(),
    );
  }
}

class CloudByokException implements Exception {
  CloudByokException({
    required this.message,
    this.statusCode,
    this.isFallbackEligible = true,
  });

  final String message;
  final int? statusCode;
  final bool isFallbackEligible;

  @override
  String toString() => message;
}

/// Direct HTTPS client for any configured BYOK AI provider worldwide.
///
/// Uses an isolated [Dio] instance without app JWT interceptors so user API
/// tokens are never leaked to unrelated domains.
class CloudByokClient {
  CloudByokClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 90),
            ));

  final Dio _dio;

  /// Fetches live available model IDs from the provider's models endpoint.
  Future<List<String>> fetchAvailableModels({
    required AiProviderPreset preset,
    required String baseUrl,
    required String apiToken,
  }) async {
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final token = apiToken.trim();
    if (cleanBase.isEmpty) {
      throw CloudByokException(message: 'Enter a valid Base URL first.');
    }
    if (token.isEmpty) {
      throw CloudByokException(message: 'Enter an API token before fetching models.');
    }

    try {
      switch (preset.protocol) {
        case AiWireProtocol.openAiCompatible:
          final res = await _dio.get<dynamic>(
            '$cleanBase/models',
            options: Options(
              headers: {
                'Authorization': 'Bearer $token',
                if (preset.id == 'openrouter') 'HTTP-Referer': 'https://180workspace.com',
              },
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          final data = _asMap(res.data);
          final list = (data['data'] as List?) ?? const [];
          final ids = list
              .whereType<Map>()
              .map((m) => m['id']?.toString().trim() ?? '')
              .where((id) => id.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
          return ids;

        case AiWireProtocol.anthropic:
          final res = await _dio.get<dynamic>(
            '$cleanBase/models',
            options: Options(
              headers: {
                'x-api-key': token,
                'anthropic-version': '2023-06-01',
              },
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          final data = _asMap(res.data);
          final list = (data['data'] as List?) ?? const [];
          final ids = list
              .whereType<Map>()
              .map((m) => m['id']?.toString().trim() ?? '')
              .where((id) => id.isNotEmpty)
              .toList()
            ..sort();
          return ids;

        case AiWireProtocol.gemini:
          final res = await _dio.get<dynamic>(
            '$cleanBase/models',
            queryParameters: {'pageSize': 100},
            options: Options(
              headers: {'x-goog-api-key': token},
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          final data = _asMap(res.data);
          final list = (data['models'] as List?) ?? const [];
          final ids = <String>[];
          for (final item in list.whereType<Map>()) {
            final methods = (item['supportedGenerationMethods'] as List?)
                    ?.map((e) => '$e')
                    .toList() ??
                const [];
            if (methods.isNotEmpty && !methods.contains('generateContent')) {
              continue;
            }
            var name = item['name']?.toString().trim() ?? '';
            if (name.startsWith('models/')) {
              name = name.substring('models/'.length);
            }
            if (name.isNotEmpty) ids.add(name);
          }
          ids.sort();
          return ids;

        case AiWireProtocol.cohere:
          return preset.suggestedModels;
      }
    } on DioException catch (e) {
      throw _mapDioError(e, modelId: '', providerName: preset.name);
    }
  }

  /// Sends a single text or JSON-constrained chat completion to the configured provider.
  Future<String> complete({
    required CloudByokConfig config,
    required String apiToken,
    required String systemPrompt,
    required String userPrompt,
    bool expectJson = false,
    double temperature = 0.7,
    int maxOutputTokens = 1600,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final cleanBase = config.normalizedBaseUrl;
    final token = apiToken.trim();
    final model = config.modelId.trim();
    if (cleanBase.isEmpty || token.isEmpty || model.isEmpty) {
      throw CloudByokException(
        message: 'Cloud AI provider configuration is incomplete.',
      );
    }

    try {
      switch (config.protocol) {
        case AiWireProtocol.openAiCompatible:
          final body = <String, dynamic>{
            'model': model,
            'messages': [
              if (systemPrompt.trim().isNotEmpty)
                {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': userPrompt},
            ],
            'max_tokens': maxOutputTokens,
            // Some reasoning models reject temperature; omit when 0/default or keep conservative.
            if (!_isLikelyReasoningOnlyModel(model)) 'temperature': temperature,
            if (expectJson && config.providerId != 'anthropic')
              'response_format': {'type': 'json_object'},
          };
          final res = await _dio.post<dynamic>(
            '$cleanBase/chat/completions',
            data: body,
            options: Options(
              headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
                if (config.providerId == 'openrouter') ...{
                  'HTTP-Referer': 'https://180workspace.com',
                  'X-Title': '180 Social Studio',
                },
              },
              sendTimeout: const Duration(seconds: 15),
              receiveTimeout: timeout,
            ),
          );
          final data = _asMap(res.data);
          final choices = (data['choices'] as List?) ?? const [];
          if (choices.isEmpty) {
            throw CloudByokException(
              message: 'Provider returned no completion choices.',
            );
          }
          final first = choices.first;
          final msg = first is Map ? first['message'] : null;
          final content = msg is Map ? msg['content'] : null;
          final text = _extractText(content);
          if (text.isEmpty) {
            throw CloudByokException(
              message: 'Provider returned an empty response.',
            );
          }
          return text;

        case AiWireProtocol.anthropic:
          final res = await _dio.post<dynamic>(
            '$cleanBase/messages',
            data: {
              'model': model,
              'max_tokens': maxOutputTokens,
              if (systemPrompt.trim().isNotEmpty) 'system': systemPrompt,
              'messages': [
                {'role': 'user', 'content': userPrompt},
              ],
            },
            options: Options(
              headers: {
                'x-api-key': token,
                'anthropic-version': '2023-06-01',
                'Content-Type': 'application/json',
              },
              sendTimeout: const Duration(seconds: 15),
              receiveTimeout: timeout,
            ),
          );
          final data = _asMap(res.data);
          final content = (data['content'] as List?) ?? const [];
          final buffer = StringBuffer();
          for (final block in content.whereType<Map>()) {
            if (block['type'] == 'text' && block['text'] != null) {
              buffer.write(block['text']);
            }
          }
          final text = buffer.toString().trim();
          if (text.isEmpty) {
            throw CloudByokException(
              message: 'Anthropic returned an empty message.',
            );
          }
          return text;

        case AiWireProtocol.gemini:
          final res = await _dio.post<dynamic>(
            '$cleanBase/models/${Uri.encodeComponent(model)}:generateContent',
            data: {
              if (systemPrompt.trim().isNotEmpty)
                'systemInstruction': {
                  'parts': [
                    {'text': systemPrompt},
                  ],
                },
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': userPrompt},
                  ],
                },
              ],
              'generationConfig': {
                'maxOutputTokens': maxOutputTokens,
                if (expectJson) 'responseMimeType': 'application/json',
              },
            },
            options: Options(
              headers: {
                'x-goog-api-key': token,
                'Content-Type': 'application/json',
              },
              sendTimeout: const Duration(seconds: 15),
              receiveTimeout: timeout,
            ),
          );
          final data = _asMap(res.data);
          final candidates = (data['candidates'] as List?) ?? const [];
          if (candidates.isEmpty) {
            throw CloudByokException(
              message: 'Gemini returned no candidates (possibly safety-blocked).',
            );
          }
          final content = candidates.first is Map ? candidates.first['content'] : null;
          final parts = content is Map ? (content['parts'] as List?) ?? const [] : const [];
          final buffer = StringBuffer();
          for (final p in parts.whereType<Map>()) {
            if (p['text'] != null) buffer.write(p['text']);
          }
          final text = buffer.toString().trim();
          if (text.isEmpty) {
            throw CloudByokException(
              message: 'Gemini returned an empty response.',
            );
          }
          return text;

        case AiWireProtocol.cohere:
          final res = await _dio.post<dynamic>(
            '$cleanBase/chat',
            data: {
              'model': model,
              'messages': [
                if (systemPrompt.trim().isNotEmpty)
                  {'role': 'system', 'content': systemPrompt},
                {'role': 'user', 'content': userPrompt},
              ],
              'max_tokens': maxOutputTokens,
              'temperature': temperature,
            },
            options: Options(
              headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
              },
              sendTimeout: const Duration(seconds: 15),
              receiveTimeout: timeout,
            ),
          );
          final data = _asMap(res.data);
          final msg = data['message'] is Map ? data['message'] as Map : const {};
          final content = (msg['content'] as List?) ?? const [];
          final text = content
              .whereType<Map>()
              .map((c) => c['text']?.toString() ?? '')
              .join()
              .trim();
          if (text.isEmpty) {
            throw CloudByokException(message: 'Cohere returned an empty response.');
          }
          return text;
      }
    } on DioException catch (e) {
      throw _mapDioError(
        e,
        modelId: model,
        providerName: AiProviderRegistry.byId(config.providerId).name,
      );
    }
  }

  static bool _isLikelyReasoningOnlyModel(String model) {
    final m = model.toLowerCase();
    return m.startsWith('o1') ||
        m.startsWith('o3') ||
        m.startsWith('o4') ||
        m.contains('deepseek-reasoner');
  }

  static Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    if (data is String && data.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) return decoded.cast<String, dynamic>();
      } catch (_) {}
    }
    return const {};
  }

  static String _extractText(dynamic content) {
    if (content is String) return content.trim();
    if (content is List) {
      return content
          .whereType<Map>()
          .map((p) => p['text']?.toString() ?? '')
          .join()
          .trim();
    }
    return '';
  }

  static CloudByokException _mapDioError(
    DioException e, {
    required String modelId,
    required String providerName,
  }) {
    final status = e.response?.statusCode;
    final providerMsg = _extractProviderErrorMessage(e.response?.data);

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return CloudByokException(
        statusCode: status,
        message: 'Connection timed out while contacting $providerName. Check internet or Base URL.',
      );
    }
    if (e.type == DioExceptionType.connectionError) {
      return CloudByokException(
        statusCode: status,
        message:
            'Could not reach $providerName endpoint (${e.message ?? 'network/DNS error'}).',
      );
    }

    switch (status) {
      case 401:
        return CloudByokException(
          statusCode: 401,
          message:
              'Invalid or expired API token (HTTP 401)${providerMsg != null ? ': $providerMsg' : '.'}',
        );
      case 402:
        return CloudByokException(
          statusCode: 402,
          message:
              'Billing inactive or insufficient credits (HTTP 402)${providerMsg != null ? ': $providerMsg' : '.'}',
        );
      case 403:
        return CloudByokException(
          statusCode: 403,
          message:
              'Access denied for this token or region (HTTP 403)${providerMsg != null ? ': $providerMsg' : '.'}',
        );
      case 404:
        final label = modelId.isNotEmpty ? 'Model "$modelId" or endpoint' : 'Endpoint';
        return CloudByokException(
          statusCode: 404,
          message:
              '$label not found on $providerName (HTTP 404)${providerMsg != null ? ': $providerMsg' : '.'}',
        );
      case 429:
        return CloudByokException(
          statusCode: 429,
          message:
              'Rate limit or quota exceeded on this API token (HTTP 429)${providerMsg != null ? ': $providerMsg' : '.'}',
        );
      default:
        return CloudByokException(
          statusCode: status,
          message: providerMsg != null
              ? '${status != null ? 'HTTP $status: ' : ''}$providerMsg'
              : 'Request failed${status != null ? ' (HTTP $status)' : ''}: ${e.message ?? 'Unknown error'}',
        );
    }
  }

  static String? _extractProviderErrorMessage(dynamic data) {
    final map = _asMap(data);
    if (map.isEmpty) {
      if (data is String && data.trim().isNotEmpty) {
        return data.trim().length > 220 ? '${data.trim().substring(0, 220)}...' : data.trim();
      }
      return null;
    }
    final err = map['error'];
    if (err is Map && err['message'] != null) {
      return err['message'].toString().trim();
    }
    if (err is String && err.trim().isNotEmpty) return err.trim();
    if (map['message'] != null) return map['message'].toString().trim();
    if (map['detail'] != null) return map['detail'].toString().trim();
    return null;
  }
}
