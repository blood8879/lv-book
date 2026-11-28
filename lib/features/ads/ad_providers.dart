import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ad_manager.dart';
import 'ad_settings_repository.dart';
import 'rewarded_unlock.dart';

final adSettingsRepositoryProvider = Provider<AdSettingsRepository>((ref) {
  return AdSettingsRepository();
});

final adsRemovedProvider = FutureProvider<bool>((ref) {
  return ref.watch(adSettingsRepositoryProvider).areAdsRemoved();
});

/// Rewarded ad loader for this build, or null when the "watch an ad"
/// option must stay hidden (no ads on this platform, or a release build
/// without a live rewarded unit). Overridden in tests.
final rewardedAdLoaderProvider = Provider<RewardedAdLoader?>((ref) {
  if (!AdManager.supportsMobileAds) return null;
  final unitId = AdManager.rewardedId;
  return unitId == null ? null : GoogleRewardedAdLoader(unitId);
});
