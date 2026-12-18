import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Supported local Gemma 4 device tiers.
enum LocalModelTier {
  /// Tier 1 (8 GB RAM class): Gemma 4 E2B (~1.5-2.0 GB active RAM).
  fastCreator,

  /// Tier 2 (16 GB RAM class): Gemma 4 E4B (~3.5-4.5 GB active RAM).
  proDirector,
}

class DeviceCapabilities {
  const DeviceCapabilities({
    required this.platform,
    required this.totalRamBytes,
    required this.availRamBytes,
    required this.freeDiskBytes,
    required this.totalDiskBytes,
    required this.lowMemory,
    required this.abis,
    required this.deviceModel,
    this.isWeb = false,
  });

  final String platform;
  final int totalRamBytes;
  final int availRamBytes;
  final int freeDiskBytes;
  final int totalDiskBytes;
  final bool lowMemory;
  final List<String> abis;
  final String deviceModel;
  final bool isWeb;

  double get totalRamGb => totalRamBytes / (1024 * 1024 * 1024);
  double get availRamGb => availRamBytes / (1024 * 1024 * 1024);
  double get freeDiskGb => freeDiskBytes / (1024 * 1024 * 1024);

  bool get supportsArm64 =>
      !isWeb &&
      (platform == 'ios' ||
          abis.any((a) => a.toLowerCase().contains('arm64')));

  factory DeviceCapabilities.fromMap(Map<Object?, Object?> raw) {
    return DeviceCapabilities(
      platform: raw['platform']?.toString() ?? 'unknown',
      totalRamBytes: (raw['totalRamBytes'] as num?)?.toInt() ?? 0,
      availRamBytes: (raw['availRamBytes'] as num?)?.toInt() ?? 0,
      freeDiskBytes: (raw['freeDiskBytes'] as num?)?.toInt() ?? 0,
      totalDiskBytes: (raw['totalDiskBytes'] as num?)?.toInt() ?? 0,
      lowMemory: raw['lowMemory'] == true,
      abis: ((raw['abis'] as List?) ?? const []).map((e) => '$e').toList(),
      deviceModel: raw['deviceModel']?.toString() ?? 'Mobile Device',
    );
  }
}

class TierEligibility {
  const TierEligibility({
    required this.tier,
    required this.eligible,
    required this.recommended,
    required this.reason,
  });

  final LocalModelTier tier;
  final bool eligible;
  final bool recommended;
  final String? reason;
}

class DeviceEligibilityReport {
  const DeviceEligibilityReport({
    required this.capabilities,
    required this.tier1,
    required this.tier2,
  });

  final DeviceCapabilities capabilities;
  final TierEligibility tier1;
  final TierEligibility tier2;

  bool get hasAnyEligibleTier => tier1.eligible || tier2.eligible;

  LocalModelTier? get recommendedTier {
    if (tier2.recommended && tier2.eligible) return LocalModelTier.proDirector;
    if (tier1.recommended && tier1.eligible) return LocalModelTier.fastCreator;
    if (tier1.eligible) return LocalModelTier.fastCreator;
    return null;
  }

  TierEligibility forTier(LocalModelTier tier) =>
      tier == LocalModelTier.fastCreator ? tier1 : tier2;
}

typedef CapabilityFetcher = Future<DeviceCapabilities> Function();

/// Evaluates device RAM, free storage, and CPU architecture to determine which
/// on-device Gemma 4 model tiers can run safely.
class DeviceCapabilityService {
  DeviceCapabilityService({CapabilityFetcher? fetcher})
      : _fetcher = fetcher ?? _defaultFetch;

  static const _channel =
      MethodChannel('com.workspace180.socialmanager/device_capability');

  /// Marketing 6-8 GB devices report ~5.6-7.6 GB physical RAM to the OS.
  static const int tier1MinRamBytes = 5905580032; // ~5.5 GiB

  /// Marketing 12-16 GB devices report ~11.2-15.6 GB physical RAM to the OS.
  static const int tier2MinRamBytes = 11811160064; // ~11.0 GiB

  /// Free disk thresholds (~2x model download footprint for safe extraction).
  static const int tier1MinDiskBytes = 5 * 1024 * 1024 * 1024; // 5 GiB
  static const int tier2MinDiskBytes = 8 * 1024 * 1024 * 1024; // 8 GiB

