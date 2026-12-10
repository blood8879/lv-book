import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdManager {
  static const String _banner1LiveId = 'ca-app-pub-7612314432840835/8338000107';
  static const String _banner2LiveId = 'ca-app-pub-7612314432840835/2531139657';
  static const String _interstitialLiveId =
      'ca-app-pub-7612314432840835/4202267796';

  // Google's official Android test units. Debug builds always use these so
  // development never requests (or accidentally clicks) live ads — invalid
  // traffic can get the AdMob account suspended.
  static const String _testBannerId = 'ca-app-pub-3940256099942544/9214589741';
  static const String _testInterstitialId =
      'ca-app-pub-3940256099942544/1033173712';

  static String get banner1Id => resolveUnitId(_banner1LiveId, _testBannerId);
  static String get banner2Id => resolveUnitId(_banner2LiveId, _testBannerId);
  static String get interstitialId =>
      resolveUnitId(_interstitialLiveId, _testInterstitialId);

  @visibleForTesting
  static String resolveUnitId(
    String liveId,
    String testId, {
    bool isDebug = kDebugMode,
  }) => isDebug ? testId : liveId;

  // Android 네이티브 유닛 'lv_book_native'(AdMob, 2026-10-04 생성).
  // TODO(ads): iOS 유닛은 iOS AdMob 앱 등록 후 채울 것. 비어 있는 동안 릴리스
  // 빌드는 네이티브 광고를 요청하지 않으며(NativeAdCard는 높이 0으로 숨김),
  // 디버그 빌드만 구글 공식 테스트 유닛으로 광고를 띄운다.
  static const String _nativeAndroidId =
      'ca-app-pub-7612314432840835/2090884745';
  static const String _nativeIosId = '';

  static const String _testNativeAndroidId =
      'ca-app-pub-3940256099942544/2247696110';
  static const String _testNativeIosId =
      'ca-app-pub-3940256099942544/3986624511';

  /// Native ad unit to request, or null when none should be requested.
  ///
  /// Release builds never fall back to Google's test unit, so production can't
  /// show a "Test Ad" placeholder before a real unit is configured.
  static String? get nativeId => resolveNativeId(
    isIOS: defaultTargetPlatform == TargetPlatform.iOS,
    isDebug: kDebugMode,
  );

  static bool get hasNativeUnit => nativeId != null;

  @visibleForTesting
  static String? resolveNativeId({
    required bool isIOS,
    required bool isDebug,
    String? realAndroidId,
    String? realIosId,
  }) {
    // Debug builds always use Google's test unit so development never
    // requests (or accidentally clicks) live ads.
    if (isDebug) return isIOS ? _testNativeIosId : _testNativeAndroidId;
    final real = isIOS
        ? (realIosId ?? _nativeIosId)
        : (realAndroidId ?? _nativeAndroidId);
    return real.isNotEmpty ? real : null;
  }

  // ── Rewarded (보상형) ── one-time unlock of a Pro export (profile PDF).
  // Android 유닛 'lv_book_rewarded_profile'(AdMob, 2026-11-29 생성). iOS는 비어
  // 있어 릴리스에서 선택지를 숨긴다(디버그는 항상 구글 테스트 유닛).
  static const String _rewardedAndroidLiveId =
      'ca-app-pub-7612314432840835/1817405625';
  static const String _rewardedIosLiveId = '';
  static const String _testRewardedAndroidId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String _testRewardedIosId =
      'ca-app-pub-3940256099942544/1712485313';

  /// Rewarded unit to request, or null when the rewarded option must stay
  /// hidden (release build without a configured unit).
  static String? get rewardedId => resolveOptionalUnitId(
    isIOS: defaultTargetPlatform == TargetPlatform.iOS,
    isDebug: kDebugMode,
    androidLiveId: _rewardedAndroidLiveId,
    iosLiveId: _rewardedIosLiveId,
    androidTestId: _testRewardedAndroidId,
    iosTestId: _testRewardedIosId,
  );

  // ── App open (앱 오프닝) ── cold start only, see AppOpenAdPolicy.
  // Android 유닛 'lv_book_app_open'(AdMob, 2026-11-29 생성). iOS는 비어 있어
  // 요청하지 않는다(디버그는 항상 구글 테스트 유닛).
  static const String _appOpenAndroidLiveId =
      'ca-app-pub-7612314432840835/1127140483';
  static const String _appOpenIosLiveId = '';
  static const String _testAppOpenAndroidId =
      'ca-app-pub-3940256099942544/9257395921';
  static const String _testAppOpenIosId =
      'ca-app-pub-3940256099942544/5575463023';

  /// App open unit to request, or null when none is configured (release).
  static String? get appOpenId => resolveOptionalUnitId(
    isIOS: defaultTargetPlatform == TargetPlatform.iOS,
    isDebug: kDebugMode,
    androidLiveId: _appOpenAndroidLiveId,
    iosLiveId: _appOpenIosLiveId,
    androidTestId: _testAppOpenAndroidId,
    iosTestId: _testAppOpenIosId,
  );

  /// Unit id for an optional format: debug builds ALWAYS get Google's test
  /// unit (AdMob invalid-traffic safety); release builds get the live unit,
  /// or null when it is not configured yet, so production never shows a
  /// "Test Ad" and the feature stays hidden.
  @visibleForTesting
  static String? resolveOptionalUnitId({
    required bool isIOS,
    required bool isDebug,
    required String androidLiveId,
    required String iosLiveId,
    required String androidTestId,
    required String iosTestId,
  }) {
    if (isDebug) return isIOS ? iosTestId : androidTestId;
    final live = isIOS ? iosLiveId : androidLiveId;
    return live.isNotEmpty ? live : null;
  }

  // TODO(ads): iOS AdMob 앱이 아직 없다. 위 배너/전면 ID는 Android 유닛이므로
  // iOS 앱을 등록하고 iOS 유닛 ID와 Info.plist의 GADApplicationIdentifier(현재
  // 구글 테스트 App ID)를 실제 값으로 바꾼 뒤 iOS를 다시 허용할 것.
  static bool get supportsMobileAds {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android;
  }

  /// True once the Mobile Ads SDK finished initializing in this process.
  /// Startup ads (the app open ad) are never requested before that.
  static bool get isInitialized => _initialized;
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (!supportsMobileAds) return;
    await MobileAds.instance.initialize();
    _initialized = true;
  }

  static BannerAd createBannerAd(
    String adUnitId, {
    required Function onLoaded,
    required Function onFailed,
  }) {
    return BannerAd(
      adUnitId: adUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) => onLoaded(),
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          onFailed();
        },
      ),
    );
  }

  static Future<InterstitialAd?> loadInterstitialAd() async {
    if (!supportsMobileAds) return null;

    InterstitialAd? interstitialAd;
    await InterstitialAd.load(
      adUnitId: interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          interstitialAd = ad;
        },
        onAdFailedToLoad: (error) {
          interstitialAd = null;
        },
      ),
    );
    // Wait briefly for callback
    await Future.delayed(const Duration(seconds: 1));
    return interstitialAd;
  }
}
