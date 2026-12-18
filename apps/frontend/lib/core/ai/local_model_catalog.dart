import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import 'device_capability_service.dart';

/// Metadata for each curated on-device Gemma 4 tier.
class LocalModelSpec {
  const LocalModelSpec({
    required this.tier,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.modelLabel,
    required this.ramRequirementLabel,
    required this.expectedRamLabel,
    required this.speedLabel,
    required this.minRamBytes,
    required this.minFreeDiskBytes,
    required this.variantId,
    required this.sizeBytes,
    required this.variant,
  });

  final LocalModelTier tier;
  final String id;
  final String title;
  final String subtitle;
  final String modelLabel;
  final String ramRequirementLabel;
  final String expectedRamLabel;
  final String speedLabel;
  final int minRamBytes;
  final int minFreeDiskBytes;
  final String variantId;
  final int sizeBytes;
  final LiteRtLmVariant variant;

  String get downloadSizeLabel {
    final gb = sizeBytes / (1000 * 1000 * 1000);
    return '${gb.toStringAsFixed(2)} GB';
  }
}

/// Curated 2-tier Gemma 4 catalog backed by `flutter_edge_ai_litertlm`.
class LocalModelCatalog {
  LocalModelCatalog._();

  static final LocalModelSpec fastCreator = LocalModelSpec(
    tier: LocalModelTier.fastCreator,
    id: 'gemma-4-e2b-it',
    title: 'Fast Creator',
    subtitle: 'Ultra-fast local scripts, hooks, captions & quick AI Director edits.',
    modelLabel: 'Gemma 4 E2B',
    ramRequirementLabel: '8 GB+ RAM phones',
    expectedRamLabel: '~1.5–2.0 GB active RAM',
    speedLabel: 'Up to ~50 tok/s (flagship NPU)',
    minRamBytes: DeviceCapabilityService.tier1MinRamBytes,
    minFreeDiskBytes: DeviceCapabilityService.tier1MinDiskBytes,
    variantId: LiteRtLmModels.gemma4E2bIt.generic.id,
    sizeBytes: LiteRtLmModels.gemma4E2bIt.generic.file.sizeBytes,
    variant: LiteRtLmModels.gemma4E2bIt.generic,
  );

  static final LocalModelSpec proDirector = LocalModelSpec(
    tier: LocalModelTier.proDirector,
    id: 'gemma-4-e4b-it',
    title: 'Pro Director',
    subtitle: 'Richer creative storytelling & multi-step AI Director planning.',
    modelLabel: 'Gemma 4 E4B',
    ramRequirementLabel: '16 GB RAM phones (12 GB+ min)',
    expectedRamLabel: '~3.5–4.5 GB active RAM',
    speedLabel: 'Up to ~30 tok/s (flagship NPU)',
    minRamBytes: DeviceCapabilityService.tier2MinRamBytes,
    minFreeDiskBytes: DeviceCapabilityService.tier2MinDiskBytes,
    variantId: LiteRtLmModels.gemma4E4bIt.generic.id,
    sizeBytes: LiteRtLmModels.gemma4E4bIt.generic.file.sizeBytes,
    variant: LiteRtLmModels.gemma4E4bIt.generic,
  );

  static final List<LocalModelSpec> all = [fastCreator, proDirector];

  static LocalModelSpec byTier(LocalModelTier tier) =>
      tier == LocalModelTier.fastCreator ? fastCreator : proDirector;

  static LocalModelSpec? matchVariant(String? variantId, String? displayName) {
    if (variantId != null) {
      for (final m in all) {
        if (m.variantId == variantId || variantId.startsWith(m.id)) {
          return m;
        }
      }
    }
    if (displayName != null) {
      final lower = displayName.toLowerCase();
      if (lower.contains('e4b')) return proDirector;
      if (lower.contains('e2b')) return fastCreator;
    }
    return null;
  }
}