  final CapabilityFetcher _fetcher;

  static Future<DeviceCapabilities> _defaultFetch() async {
    if (kIsWeb) {
      return const DeviceCapabilities(
        platform: 'web',
        totalRamBytes: 0,
        availRamBytes: 0,
        freeDiskBytes: 0,
        totalDiskBytes: 0,
        lowMemory: false,
        abis: [],
        deviceModel: 'Web Browser',
        isWeb: true,
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>('getCapabilities');
      if (raw != null) return DeviceCapabilities.fromMap(raw);
    } catch (_) {}
    return const DeviceCapabilities(
      platform: 'unknown',
      totalRamBytes: 0,
      availRamBytes: 0,
      freeDiskBytes: 0,
      totalDiskBytes: 0,
      lowMemory: false,
      abis: [],
      deviceModel: 'Mobile Device',
    );
  }

  Future<DeviceEligibilityReport> evaluate() async {
    final caps = await _fetcher();
    return evaluateCapabilities(caps);
  }

  static DeviceEligibilityReport evaluateCapabilities(DeviceCapabilities caps) {
    if (caps.isWeb) {
      const msg = 'On-device Gemma 4 models run on Android and iOS devices only.';
      return DeviceEligibilityReport(
        capabilities: caps,
        tier1: const TierEligibility(
          tier: LocalModelTier.fastCreator,
          eligible: false,
          recommended: false,
          reason: msg,
        ),
        tier2: const TierEligibility(
          tier: LocalModelTier.proDirector,
          eligible: false,
          recommended: false,
          reason: msg,
        ),
      );
    }

    if (caps.totalRamBytes > 0 && !caps.supportsArm64) {
      const msg = 'Requires a 64-bit ARM (arm64) mobile processor.';
      return DeviceEligibilityReport(
        capabilities: caps,
        tier1: const TierEligibility(
          tier: LocalModelTier.fastCreator,
          eligible: false,
          recommended: false,
          reason: msg,
        ),
        tier2: const TierEligibility(
          tier: LocalModelTier.proDirector,
          eligible: false,
          recommended: false,
          reason: msg,
        ),
      );
    }

    final ramKnown = caps.totalRamBytes > 0;
    final diskKnown = caps.freeDiskBytes > 0;

    final t1RamOk = !ramKnown || caps.totalRamBytes >= tier1MinRamBytes;
    final t1DiskOk = !diskKnown || caps.freeDiskBytes >= tier1MinDiskBytes;
    final t1Eligible = ramKnown && t1RamOk && t1DiskOk;

    String? t1Reason;
    if (!ramKnown) {
      t1Reason = 'Unable to verify device RAM.';
    } else if (!t1RamOk) {
      t1Reason =
          'Needs at least 6–8 GB RAM (detected ${caps.totalRamGb.toStringAsFixed(1)} GB).';
    } else if (!t1DiskOk) {
      t1Reason =
          'Needs at least 5.0 GB free storage (${caps.freeDiskGb.toStringAsFixed(1)} GB free).';
    }

    final t2RamOk = ramKnown && caps.totalRamBytes >= tier2MinRamBytes;
    final t2DiskOk = !diskKnown || caps.freeDiskBytes >= tier2MinDiskBytes;
    final t2Eligible = t2RamOk && t2DiskOk;

    String? t2Reason;
    if (!ramKnown) {
      t2Reason = 'Unable to verify device RAM.';
    } else if (!t2RamOk) {
      t2Reason =
          'Requires 12–16 GB RAM (detected ${caps.totalRamGb.toStringAsFixed(1)} GB).';
    } else if (!t2DiskOk) {
      t2Reason =
          'Needs at least 8.0 GB free storage (${caps.freeDiskGb.toStringAsFixed(1)} GB free).';
    }

    return DeviceEligibilityReport(
      capabilities: caps,
      tier1: TierEligibility(
        tier: LocalModelTier.fastCreator,
        eligible: t1Eligible,
        recommended: t1Eligible && !t2Eligible,
        reason: t1Reason,
      ),
      tier2: TierEligibility(
        tier: LocalModelTier.proDirector,
        eligible: t2Eligible,
        recommended: t2Eligible,
        reason: t2Reason,
      ),
    );
  }
}
