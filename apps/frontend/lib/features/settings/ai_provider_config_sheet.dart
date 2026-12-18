import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_connection_tester.dart';
import '../../core/ai/ai_provider_registry.dart';
import '../../core/ai/cloud_byok_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';

/// Opens the universal AI provider & model configuration sheet (`useRootNavigator: true`).
Future<void> showAiProviderConfigSheet(BuildContext context) {
  return AppBottomSheet.show<void>(
    context: context,
    title: 'Configure Cloud AI Model',
    subtitle: 'Connect any provider or model worldwide. Must pass live test before saving.',
    icon: Icon(Icons.hub_rounded, color: AppTheme.primary, size: 22),
    builder: (_) => const AiProviderConfigSheet(),
  );
}

class AiProviderConfigSheet extends ConsumerStatefulWidget {
  const AiProviderConfigSheet({super.key});

  @override
  ConsumerState<AiProviderConfigSheet> createState() =>
      _AiProviderConfigSheetState();
}

class _AiProviderConfigSheetState extends ConsumerState<AiProviderConfigSheet> {
  late AiProviderPreset _preset;
  final _baseUrlCtl = TextEditingController();
  final _modelCtl = TextEditingController();
  final _tokenCtl = TextEditingController();

  bool _obscureToken = true;
  bool _testing = false;
  bool _fetchingModels = false;
  bool _saving = false;

  List<String> _fetchedModels = const [];
  String? _fetchError;

  VerifiedConnectionProof? _proof;
  String? _testError;

  @override
  void initState() {
    super.initState();
    final current = ref.read(aiSettingsRepositoryProvider).state.connectedConfig;
    _preset = current != null
        ? AiProviderRegistry.byId(current.providerId)
        : AiProviderRegistry.presets.first;
    _baseUrlCtl.text = current?.baseUrl.isNotEmpty == true
        ? current!.baseUrl
        : _preset.defaultBaseUrl;
    _modelCtl.text = current?.modelId.isNotEmpty == true
        ? current!.modelId
        : (_preset.suggestedModels.firstOrNull ?? '');

    Future.microtask(() async {
      final existingToken =
          await ref.read(aiSettingsRepositoryProvider).readApiToken();
      if (mounted && existingToken != null && existingToken.isNotEmpty) {
        _tokenCtl.text = existingToken;
      }
    });
  }

  @override
  void dispose() {
    _baseUrlCtl.dispose();
    _modelCtl.dispose();
    _tokenCtl.dispose();
    super.dispose();
  }

  void _invalidateVerification() {
    if (_proof != null || _testError != null) {
      setState(() {
        _proof = null;
        _testError = null;
      });
    }
  }

  CloudByokConfig _draftConfig() => CloudByokConfig(
        providerId: _preset.id,
        protocol: _preset.protocol,
        baseUrl: _baseUrlCtl.text.trim(),
        modelId: _modelCtl.text.trim(),
      );

  bool get _isCurrentDraftVerified {
    final proof = _proof;
    if (proof == null) return false;
    final expected = AiConnectionTester.fingerprintFor(
      config: _draftConfig(),
      apiToken: _tokenCtl.text,
    );
    return proof.fingerprint == expected;
  }

  Future<void> _fetchModels() async {
    setState(() {
      _fetchingModels = true;
      _fetchError = null;
    });
    try {
      final models = await ref.read(cloudByokClientProvider).fetchAvailableModels(
            preset: _preset,
            baseUrl: _baseUrlCtl.text,
            apiToken: _tokenCtl.text,
          );
      if (!mounted) return;
      setState(() {
        _fetchingModels = false;
        _fetchedModels = models;
        if (_modelCtl.text.trim().isEmpty && models.isNotEmpty) {
          _modelCtl.text = models.first;
          _invalidateVerification();
        }
      });
      if (models.isNotEmpty) {
        await _showModelPicker(models);
      } else {
        setState(() => _fetchError = 'No models returned by this endpoint. Type any model ID manually.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fetchingModels = false;
        _fetchError = '$e';
      });
    }
  }

