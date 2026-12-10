import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ad_consent.dart';
import 'ad_manager.dart';

/// The single switch for every ad request (banner, native, interstitial,
/// rewarded, app open): [ready] is true only after UMP said ads may be
/// requested and the Mobile Ads SDK finished initializing. While it is
/// false nothing requests an ad.
///
/// Order (Google's official UMP sample), every launch:
/// 1. call [AdConsent.requestUpdate] (not awaited yet);
/// 2. right after the call, before it completes: if
///    [AdConsent.canRequestAds] is already true (UMP's stored result of an
///    earlier session, e.g. consent given before or no consent needed in
///    this region), initialize the SDK at once and allow ads, in parallel
///    with the update;
/// 3. when the update completes, [AdConsent.showFormIfRequired] if needed,
///    then check [AdConsent.canRequestAds] again: initialize if it became
///    true; if it is false, [ready] goes (or stays) false and nothing more
///    is requested.
///
/// What [AdConsent.canRequestAds] means (UMP): true when the consent status
/// is NOT_REQUIRED (outside the regulated regions) or OBTAINED, i.e. the
/// user has made a choice in the form, **including "Do not consent"** or
/// withdrawing personalised ads in the privacy options. Ads are then still
/// requested; Google picks non-personalised or limited ads from the IAB TCF
/// string UMP stored. It is false while no choice exists yet (REQUIRED /
/// UNKNOWN), and only then does this gate keep every request off. So a
/// refusal does not by itself guarantee zero ad requests.
///
/// The app keeps no consent cache of its own: step 2 only reads UMP's own
/// stored state (false on a first launch, so nothing is initialized or
/// requested before the update). A failed update also leaves the decision
/// to that state, as Google's samples do.
class AdsGate extends ChangeNotifier {
  final AdConsent? _consent;
  final Future<void> Function() _initializeSdk;

  AdsGate({required AdConsent consent, Future<void> Function()? initializeSdk})
    : _consent = consent,
      _initializeSdk = initializeSdk ?? AdManager.initialize;

  /// Never ready: platforms without ads, and tests that do not opt in.
  AdsGate.disabled() : _consent = null, _initializeSdk = _noInit;

  static Future<void> _noInit() async {}

  bool _ready = false;
  bool _sdkInitialized = false;
  bool _privacyOptionsRequired = false;
  bool _analyticsAllowed = false;
  bool _analyticsDecided = false;
  bool _disposed = false;
  Future<void>? _starting;
  Future<void>? _initializing;

  /// Ads may be requested now.
  bool get ready => _ready;

  /// Settings shows the privacy options entry.
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  /// UMP allows Google Analytics (outside EEA / UK / CH, or analytics
  /// consent given). False until the consent flow decided, and whenever UMP
  /// cannot tell. The usage-statistics switch applies on top.
  bool get analyticsAllowed => _analyticsAllowed;

  /// The consent flow has given an analytics answer ([analyticsAllowed] is
  /// meaningful; before that "false" only means "not decided yet").
  bool get analyticsDecided => _analyticsDecided;

  /// Runs the consent flow once per process (later calls share it). Never
  /// throws.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    final consent = _consent;
    if (consent == null) return;
    try {
      final update = consent.requestUpdate();
      if (await consent.canRequestAds()) await _initialize();
      final updated = await update;
      if (updated) await consent.showFormIfRequired();
      await _apply(await consent.canRequestAds());
      await _refreshPrivacyOptions();
      await _refreshAnalytics();
    } catch (error) {
      debugPrint('Ad consent failed: $error');
    }
  }

  /// The privacy options form (Settings). Afterwards [ready] follows
  /// [AdConsent.canRequestAds] again: new requests stop only if UMP no
  /// longer allows them. Refusing or withdrawing consent there normally
  /// keeps the status OBTAINED, so requests continue and Google serves
  /// non-personalised or limited ads per the updated TCF string.
  Future<void> showPrivacyOptions() async {
    final consent = _consent;
    if (consent == null) return;
    try {
      await consent.showPrivacyOptions();
      await _apply(await consent.canRequestAds());
      await _refreshPrivacyOptions();
      await _refreshAnalytics();
    } catch (error) {
      debugPrint('Ad privacy options failed: $error');
    }
  }

  /// Completes with [ready] as soon as it is true, or with false after
  /// [timeout].
  Future<bool> waitUntilReady(Duration timeout) {
    if (_ready) return Future.value(true);
    final done = Completer<bool>();
    late final Timer timer;
    void listener() {
      if (_ready && !done.isCompleted) {
        timer.cancel();
        removeListener(listener);
        done.complete(true);
      }
    }

    timer = Timer(timeout, () {
      if (_disposed) return;
      removeListener(listener);
      if (!done.isCompleted) done.complete(_ready);
    });
    addListener(listener);
    return done.future;
  }

  Future<void> _apply(bool allowed) async {
    if (allowed) {
      await _initialize();
    } else {
      _setReady(false);
    }
  }

  Future<void> _initialize() async {
    if (!_sdkInitialized) {
      await (_initializing ??= _runInitialize());
    }
    if (_sdkInitialized) _setReady(true);
  }

  Future<void> _runInitialize() async {
    try {
      await _initializeSdk();
      _sdkInitialized = true;
    } catch (error) {
      debugPrint('Mobile Ads init failed: $error');
      _initializing = null;
    }
  }

  Future<void> _refreshAnalytics() async {
    final consent = _consent;
    if (consent == null) return;
    final allowed =
        await consent.analyticsConsent() == AnalyticsConsent.allowed;
    if (_analyticsDecided && allowed == _analyticsAllowed) return;
    _analyticsDecided = true;
    _analyticsAllowed = allowed;
    _notify();
  }

  Future<void> _refreshPrivacyOptions() async {
    final required = await _consent?.privacyOptionsRequired() ?? false;
    if (required == _privacyOptionsRequired) return;
    _privacyOptionsRequired = required;
    _notify();
  }

  void _setReady(bool value) {
    if (_ready == value) return;
    _ready = value;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The app's [AdsGate]. Overridden in `main` with the UMP-backed gate; the
/// default never allows ads (tests, platforms without ads).
final adsGateProvider = ChangeNotifierProvider<AdsGate>(
  (ref) => AdsGate.disabled(),
);

/// Whether ads may be requested now (see [AdsGate.ready]).
final adsReadyProvider = Provider<bool>(
  (ref) => ref.watch(adsGateProvider).ready,
);
