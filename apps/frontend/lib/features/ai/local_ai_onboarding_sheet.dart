import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/device_capability_service.dart';
import '../../core/ai/local_model_catalog.dart';
import '../../core/ai/local_model_manager.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';

/// Shows the device-eligible on-device Gemma 4 download popup (`useRootNavigator: true`).
Future<void> showLocalAiSetupSheet(BuildContext context) {
  return AppBottomSheet.show<void>(
    context: context,
    title: 'On-Device AI Models',
    subtitle: 'Run scripts & AI Director offline with zero cloud latency.',
    icon: Icon(Icons.memory_rounded, color: AppTheme.primary, size: 22),
    builder: (_) => const LocalAiOnboardingSheet(),
  );
}

class LocalAiOnboardingSheet extends ConsumerStatefulWidget {
  const LocalAiOnboardingSheet({super.key});

  @override
  ConsumerState<LocalAiOnboardingSheet> createState() =>
      _LocalAiOnboardingSheetState();
}

class _LocalAiOnboardingSheetState extends ConsumerState<LocalAiOnboardingSheet> {
  LocalModelTier? _selectedTier;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final mgr = ref.read(localModelManagerProvider);
      if (mgr.state.eligibility == null) {
        await mgr.refresh();
      }
      if (!mounted) return;
      final rec = mgr.state.selectedTier ?? mgr.state.eligibility?.recommendedTier;
      if (rec != null) setState(() => _selectedTier = rec);
    });
  }

  @override
  Widget build(BuildContext context) {
    final mgr = ref.watch(localModelManagerProvider);
    final st = mgr.state;
    final report = st.eligibility;
    final caps = report?.capabilities;
    final recommended = report?.recommendedTier;
    final effectiveSelected = _selectedTier ?? st.selectedTier ?? recommended;
    final isDownloading = st.installState == LocalModelInstallState.downloading;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (st.checkingEligibility && report == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (caps != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      report?.hasAnyEligibleTier == true
                          ? Icons.verified_rounded
                          : Icons.info_outline_rounded,
                      color: report?.hasAnyEligibleTier == true
                          ? AppTheme.success
                          : AppTheme.warning,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            caps.totalRamBytes > 0
                                ? '${caps.deviceModel} • ${caps.totalRamGb.toStringAsFixed(1)} GB RAM • ${caps.freeDiskGb.toStringAsFixed(1)} GB free'
                                : '${caps.deviceModel} • Hardware check',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            report?.hasAnyEligibleTier == true
                                ? 'Automatic fallback uses this local model whenever Cloud AI is offline or unavailable.'
                                : 'Your device does not meet the 6–8 GB RAM / storage minimum. Cloud & BYOK AI still work normally.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            for (final spec in LocalModelCatalog.all) ...[
              _buildTierCard(
                context: context,
                spec: spec,
                elig: report?.forTier(spec.tier),
                installed: st.isTierInstalled(spec.tier),
                isActive: st.activeInstalled?.spec.tier == spec.tier,
                selected: effectiveSelected == spec.tier,
                isDownloadingThis: isDownloading && st.downloadingTier == spec.tier,
                downloadPercent: st.downloadPercent,
                onTap: () {
                  if (!isDownloading) {
                    setState(() => _selectedTier = spec.tier);
                  }
                },
              ),
              const SizedBox(height: 10),
            ],
            if (st.errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.error.withValues(alpha: 0.35)),
                ),
                child: Text(
                  st.errorMessage!,
                  style: TextStyle(color: AppTheme.error, fontSize: 12),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (isDownloading) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: mgr.cancelDownload,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text('Cancel Download (${st.downloadPercent}%)'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () async {
                        await mgr.markOnboardingPrompted();
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      child: const Text('Not Now'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: effectiveSelected == null ||
                              report?.forTier(effectiveSelected).eligible != true
                          ? null
                          : () async {
                              if (st.isTierInstalled(effectiveSelected)) {
                                await mgr.switchActiveTier(effectiveSelected);
                                await mgr.markOnboardingPrompted();
                                if (context.mounted) {
                                  showSuccess(
                                    context,
                                    '${LocalModelCatalog.byTier(effectiveSelected).modelLabel} activated.',
                                  );
                                  Navigator.of(context).pop();
                                }
                              } else {
                                final canProceed = await _confirmCellularIfNeeded(
                                  context,
                                  LocalModelCatalog.byTier(effectiveSelected),
                                );
                                if (!canProceed || !context.mounted) return;
                                await mgr.downloadAndActivate(effectiveSelected);
                                if (context.mounted &&
                                    mgr.state.installState ==
                                        LocalModelInstallState.ready) {
                                  showSuccess(
                                    context,
                                    '${LocalModelCatalog.byTier(effectiveSelected).modelLabel} ready for offline AI.',
                                  );
                                  Navigator.of(context).pop();
                                }
                              }
                            },
                      icon: Icon(
                        effectiveSelected != null &&
                                st.isTierInstalled(effectiveSelected)
                            ? Icons.check_circle_outline_rounded
                            : Icons.download_rounded,
                        size: 18,
                      ),
                      label: Text(
                        effectiveSelected != null &&
                                st.isTierInstalled(effectiveSelected)
                            ? 'Use Selected Tier'
                            : 'Download & Enable',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<bool> _confirmCellularIfNeeded(
    BuildContext context,
    LocalModelSpec spec,
  ) async {
    try {
      final results = await Connectivity().checkConnectivity();
      final hasWifi = results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
      final onMobile = results.contains(ConnectivityResult.mobile);
      if (onMobile && !hasWifi && context.mounted) {
        return await confirm(
          context,
          title: 'Download over mobile data?',
          message:
              'You appear to be on cellular data. ${spec.modelLabel} is ${spec.downloadSizeLabel}. Connect to Wi-Fi or continue anyway?',
          action: 'Download (${spec.downloadSizeLabel})',
        );
      }
    } catch (_) {
      // Ignore connectivity plugin unavailability in tests/desktop.
    }
    return true;
  }

  Widget _buildTierCard({
    required BuildContext context,
    required LocalModelSpec spec,
    required TierEligibility? elig,
    required bool installed,
    required bool isActive,
    required bool selected,
    required bool isDownloadingThis,
    required int downloadPercent,
    required VoidCallback onTap,
  }) {
    final eligible = elig?.eligible ?? false;
    final recommended = elig?.recommended ?? false;

    return InkWell(
      onTap: eligible ? onTap : null,
      borderRadius: BorderRadius.circular(14),
      child: Opacity(
        opacity: eligible ? 1.0 : 0.58,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected && eligible
                ? AppTheme.primary.withValues(alpha: 0.08)
                : AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected && eligible ? AppTheme.primary : AppTheme.border,
              width: selected && eligible ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${spec.title} • ${spec.modelLabel}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (isActive)
                    _badge('ACTIVE', AppTheme.success)
                  else if (installed)
                    _badge('INSTALLED', AppTheme.primary)
                  else if (recommended)
                    _badge('RECOMMENDED', AppTheme.primary)
                  else if (!eligible)
                    _badge('INELIGIBLE', AppTheme.warning),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                spec.subtitle,
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _chip(Icons.sd_storage_outlined, spec.downloadSizeLabel),
                  _chip(Icons.memory_rounded, spec.expectedRamLabel),
                  _chip(Icons.bolt_rounded, spec.speedLabel),
                ],
              ),
              if (!eligible && elig?.reason != null) ...[
                const SizedBox(height: 8),
                Text(
                  elig!.reason!,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (isDownloadingThis) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(value: downloadPercent / 100.0),
                const SizedBox(height: 4),
                Text(
                  'Downloading ${spec.modelLabel}... $downloadPercent%',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      );

  Widget _chip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.borderSubtle),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: AppTheme.textSecondary),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
          ],
        ),
      );
}
