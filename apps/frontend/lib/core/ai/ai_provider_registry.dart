/// Wire protocols supported by the direct mobile BYOK client.
enum AiWireProtocol {
  openAiCompatible,
  anthropic,
  gemini,
  cohere,
}

/// How the app routes AI requests between Cloud/BYOK and Local Gemma 4.
enum AiRoutingMode {
  /// Use connected BYOK / 180 Cloud first; automatically fall back to Local Gemma 4.
  smartHybrid,

  /// Run everything offline on Local Gemma 4 (no cloud API calls).
  localOnly,

  /// Use Cloud / BYOK only (no local LLM fallback).
  cloudOnly,
}

class AiProviderPreset {
  const AiProviderPreset({
    required this.id,
    required this.name,
    required this.protocol,
    required this.defaultBaseUrl,
    required this.suggestedModels,
    required this.tokenHint,
    this.supportsModelListing = true,
    this.allowsCustomBaseUrl = false,
    this.docsHint,
  });

  final String id;
  final String name;
  final AiWireProtocol protocol;
  final String defaultBaseUrl;
  final List<String> suggestedModels;
  final String tokenHint;
  final bool supportsModelListing;
  final bool allowsCustomBaseUrl;
  final String? docsHint;
}

/// Registry of global AI providers + Custom OpenAI-Compatible endpoints so users
/// can connect any model in the world.
class AiProviderRegistry {
  AiProviderRegistry._();

  static const List<AiProviderPreset> presets = [
    AiProviderPreset(
      id: 'openai',
      name: 'OpenAI',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.openai.com/v1',
      suggestedModels: [
        'gpt-4o',
        'gpt-4o-mini',
        'gpt-4.1',
        'gpt-4.1-mini',
        'o3-mini',
      ],
      tokenHint: 'sk-...',
    ),
    AiProviderPreset(
      id: 'anthropic',
      name: 'Anthropic (Claude)',
      protocol: AiWireProtocol.anthropic,
      defaultBaseUrl: 'https://api.anthropic.com/v1',
      suggestedModels: [
        'claude-sonnet-4-5',
        'claude-opus-4-5',
        'claude-haiku-4-5',
      ],
      tokenHint: 'sk-ant-...',
    ),
    AiProviderPreset(
      id: 'gemini',
      name: 'Google Gemini',
      protocol: AiWireProtocol.gemini,
      defaultBaseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      suggestedModels: [
        'gemini-2.5-flash',
        'gemini-2.5-pro',
        'gemini-3-flash-preview',
      ],
      tokenHint: 'AIza...',
    ),
    AiProviderPreset(
      id: 'openrouter',
      name: 'OpenRouter (All World Models)',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://openrouter.ai/api/v1',
      suggestedModels: [
        'openai/gpt-4o',
        'anthropic/claude-sonnet-4.5',
        'google/gemini-2.5-flash',
        'deepseek/deepseek-chat',
        'meta-llama/llama-3.3-70b-instruct',
        'qwen/qwen3-235b-a22b',
      ],
      tokenHint: 'sk-or-v1-...',
      docsHint: 'Access 300+ models worldwide with one OpenRouter key.',
    ),
    AiProviderPreset(
      id: 'groq',
      name: 'Groq',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.groq.com/openai/v1',
      suggestedModels: [
        'llama-3.3-70b-versatile',
        'llama-3.1-8b-instant',
        'qwen/qwen3-32b',
      ],
      tokenHint: 'gsk_...',
    ),
    AiProviderPreset(
      id: 'deepseek',
      name: 'DeepSeek',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.deepseek.com/v1',
      suggestedModels: [
        'deepseek-chat',
        'deepseek-reasoner',
      ],
      tokenHint: 'sk-...',
    ),
    AiProviderPreset(
      id: 'xai',
      name: 'xAI (Grok)',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.x.ai/v1',
      suggestedModels: [
        'grok-3',
        'grok-3-mini',
      ],
      tokenHint: 'xai-...',
    ),
    AiProviderPreset(
      id: 'mistral',
      name: 'Mistral AI',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.mistral.ai/v1',
      suggestedModels: [
        'mistral-large-latest',
        'mistral-small-latest',
      ],
      tokenHint: 'Mistral API key',
    ),
    AiProviderPreset(
      id: 'together',
      name: 'Together AI',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.together.xyz/v1',
      suggestedModels: [
        'meta-llama/Llama-3.3-70B-Instruct-Turbo',
        'Qwen/Qwen2.5-72B-Instruct-Turbo',
      ],
      tokenHint: 'Together API key',
    ),
    AiProviderPreset(
      id: 'fireworks',
      name: 'Fireworks AI',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.fireworks.ai/inference/v1',
      suggestedModels: [
        'accounts/fireworks/models/llama-v3p3-70b-instruct',
        'accounts/fireworks/models/deepseek-v3',
      ],
      tokenHint: 'fw_...',
    ),
    AiProviderPreset(
      id: 'perplexity',
      name: 'Perplexity',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: 'https://api.perplexity.ai',
      suggestedModels: [
        'sonar-pro',
        'sonar',
      ],
      tokenHint: 'pplx-...',
      supportsModelListing: false,
    ),
    AiProviderPreset(
      id: 'cohere',
      name: 'Cohere',
      protocol: AiWireProtocol.cohere,
      defaultBaseUrl: 'https://api.cohere.com/v2',
      suggestedModels: [
        'command-a-03-2025',
        'command-r-plus',
      ],
      tokenHint: 'Cohere API key',
      supportsModelListing: false,
    ),
    AiProviderPreset(
      id: 'custom',
      name: 'Custom OpenAI-Compatible Endpoint',
      protocol: AiWireProtocol.openAiCompatible,
      defaultBaseUrl: '',
      suggestedModels: [],
      tokenHint: 'Bearer token / API key',
      allowsCustomBaseUrl: true,
      docsHint: 'Connect Ollama, vLLM, LiteLLM, Azure proxy, or any OpenAI-compatible API.',
    ),
  ];

  static AiProviderPreset byId(String id) {
    for (final p in presets) {
      if (p.id == id) return p;
    }
    return presets.last;
  }
}