  Future<void> _showModelPicker(List<String> models) async {
    var query = '';
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final filtered = query.trim().isEmpty
              ? models
              : models
                  .where((m) => m.toLowerCase().contains(query.toLowerCase()))
                  .toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select Model (${filtered.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      decoration: fieldDecoration('Search model ID...'),
                      onChanged: (v) => setSheet(() => query = v),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final m = filtered[i];
                          return ListTile(
                            dense: true,
                            title: Text(m, style: const TextStyle(fontSize: 13)),
                            trailing: _modelCtl.text.trim() == m
                                ? Icon(Icons.check_rounded, color: AppTheme.primary)
                                : null,
                            onTap: () => Navigator.of(ctx).pop(m),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (picked != null && mounted) {
      _modelCtl.text = picked;
      _invalidateVerification();
      setState(() {});
    }
  }

  Future<void> _runConnectionTest() async {
    setState(() {
      _testing = true;
      _proof = null;
      _testError = null;
    });
    final res = await ref.read(aiConnectionTesterProvider).verify(
          config: _draftConfig(),
          apiToken: _tokenCtl.text,
        );
    if (!mounted) return;
    setState(() {
      _testing = false;
      if (res.ok) {
        _proof = res.proof;
        _testError = null;
      } else {
        _proof = null;
        _testError = res.errorReason ?? 'Connection test failed.';
      }
    });
  }

  Future<void> _connectAndSave() async {
    final proof = _proof;
    if (!_isCurrentDraftVerified || proof == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(aiSettingsRepositoryProvider).connectAndSave(
            config: _draftConfig(),
            apiToken: _tokenCtl.text,
            proof: proof,
          );
      if (!mounted) return;
      showSuccess(context, 'Connected & saved ${_modelCtl.text.trim()}.');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _testError = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = _isCurrentDraftVerified;
    final modelSuggestions =
        _fetchedModels.isNotEmpty ? _fetchedModels : _preset.suggestedModels;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('ai.config.provider'),
            isExpanded: true,
            initialValue: _preset.id,
            decoration: fieldDecoration('AI Provider'),
            items: [
              for (final p in AiProviderRegistry.presets)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(p.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) {
              if (id == null) return;
              final next = AiProviderRegistry.byId(id);
              setState(() {
                _preset = next;
                _baseUrlCtl.text = next.defaultBaseUrl;
                _modelCtl.text = next.suggestedModels.firstOrNull ?? '';
                _fetchedModels = const [];
                _fetchError = null;
              });
              _invalidateVerification();
            },
          ),
          if (_preset.docsHint != null) ...[
            const SizedBox(height: 6),
            Text(
              _preset.docsHint!,
              style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('ai.config.baseUrl'),
            controller: _baseUrlCtl,
            decoration: fieldDecoration(
              'Base URL',
              hint: 'https://api.openai.com/v1',
            ),
            onChanged: (_) => _invalidateVerification(),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('ai.config.token'),
            controller: _tokenCtl,
            obscureText: _obscureToken,
            decoration: fieldDecoration(
              'API Token / Key',
              hint: _preset.tokenHint,
              suffix: IconButton(
                tooltip: _obscureToken ? 'Show token' : 'Hide token',
                icon: Icon(
                  _obscureToken ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 18,
                ),
                onPressed: () => setState(() => _obscureToken = !_obscureToken),
              ),
            ),
            onChanged: (_) => _invalidateVerification(),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('ai.config.model'),
                  controller: _modelCtl,
                  decoration: fieldDecoration(
                    'Model ID (any model worldwide)',
                    hint: 'e.g. gpt-4o, anthropic/claude-sonnet-4.5',
                  ),
                  onChanged: (_) => _invalidateVerification(),
                ),
              ),
              if (_preset.supportsModelListing) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    key: const Key('ai.config.fetchModels'),
                    onPressed: _fetchingModels ? null : _fetchModels,
                    icon: _fetchingModels
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_download_outlined, size: 17),
                    label: const Text('Fetch'),
                  ),
                ),
              ],
            ],
          ),
          if (_fetchError != null) ...[
            const SizedBox(height: 6),
            Text(
              _fetchError!,
              style: TextStyle(fontSize: 11.5, color: AppTheme.warning),
            ),
          ],
          if (modelSuggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: modelSuggestions.take(10).length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final m = modelSuggestions[i];
                  final selected = _modelCtl.text.trim() == m;
                  return ChoiceChip(
                    label: Text(m, style: const TextStyle(fontSize: 11.5)),
                    selected: selected,
                    onSelected: (_) {
                      _modelCtl.text = m;
                      _invalidateVerification();
                      setState(() {});
                    },
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (_testError != null) ...[
            Container(
              key: const Key('ai.config.testError'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.error.withValues(alpha: 0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline_rounded, color: AppTheme.error, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Test Failed — Not Saved:\n$_testError',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.error,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ] else if (verified && _proof != null) ...[
            Container(
              key: const Key('ai.config.testSuccess'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.success.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: AppTheme.success, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Verified in ${_proof!.latencyMs} ms. Ready to connect & save.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('ai.config.testBtn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _testing || _saving ? null : _runConnectionTest,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.network_check_rounded, size: 18),
                  label: Text(_testing ? 'Testing...' : 'Test Connection'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('ai.config.saveBtn'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: verified && !_testing && !_saving ? _connectAndSave : null,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.lock_outline_rounded, size: 18),
                  label: const Text('Connect & Save'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
