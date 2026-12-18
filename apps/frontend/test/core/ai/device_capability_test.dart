import 'package:flutter_test/flutter_test.dart';
import 'package:social_studio_mobile/core/ai/device_capability_service.dart';

void main() {
  const gb = 1024 * 1024 * 1024;

  test('4 GB phone is ineligible for both Gemma 4 tiers', () {
    final report = DeviceCapabilityService.evaluateCapabilities(
      const DeviceCapabilities(
        platform: 'android',
        totalRamBytes: 4 * gb,
        availRamBytes: 2 * gb,
        freeDiskBytes: 30 * gb,
        totalDiskBytes: 64 * gb,
        lowMemory: false,
        abis: ['arm64-v8a'],
        deviceModel: 'Budget Phone',
      ),
    );
    expect(report.tier1.eligible, isFalse);
    expect(report.tier2.eligible, isFalse);
    expect(report.hasAnyEligibleTier, isFalse);
    expect(report.recommendedTier, isNull);
  });

  test('8 GB phone (7.4 GiB reported) recommends Tier 1 (E2B) and locks Tier 2 (E4B)', () {
    final report = DeviceCapabilityService.evaluateCapabilities(
      DeviceCapabilities(
        platform: 'android',
        totalRamBytes: (7.4 * gb).round(),
        availRamBytes: (3.8 * gb).round(),
        freeDiskBytes: 20 * gb,
        totalDiskBytes: 128 * gb,
        lowMemory: false,
        abis: const ['arm64-v8a'],
        deviceModel: 'Pixel 8',
      ),
    );
    expect(report.tier1.eligible, isTrue);
    expect(report.tier1.recommended, isTrue);
    expect(report.tier2.eligible, isFalse);
    expect(report.tier2.reason, contains('12–16 GB'));
    expect(report.recommendedTier, LocalModelTier.fastCreator);
  });

  test('16 GB phone (15.2 GiB reported) allows both tiers and recommends Tier 2 (E4B)', () {
    final report = DeviceCapabilityService.evaluateCapabilities(
      DeviceCapabilities(
        platform: 'android',
        totalRamBytes: (15.2 * gb).round(),
        availRamBytes: (9.5 * gb).round(),
        freeDiskBytes: 40 * gb,
        totalDiskBytes: 256 * gb,
        lowMemory: false,
        abis: const ['arm64-v8a'],
        deviceModel: 'Flagship Ultra',
      ),
    );
    expect(report.tier1.eligible, isTrue);
    expect(report.tier2.eligible, isTrue);
    expect(report.tier2.recommended, isTrue);
    expect(report.recommendedTier, LocalModelTier.proDirector);
  });

  test('Insufficient storage blocks download even on 16 GB RAM', () {
    final report = DeviceCapabilityService.evaluateCapabilities(
      const DeviceCapabilities(
        platform: 'android',
        totalRamBytes: 16 * gb,
        availRamBytes: 10 * gb,
        freeDiskBytes: 3 * gb,
        totalDiskBytes: 128 * gb,
        lowMemory: false,
        abis: ['arm64-v8a'],
        deviceModel: 'Full Storage Phone',
      ),
    );
    expect(report.tier1.eligible, isFalse);
    expect(report.tier1.reason, contains('free storage'));
    expect(report.tier2.eligible, isFalse);
  });
}
