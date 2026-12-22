import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart'
    show BillingResponse, BillingResultWrapper;

import '../../l10n/l10n.dart';
import '../ads/ad_settings_repository.dart';
import '../analytics/analytics_events.dart';
import '../analytics/analytics_service.dart';
import 'owned_purchases_source.dart';
import 'reported_purchases_store.dart';

export 'owned_purchases_source.dart';
export 'reported_purchases_store.dart';

/// What happened in the last purchase/restore step. The controller stores a
/// code (plus optional technical detail); the UI renders it with
/// [PurchaseNotice.localizedMessage] in the app language.
enum PurchaseNoticeCode {
  storeUnsupportedPlatform,
  updateError,
  storeUnavailable,
  productLoadError,
  productNotFound,
  storeInitError,
  productNotReady,
  startError,
  startFailed,
  restoreError,
  nothingToRestore,
  pending,
  proActivated,
  purchaseError,
  canceled,

  /// Google Play billing cannot be used on this device / account (no Google
  /// account, Play Store missing or out of date, billing not supported).
  billingUnavailable,
}

/// Why the Pro product is missing after the last load. Also the
/// `pro_purchase_failed` reason of a Buy tap without a product.
enum ProductUnavailableReason {
  /// `isAvailable()` false, or the store answered the query with an error
  /// (or threw): billing is not usable on this device / account right now.
  storeUnavailable,

  /// The query returned no Pro product while Play itself answered (it
  /// reported the account's billing country): Pro is not sold in that
  /// country.
  productNotFound,

  /// Play did not really answer: the query timed out, or it came back empty
  /// and Play's billing country could not be read either (offline, weak
  /// signal; the plugin hides the query's response code).
  timeout;

  /// `pro_purchase_failed.reason` value.
  String get analyticsReason => switch (this) {
    storeUnavailable => AnalyticsValues.storeUnavailable,
    productNotFound => AnalyticsValues.productNotFound,
    timeout => AnalyticsValues.timeout,
  };

  /// What the user is told (tap notice and the hint under the Buy button).
  /// product_not_found gets the connection notice, not a "not sold in your
  /// country" one: the Android plugin hides the product query's response
  /// code, so a transient query failure in a country where Pro is sold
  /// cannot be ruled out (PR #7 cross-check M1). The analytics reason (with
  /// `country`) still records it.
  PurchaseNoticeCode get noticeCode => switch (this) {
    storeUnavailable => PurchaseNoticeCode.billingUnavailable,
    productNotFound || timeout => PurchaseNoticeCode.productNotReady,
  };
}

@immutable
class PurchaseNotice {
  final PurchaseNoticeCode code;

  /// Technical detail (exception text, store error message, product id).
  final String? detail;

  const PurchaseNotice(this.code, [this.detail]);

  /// Whether the notice should be shown as an error rather than a success.
  bool get isError => switch (code) {
    PurchaseNoticeCode.pending || PurchaseNoticeCode.proActivated => false,
    _ => true,
  };

  String localizedMessage(AppLocalizations l10n) {
    final detail = this.detail ?? '';
    return switch (code) {
      PurchaseNoticeCode.storeUnsupportedPlatform =>
        l10n.purchaseStoreUnsupportedPlatform,
      PurchaseNoticeCode.updateError => l10n.purchaseUpdateError(detail),
      PurchaseNoticeCode.storeUnavailable => l10n.purchaseStoreUnavailable,
      PurchaseNoticeCode.productLoadError => l10n.purchaseProductLoadError(
        detail,
      ),
      PurchaseNoticeCode.productNotFound => l10n.purchaseProductNotFound(
        detail,
      ),
      PurchaseNoticeCode.storeInitError => l10n.purchaseStoreInitError(detail),
      PurchaseNoticeCode.productNotReady => l10n.purchaseProductNotReady,
      PurchaseNoticeCode.startError => l10n.purchaseStartError(detail),
      PurchaseNoticeCode.startFailed => l10n.purchaseStartFailed,
      PurchaseNoticeCode.restoreError => l10n.purchaseRestoreError(detail),
      PurchaseNoticeCode.nothingToRestore => l10n.purchaseNothingToRestore,
      PurchaseNoticeCode.pending => l10n.purchasePendingMessage,
      PurchaseNoticeCode.proActivated => l10n.purchaseProActivatedMessage,
      // The store's own error text is already localized by the store.
      PurchaseNoticeCode.purchaseError =>
        (this.detail?.trim().isNotEmpty ?? false)
            ? this.detail!
            : l10n.purchaseFailedMessage,
      PurchaseNoticeCode.canceled => l10n.purchaseCanceledMessage,
      PurchaseNoticeCode.billingUnavailable =>
        l10n.purchaseBillingUnavailableMessage,
    };
  }

  @override
  bool operator ==(Object other) =>
      other is PurchaseNotice && other.code == code && other.detail == detail;

  @override
  int get hashCode => Object.hash(code, detail);
}

class PurchaseController extends ChangeNotifier {
  static const proProductId = 'lv_book_pro';

  /// Legacy Korean text of [PurchaseNoticeCode.nothingToRestore].
  static String get noPurchasesToRestoreMessage =>
      l10nKo.purchaseNothingToRestore;

  final AdSettingsRepository adSettingsRepository;
  final InAppPurchase _inAppPurchase;

  /// Called after the Pro entitlement is persisted (purchase or restore), so
  /// app-wide state such as `adsRemovedProvider` can refresh immediately.
  final VoidCallback? onEntitlementChanged;

  /// Pro funnel events (`pro_purchase_*`, `pro_restore`).
  final AnalyticsService analytics;

  /// Upper bound for the store's restore call itself.
  final Duration restoreTimeout;

  /// How long to wait for restored purchase events after the store reports the
  /// restore finished. Stores deliver nothing when there is nothing to restore.
  final Duration restoreGracePeriod;

  /// Upper bound for the owned-purchases query (startup sync and Android
  /// restore). A timeout counts as a failed query: nothing changes.
  final Duration ownedPurchasesTimeout;

  /// Upper bound for each store availability / product details query.
  final Duration productQueryTimeout;

  /// Waits between automatic product reloads after a failed load
  /// (exponential backoff). After the last one the controller stops retrying
  /// on its own; tapping Buy or Restore still reloads right away.
  final List<Duration> productRetryDelays;

  static const defaultProductRetryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 16),
    Duration(seconds: 32),
  ];

  /// In-flight product load, shared by concurrent callers.
  Future<bool>? _productLoad;
  Timer? _productRetryTimer;
  int _productRetryAttempt = 0;
  bool _productLoadFailed = false;

  /// Why the last load produced no product (null after a successful load).
  ProductUnavailableReason? _productUnavailableReason;

  /// Reasons already logged as `pro_purchase_failed` in this run: each one
  /// at most once per app run, however often Buy is tapped.
  final _loggedUnavailableReasons = <ProductUnavailableReason>{};

  /// After a Buy tap whose reload still found no product, Buy is ignored
  /// (and the button disabled) for this long, so repeated taps do not
  /// hammer the store or stack notices.
  final Duration buyRetryCooldown;
  Timer? _buyRetryCooldownTimer;
  bool _entitlementSyncStarted = false;
  final _queryTimers = <Timer>{};

  /// Order IDs already reported (`pro_purchase_success` + `purchase`, or
  /// `pro_restored`), persisted across launches by [reportedPurchasesStore].
  final ReportedPurchasesStore reportedPurchasesStore;
  Set<String>? _reportedOrderIds;

  /// One shared load of [reportedPurchasesStore], so concurrent claims for
  /// the same order see the same set (only the first one wins).
  Future<Set<String>>? _reportedLoad;

  /// Per order ID: how it is reported (sale or restored, and source). Decided
  /// once, by whichever path sees the order first; later paths reuse it.
  final _orderDecisions = <String, _OrderDecision>{};

  /// A purchase started here counts as a sale when it completes within this
  /// window, even if the app was closed meanwhile.
  static const purchaseStartWindow = Duration(days: 7);

  /// Clock for [purchaseStartWindow] (injectable for tests).
  final DateTime Function() clock;

  PurchaseStartRecord? _startRecord;
  bool _startRecordLoaded = false;

  /// Waits between acknowledge retries within this run when Play answers an
  /// acknowledge with an error (Play refunds purchases that stay
  /// unacknowledged for 3 days). After the last one the token is released so
  /// a later Restore / next launch sync acknowledges it.
  final List<Duration> acknowledgeRetryDelays;

  static const defaultAcknowledgeRetryDelays = [
    Duration(seconds: 5),
    Duration(seconds: 30),
    Duration(minutes: 2),
    Duration(minutes: 10),
    Duration(minutes: 30),
  ];

  final _acknowledgeRetryTimers = <Timer>{};

  /// Purchase tokens acknowledged (or being acknowledged) by this process, so
  /// the purchase stream and the owned-purchases sync acknowledge once.
  final _acknowledgedTokens = <String>{};

  /// Set synchronously when [buyPro] starts, before any await, so a second
  /// tap (or Restore) cannot start another purchase flow meanwhile.
  bool _buyStarting = false;

  /// A `pro_purchase_start` was logged and its outcome (success, cancel,
  /// failure) not yet. Every attempt logs at most one outcome: Play reports
  /// a failed launch both as `launchBillingFlow`'s result and again on the
  /// purchase stream, which must not count as a second failure.
  bool _attemptOpen = false;

  /// `buyNonConsumable` has not returned yet. A product-less copy of a
  /// billing result that arrives meanwhile is only remembered
  /// ([_launchEcho]): the plugin may still reconnect and launch again
  /// (SERVICE_DISCONNECTED), so it is not this attempt's outcome yet.
  bool _launchInFlight = false;
  PurchaseDetails? _launchEcho;

  /// Set while a failed launch waits for Play's copy of the result on the
  /// stream (it carries the response code, e.g. ITEM_ALREADY_OWNED).
  Completer<PurchaseDetails>? _launchEchoWaiter;

  /// How long a failed launch waits for that copy before it is logged as
  /// `start_failed`. Billing posts it to the main looper right after
  /// returning, so it normally arrives within milliseconds.
  final Duration launchEchoWait;

  /// GA4 `purchase` events waiting for the product price (logged when the
  /// product loads).
  final _deferredPurchaseLogs = <PurchaseDetails>[];

  /// The product (price, currency) the current purchase flow was started
  /// with; the GA4 `purchase` value uses it rather than a later reload.
  ProductDetails? _purchaseStartProduct;

  OwnedPurchasesSource? _ownedPurchasesSource;
  PlayCountrySource? _playCountrySource;

  /// Play billing country from the last successful country lookup
  /// (`country` of `pro_purchase_failed{product_not_found}`).
  String? _playCountry;

  /// Bumped whenever the purchase stream grants Pro, so an owned-purchases
  /// snapshot taken before that grant never revokes it.
  int _grantEpoch = 0;

  Timer? _restoreTimer;
  bool _restoreInProgress = false;
  int _messageSerial = 0;

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  ProductDetails? _proProduct;
  bool _storeAvailable = false;
  bool _loading = false;
  bool _purchasePending = false;
  PurchaseNotice? _notice;

  PurchaseController({
    required this.adSettingsRepository,
    InAppPurchase? inAppPurchase,
    this.onEntitlementChanged,
    this.analytics = const NoopAnalyticsService(),
    this.restoreTimeout = const Duration(seconds: 30),
    this.restoreGracePeriod = const Duration(seconds: 3),
    this.ownedPurchasesTimeout = const Duration(seconds: 15),
    this.productQueryTimeout = const Duration(seconds: 15),
    this.productRetryDelays = defaultProductRetryDelays,
    OwnedPurchasesSource? ownedPurchasesSource,
    ReportedPurchasesStore? reportedPurchasesStore,
    this.clock = DateTime.now,
    this.acknowledgeRetryDelays = defaultAcknowledgeRetryDelays,
    this.launchEchoWait = const Duration(milliseconds: 1500),
    this.buyRetryCooldown = const Duration(seconds: 3),
    PlayCountrySource? playCountrySource,
  }) : _playCountrySource = playCountrySource,
       reportedPurchasesStore =
           reportedPurchasesStore ?? MemoryReportedPurchasesStore(),
       _inAppPurchase = inAppPurchase ?? InAppPurchase.instance,
       _ownedPurchasesSource = ownedPurchasesSource;

  /// Android reports currently-owned purchases (refunds excluded) directly;
  /// iOS keeps the restore-stream behaviour.
  static bool get _usesOwnedPurchasesQuery =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get supportsStorePurchases {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  ProductDetails? get proProduct => _proProduct;
  bool get storeAvailable => _storeAvailable;

  /// True while the store / Pro product is being (re)loaded. The Buy button
  /// stays disabled meanwhile.
  bool get loading => _loading;

  /// The last product load did not produce a purchasable Pro product (store
  /// unavailable, query error, product missing, timeout). The UI shows a
  /// connection hint; Buy reloads the product before purchasing.
  bool get productLoadFailed => !_loading && _productLoadFailed;

  /// Why the product is missing while [productLoadFailed]; null otherwise.
  /// Without a load (the purchase stream could not even be subscribed) the
  /// reason falls back to storeUnavailable, as on a Buy tap.
  ProductUnavailableReason? get productUnavailableReason => productLoadFailed
      ? (_productUnavailableReason ?? ProductUnavailableReason.storeUnavailable)
      : null;

  /// Buy was just tapped and the product still could not be loaded: Buy is
  /// disabled for [buyRetryCooldown].
  bool get buyRetryCoolingDown => _buyRetryCooldownTimer?.isActive ?? false;

  /// A purchase or restore is in progress (including the moments before the
  /// Play sheet opens); Buy and Restore stay disabled.
  bool get purchasePending =>
      _purchasePending || _buyStarting || _restoreInProgress;

  /// Last purchase/restore notice; render with
  /// [PurchaseNotice.localizedMessage].
  PurchaseNotice? get notice => _notice;

  /// Legacy Korean text of [notice].
  String? get message => _notice?.localizedMessage(l10nKo);

  /// Increments every time [notice] is set, so listeners can show the same
  /// text twice in a row (e.g. two restores with nothing to restore).
  int get messageSerial => _messageSerial;

  bool _disposed = false;

  void _setMessage(PurchaseNotice? value) {
    _notice = value;
    if (value != null) _messageSerial++;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    if (_subscription != null) return;

    _setMessage(null);

    if (!supportsStorePurchases) {
      _loading = false;
      _storeAvailable = false;
      _setMessage(
        const PurchaseNotice(PurchaseNoticeCode.storeUnsupportedPlatform),
      );
      _notify();
      return;
    }

    try {
      _subscription = _inAppPurchase.purchaseStream.listen(
        _handlePurchaseUpdates,
        onDone: () => _subscription?.cancel(),
        onError: (Object error) {
          _finishRestore();
          _purchasePending = false;
          _setMessage(PurchaseNotice(PurchaseNoticeCode.updateError, '$error'));
          _notify();
        },
      );
    } catch (error) {
      _storeAvailable = false;
      _productLoadFailed = true;
      _setMessage(PurchaseNotice(PurchaseNoticeCode.storeInitError, '$error'));
      _notify();
      return;
    }

    // The first load reports why it went wrong; background retries stay
    // silent so they never pop a message on their own.
    final ok = await _loadProduct(reportFailure: true);
    await _afterProductLoad(ok);
  }

  /// Loads store availability and the Pro product. Concurrent callers share
  /// one in-flight load. Returns whether a purchasable product is ready.
  Future<bool> _loadProduct({bool reportFailure = false}) {
    return _productLoad ??= _runProductLoad(
      reportFailure: reportFailure,
    ).whenComplete(() => _productLoad = null);
  }

  Future<bool> _runProductLoad({required bool reportFailure}) async {
    _loading = true;
    _notify();

    PurchaseNotice? failure;
    ProductUnavailableReason? reason;
    try {
      _storeAvailable = await _bounded(_inAppPurchase.isAvailable());
      if (!_storeAvailable) {
        reason = ProductUnavailableReason.storeUnavailable;
        failure = const PurchaseNotice(PurchaseNoticeCode.storeUnavailable);
      } else {
        final response = await _bounded(
          _inAppPurchase.queryProductDetails({proProductId}),
        );
        if (response.error != null) {
          reason = ProductUnavailableReason.storeUnavailable;
          failure = PurchaseNotice(
            PurchaseNoticeCode.productLoadError,
            response.error!.message,
          );
        } else if (response.productDetails.isEmpty) {
          if (await _playAnswered()) {
            reason = ProductUnavailableReason.productNotFound;
            failure = const PurchaseNotice(PurchaseNoticeCode.productNotReady);
          } else {
            reason = ProductUnavailableReason.timeout;
            failure = const PurchaseNotice(PurchaseNoticeCode.productNotReady);
          }
        } else {
          _proProduct = response.productDetails.first;
        }
      }
    } on TimeoutException {
      reason = ProductUnavailableReason.timeout;
      failure = const PurchaseNotice(
        PurchaseNoticeCode.storeInitError,
        'timeout',
      );
    } catch (error) {
      reason = ProductUnavailableReason.storeUnavailable;
      failure = PurchaseNotice(PurchaseNoticeCode.storeInitError, '$error');
    }

    final ok = _proProduct != null;
    _loading = false;
    _productLoadFailed = !ok;
    _productUnavailableReason = ok
        ? null
        : (reason ?? ProductUnavailableReason.storeUnavailable);
    if (!ok && reportFailure && failure != null) _setMessage(failure);
    _notify();
    return ok;
  }

  /// Whether Play answered for this account (its billing country could be
  /// read; kept in [_playCountry] for the product_not_found log). Never
  /// throws; a failure, timeout or empty country counts as no answer.
  Future<bool> _playAnswered() async {
    try {
      final source = _playCountrySource ??= AndroidPlayCountrySource(
        _inAppPurchase,
      );
      final country = await _bounded(source.countryCode());
      if (country == null || country.isEmpty) return false;
      _playCountry = country.toUpperCase();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Like `future.timeout(productQueryTimeout)`, but the timer is cancelled
  /// on [dispose] so a store that never answers leaves no pending timer.
  Future<T> _bounded<T>(Future<T> future) {
    final completer = Completer<T>();
    late final Timer timer;
    timer = Timer(productQueryTimeout, () {
      _queryTimers.remove(timer);
      if (!completer.isCompleted) {
        completer.completeError(TimeoutException(null, productQueryTimeout));
      }
    });
    _queryTimers.add(timer);
    future.then(
      (value) {
        timer.cancel();
        _queryTimers.remove(timer);
        if (!completer.isCompleted) completer.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        timer.cancel();
        _queryTimers.remove(timer);
        if (!completer.isCompleted) completer.completeError(error, stack);
      },
    );
    return completer.future;
  }

  /// Runs the one-time entitlement sync once the store is reachable, and
  /// schedules the next automatic reload while the product is missing.
  Future<void> _afterProductLoad(bool ok) async {
    if (_disposed) return;
    if (ok) {
      _productRetryTimer?.cancel();
      _productRetryTimer = null;
      _productRetryAttempt = 0;
      _flushDeferredPurchaseLogs();
    } else {
      _scheduleProductRetry();
    }
    if (_storeAvailable &&
        _usesOwnedPurchasesQuery &&
        !_entitlementSyncStarted) {
      _entitlementSyncStarted = true;
      await _syncEntitlementWithStore();
    }
  }

  void _scheduleProductRetry() {
    if (_disposed || _productRetryTimer?.isActive == true) return;
    if (_productRetryAttempt >= productRetryDelays.length) return;
    final delay = productRetryDelays[_productRetryAttempt++];
    _productRetryTimer = Timer(delay, () async {
      _productRetryTimer = null;
      if (_disposed || _proProduct != null) return;
      final ok = await _loadProduct();
      await _afterProductLoad(ok);
    });
  }

  /// Cancels the backoff timer and reloads right away (user action).
  Future<void> _reloadProductNow() async {
    _productRetryTimer?.cancel();
    _productRetryTimer = null;
    final ok = await _loadProduct();
    await _afterProductLoad(ok);
  }

  /// Silently aligns the local Pro flag with what Google Play says the account
  /// owns right now: delivers (and acknowledges) purchases that completed
  /// while the app was closed, and revokes refunded ones. A failed query
  /// changes nothing. Never throws.
  Future<void> _syncEntitlementWithStore() async {
    final epoch = _grantEpoch;
    final result = await _queryOwnedPurchases();
    if (_disposed || !result.succeeded) return;
    await _applyOwnedPurchases(
      result,
      epochAtQuery: epoch,
      source: AnalyticsValues.sourceStoreSync,
    );
  }

  /// Queries owned purchases; exceptions and timeouts become failures.
  Future<OwnedPurchasesResult> _queryOwnedPurchases() async {
    try {
      final source = _ownedPurchasesSource ??= AndroidOwnedPurchasesSource(
        _inAppPurchase,
      );
      return await source.query().timeout(ownedPurchasesTimeout);
    } on TimeoutException {
      return const OwnedPurchasesResult.failure('timeout');
    } catch (error) {
      return OwnedPurchasesResult.failure('$error');
    }
  }

  /// Applies a successful owned-purchases snapshot to the local flag.
  /// Returns the resulting entitlement: true (owned), false (absent), or
  /// null when the Pro purchase is still pending (flag left untouched).
  Future<bool?> _applyOwnedPurchases(
    OwnedPurchasesResult result, {
    required int epochAtQuery,
    required String source,
  }) async {
    final pro = result.purchases
        .where((p) => p.productID == proProductId)
        .toList();
    final owned = pro
        .where((p) => p.status == PurchaseStatus.purchased)
        .firstOrNull;
    try {
      final wasRemoved = await adSettingsRepository.areAdsRemoved();
      if (owned != null) {
        if (!wasRemoved) await adSettingsRepository.setAdsRemoved(true);
        if (owned.pendingCompletePurchase) {
          // Never acknowledged: a purchase this app instance did not see
          // complete. A sale when the purchase flow was started on this
          // device within [purchaseStartWindow] (completed while the app was
          // closed); otherwise (other device, older) pro_restored.
          final decision = await _decideFoundOrder(owned, source);
          await _acknowledge(owned);
          await _reportOrder(owned, decision);
        }
        if (!wasRemoved && !_disposed) onEntitlementChanged?.call();
        return true;
      }
      if (pro.any((p) => p.status == PurchaseStatus.pending)) return null;
      // A grant from the purchase stream after the snapshot was taken wins.
      if (wasRemoved && _grantEpoch == epochAtQuery) {
        await adSettingsRepository.setAdsRemoved(false);
        if (!_disposed) onEntitlementChanged?.call();
      }
      return _grantEpoch == epochAtQuery ? false : true;
    } catch (error) {
      debugPrint('Pro entitlement sync failed: $error');
      return owned != null ? true : null;
    }
  }

  Future<void> buyPro() async {
    if (purchasePending || _loading || buyRetryCoolingDown) return;
    _buyStarting = true;
    _notify();
    try {
      await _startPurchase();
    } finally {
      _buyStarting = false;
      _notify();
    }
  }

  Future<void> _startPurchase() async {
    if (_proProduct == null) {
      // The product could not be loaded earlier (offline at startup, store
      // hiccup): try again right now instead of failing until a restart.
      await _reloadProductNow();
      if (_disposed) return;
    }
    // The reload's first entitlement sync (or an earlier restore) may have
    // found that the account already owns Pro: do not open the Play sheet.
    if (await _alreadyPro()) {
      if (_disposed) return;
      _setMessage(const PurchaseNotice(PurchaseNoticeCode.proActivated));
      _notify();
      return;
    }
    if (_disposed || _purchasePending || _restoreInProgress) return;
    final product = _proProduct;
    if (product == null) {
      final reason =
          _productUnavailableReason ??
          ProductUnavailableReason.storeUnavailable;
      // Once per reason per app run: repeated taps on a device that cannot
      // buy are one finding, not one failure per tap.
      if (_loggedUnavailableReasons.add(reason)) {
        // product_not_found carries Play's billing country, so a "not found"
        // in a country where Pro is sold stands out in GA4 (cross-check M1).
        _logPurchaseFailed(
          reason.analyticsReason,
          country: reason == ProductUnavailableReason.productNotFound
              ? _playCountry
              : null,
        );
      }
      _startBuyRetryCooldown();
      _setMessage(PurchaseNotice(reason.noticeCode));
      _notify();
      return;
    }

    analytics.logEvent(AnalyticsEvents.proPurchaseStart);
    _attemptOpen = true;
    _purchasePending = true;
    _setMessage(null);
    _notify();

    _purchaseStartProduct = product;
    await _saveStartRecord(product);
    final purchaseParam = PurchaseParam(productDetails: product);
    bool started;
    _launchInFlight = true;
    _launchEcho = null;
    try {
      started = await _inAppPurchase.buyNonConsumable(
        purchaseParam: purchaseParam,
      );
    } catch (error) {
      _launchInFlight = false;
      _launchEcho = null;
      if (_closeAttempt()) {
        _logPurchaseFailed(
          AnalyticsValues.startFailed,
          code: AnalyticsValues.codeException,
        );
        _purchasePending = false;
        _setMessage(PurchaseNotice(PurchaseNoticeCode.startError, '$error'));
      }
      _notify();
      return;
    }
    _launchInFlight = false;
    var echo = _launchEcho;
    _launchEcho = null;
    if (_disposed) return;

    if (started) {
      // The sheet is open. An error copy seen during the call belonged to
      // a launch the plugin retried after reconnecting: the outcome comes
      // later on the stream. A cancel can only be this attempt's own.
      if (echo != null && echo.status == PurchaseStatus.canceled) {
        await _settleFailedLaunch(echo);
      }
      return;
    }

    // Billing returns the error first and posts the same result to the
    // purchase stream right after: wait briefly for that copy, so the
    // outcome follows its response code (already owned, cancel, error).
    if (echo == null && _attemptOpen) {
      final waiter = _launchEchoWaiter = Completer<PurchaseDetails>();
      try {
        echo = await waiter.future.timeout(launchEchoWait);
      } on TimeoutException {
        // No copy: a plain launch failure.
      } finally {
        _launchEchoWaiter = null;
      }
      if (_disposed) return;
    }
    await _settleFailedLaunch(echo);
  }

  void _startBuyRetryCooldown() {
    _buyRetryCooldownTimer?.cancel();
    if (buyRetryCooldown <= Duration.zero) {
      _buyRetryCooldownTimer = null;
      return;
    }
    _buyRetryCooldownTimer = Timer(buyRetryCooldown, () {
      _buyRetryCooldownTimer = null;
      _notify();
    });
  }

  /// The single outcome of a launch that did not open the Play sheet, from
  /// Play's copy of the result ([echo]) when there is one. No-op when the
  /// attempt was already settled.
  Future<void> _settleFailedLaunch(PurchaseDetails? echo) async {
    if (!_attemptOpen) return;
    if (echo == null) {
      _closeAttempt();
      _logPurchaseFailed(
        AnalyticsValues.startFailed,
        code: AnalyticsValues.codeUnknown,
      );
      _purchasePending = false;
      _setMessage(const PurchaseNotice(PurchaseNoticeCode.startFailed));
    } else if (echo.status == PurchaseStatus.canceled) {
      _closeAttempt();
      analytics.logEvent(AnalyticsEvents.proPurchaseCancelled);
      unawaited(_clearStartRecord());
      _purchasePending = false;
      _setMessage(const PurchaseNotice(PurchaseNoticeCode.canceled));
    } else if (_usesOwnedPurchasesQuery && _isAlreadyOwnedError(echo)) {
      await _handleAlreadyOwned(echo);
    } else {
      _closeAttempt();
      _logPurchaseFailed(AnalyticsValues.error, code: billingCodeOf(echo));
      _purchasePending = false;
      _setMessage(
        PurchaseNotice(PurchaseNoticeCode.purchaseError, echo.error?.message),
      );
    }
    _notify();
  }

  /// Takes a product-less error / cancel copy that belongs to the launch in
  /// progress (see [_launchInFlight], [_launchEchoWaiter]). False when it
  /// is not one and the stream handles it as usual.
  bool _takeLaunchEcho(PurchaseDetails purchase) {
    if (!_isLaunchEcho(purchase)) return false;
    if (purchase.status != PurchaseStatus.error &&
        purchase.status != PurchaseStatus.canceled) {
      return false;
    }
    if (_launchInFlight) {
      _launchEcho = purchase;
      return true;
    }
    final waiter = _launchEchoWaiter;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete(purchase);
      return true;
    }
    return false;
  }

  /// Ends the open purchase attempt; false when there was none (its outcome
  /// is already logged).
  bool _closeAttempt() {
    final wasOpen = _attemptOpen;
    _attemptOpen = false;
    return wasOpen;
  }

  /// Play's own `ITEM_ALREADY_OWNED` answer to a purchase.
  static bool _isAlreadyOwnedError(PurchaseDetails purchase) =>
      purchase.error?.message == BillingResponse.itemAlreadyOwned.toString();

  /// A copy of a launch error the plugin puts on the stream (no product):
  /// not a purchase of its own.
  static bool _isLaunchEcho(PurchaseDetails purchase) =>
      purchase.productID.isEmpty;

  /// Play says this account already owns Pro (bought earlier, e.g. before a
  /// reinstall, and the local flag was never set or the startup sync
  /// failed). Instead of an error, run the owned-purchases sync, which grants
  /// Pro (and acknowledges an unacknowledged order, as at startup).
  /// Nothing was bought now: the start record of this attempt is dropped so
  /// the found order is never counted as a new sale.
  Future<void> _handleAlreadyOwned(PurchaseDetails purchase) async {
    if (_closeAttempt()) {
      _logPurchaseFailed(
        AnalyticsValues.alreadyOwned,
        code: billingCodeOf(purchase),
      );
    }
    // Buy and Restore stay locked while the owned purchases are checked.
    _purchasePending = true;
    _notify();
    await _clearStartRecord();
    final epoch = _grantEpoch;
    final result = await _queryOwnedPurchases();
    bool? owned;
    if (!_disposed && result.succeeded) {
      owned = await _applyOwnedPurchases(
        result,
        epochAtQuery: epoch,
        source: AnalyticsValues.sourceStoreSync,
      );
    }
    if (_disposed) return;
    _purchasePending = false;
    _setMessage(
      owned == true
          ? const PurchaseNotice(PurchaseNoticeCode.proActivated)
          : PurchaseNotice(
              PurchaseNoticeCode.purchaseError,
              purchase.error?.message,
            ),
    );
  }

  Future<void> restorePurchases() async {
    if (purchasePending) return;
    // Mark the restore before any await so Buy stays disabled meanwhile.
    _restoreTimer?.cancel();
    _restoreInProgress = true;
    _purchasePending = true;
    _setMessage(null);
    _notify();

    // A background retry may be loading the store right now: wait for it
    // (the tile already shows progress) instead of ignoring the tap.
    final inFlight = _productLoad;
    if (inFlight != null) {
      await inFlight;
      if (_disposed || !_restoreInProgress) return;
    }
    if (!_storeAvailable) {
      await _reloadProductNow();
      if (_disposed || !_restoreInProgress) return;
    }
    if (!_storeAvailable) {
      _finishRestore();
      _purchasePending = false;
      _logRestore(AnalyticsValues.unavailable);
      // Same guidance as Buy: offline (timeout) vs billing not usable here.
      _setMessage(
        PurchaseNotice(
          _productUnavailableReason == ProductUnavailableReason.timeout
              ? PurchaseNoticeCode.productNotReady
              : PurchaseNoticeCode.billingUnavailable,
        ),
      );
      _notify();
      return;
    }

    if (_usesOwnedPurchasesQuery) {
      await _restoreFromOwnedPurchases();
      return;
    }

    try {
      await _inAppPurchase.restorePurchases().timeout(restoreTimeout);
    } on TimeoutException {
      // Fall through: whatever the store delivered so far has been handled;
      // the grace period below still clears the pending state.
    } catch (error) {
      if (!_restoreInProgress) return;
      _finishRestore();
      _purchasePending = false;
      _logRestore(AnalyticsValues.error);
      _setMessage(PurchaseNotice(PurchaseNoticeCode.restoreError, '$error'));
      _notify();
      return;
    }

    if (!_restoreInProgress || _disposed) return;
    // Restored purchases arrive on the purchase stream; when there is nothing
    // to restore the stores send no event at all, so stop waiting after a
    // short grace period instead of leaving the buttons in the processing state forever.
    _restoreTimer = Timer(restoreGracePeriod, () {
      if (!_restoreInProgress) return;
      _finishRestore();
      _purchasePending = false;
      _logRestore(AnalyticsValues.nothing);
      _setMessage(const PurchaseNotice(PurchaseNoticeCode.nothingToRestore));
      _notify();
    });
  }

  /// Android restore: decide from the store's actual owned purchases instead
  /// of waiting a fixed time for restore events.
  Future<void> _restoreFromOwnedPurchases() async {
    final epoch = _grantEpoch;
    final result = await _queryOwnedPurchases();
    // A purchase event (e.g. a pending purchase completing) already finished
    // this restore, or the controller went away.
    if (!_restoreInProgress || _disposed) return;
    _finishRestore();
    _purchasePending = false;
    if (!result.succeeded) {
      _logRestore(AnalyticsValues.error);
      _setMessage(
        PurchaseNotice(PurchaseNoticeCode.restoreError, result.error),
      );
      _notify();
      return;
    }
    final entitled = await _applyOwnedPurchases(
      result,
      epochAtQuery: epoch,
      source: AnalyticsValues.sourceRestore,
    );
    _logRestore(switch (entitled) {
      true => AnalyticsValues.restored,
      null => AnalyticsValues.pending,
      false => AnalyticsValues.nothing,
    });
    _setMessage(
      PurchaseNotice(switch (entitled) {
        true => PurchaseNoticeCode.proActivated,
        null => PurchaseNoticeCode.pending,
        false => PurchaseNoticeCode.nothingToRestore,
      }),
    );
    _notify();
  }

  void _logRestore(String result) => analytics.logEvent(
    AnalyticsEvents.proRestore,
    {AnalyticsParams.result: result},
  );

  void _logPurchaseFailed(String reason, {String? country, String? code}) =>
      analytics.logEvent(AnalyticsEvents.proPurchaseFailed, {
        AnalyticsParams.reason: reason,
        if (country != null) AnalyticsParams.country: country,
        if (code != null) AnalyticsParams.code: code,
      });

  /// Play's BillingResponseCode of a failed purchase result as an analytics
  /// value (`item_unavailable`, `developer_error`, ...). The Android plugin
  /// puts `BillingResponse.<name>` in [IAPError.message]; anything else
  /// (iOS, no error) is `unknown`.
  @visibleForTesting
  static String billingCodeOf(PurchaseDetails? purchase) {
    final message = purchase?.error?.message;
    for (final response in BillingResponse.values) {
      if (response.toString() == message) return _snakeCase(response.name);
    }
    return AnalyticsValues.codeUnknown;
  }

  static String _snakeCase(String camel) =>
      camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  Future<bool> _alreadyPro() async {
    try {
      return await adSettingsRepository.areAdsRemoved();
    } catch (_) {
      return false;
    }
  }

  /// Claims [purchase]'s order ID for reporting. False when it was already
  /// reported (this or an earlier launch). Purchases without an order ID
  /// are always reported.
  Future<bool> _claimOrderId(PurchaseDetails purchase) async {
    final id = purchase.purchaseID;
    if (id == null || id.isEmpty) return true;
    final ids = _reportedOrderIds ??= await (_reportedLoad ??=
        _loadReportedOrderIds());
    if (!ids.add(id)) return false;
    try {
      await reportedPurchasesStore.add(id);
    } catch (error) {
      debugPrint('Could not persist reported order: $error');
    }
    return true;
  }

  Future<Set<String>> _loadReportedOrderIds() async {
    try {
      return await reportedPurchasesStore.load();
    } catch (_) {
      return <String>{};
    }
  }

  /// Records the first classification of an order ID and returns the one
  /// that wins (an earlier path's decision is kept). Synchronous, so two
  /// paths racing for the same order always agree.
  _OrderDecision _decide(PurchaseDetails purchase, _OrderDecision proposed) {
    final id = purchase.purchaseID;
    if (id == null || id.isEmpty) return proposed;
    return _orderDecisions.putIfAbsent(id, () => proposed);
  }

  /// Classifies an unacknowledged Pro found by the sync / Restore.
  Future<_OrderDecision> _decideFoundOrder(
    PurchaseDetails purchase,
    String source,
  ) async {
    final start = await _loadStartRecord();
    final madeHere =
        start != null &&
        start.productId == purchase.productID &&
        _withinStartWindow(start, purchase);
    return _decide(
      purchase,
      madeHere ? _OrderDecision.sale(source) : _OrderDecision.restored(source),
    );
  }

  bool _withinStartWindow(PurchaseStartRecord start, PurchaseDetails p) {
    final millis = int.tryParse(p.transactionDate ?? '');
    final completedAt = millis != null
        ? DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true)
        : clock().toUtc();
    final elapsed = completedAt.difference(start.startedAt.toUtc());
    // Small negative slack for clock differences between device and Play.
    return elapsed >= const Duration(minutes: -5) &&
        elapsed <= purchaseStartWindow;
  }

  /// Logs the order once per order ID, as decided: a sale
  /// (`pro_purchase_success{source}` + GA4 `purchase`) or `pro_restored`.
  Future<void> _reportOrder(
    PurchaseDetails purchase,
    _OrderDecision decision,
  ) async {
    if (!await _claimOrderId(purchase)) return;
    if (!decision.isSale) {
      analytics.logEvent(AnalyticsEvents.proRestored, {
        AnalyticsParams.source: decision.source,
      });
      return;
    }
    analytics.logEvent(AnalyticsEvents.proPurchaseSuccess, {
      AnalyticsParams.source: decision.source,
    });
    final start = await _loadStartRecord();
    await _clearStartRecord();
    final id = purchase.purchaseID;
    // No order ID (e.g. promo code redemption): not revenue, no `purchase`.
    if (id == null || id.isEmpty) return;
    final startProduct = _purchaseStartProduct;
    if (startProduct != null) {
      _logPurchase(id, startProduct.currencyCode, startProduct.rawPrice);
    } else if (start != null) {
      _logPurchase(id, start.currency, start.price);
    } else if (_proProduct != null) {
      _logPurchase(id, _proProduct!.currencyCode, _proProduct!.rawPrice);
    } else {
      _deferredPurchaseLogs.add(purchase);
    }
  }

  void _logPurchase(String orderId, String currency, double value) {
    analytics.logPurchase(
      currency: currency,
      value: value,
      itemId: proProductId,
      transactionId: orderId,
    );
  }

  Future<PurchaseStartRecord?> _loadStartRecord() async {
    if (_startRecordLoaded) return _startRecord;
    try {
      final loaded = await reportedPurchasesStore.loadStart();
      if (!_startRecordLoaded) _startRecord = loaded;
    } catch (_) {
      // Treated as "no purchase started here".
    }
    _startRecordLoaded = true;
    return _startRecord;
  }

  Future<void> _saveStartRecord(ProductDetails product) async {
    final record = PurchaseStartRecord(
      productId: product.id,
      startedAt: clock().toUtc(),
      price: product.rawPrice,
      currency: product.currencyCode,
    );
    _startRecord = record;
    _startRecordLoaded = true;
    try {
      await reportedPurchasesStore.saveStart(record);
    } catch (error) {
      debugPrint('Could not persist purchase start: $error');
    }
  }

  Future<void> _clearStartRecord() async {
    _startRecord = null;
    _startRecordLoaded = true;
    try {
      await reportedPurchasesStore.clearStart();
    } catch (_) {}
  }

  void _flushDeferredPurchaseLogs() {
    final product = _proProduct;
    if (product == null || _deferredPurchaseLogs.isEmpty) return;
    final pending = List.of(_deferredPurchaseLogs);
    _deferredPurchaseLogs.clear();
    for (final purchase in pending) {
      _logPurchase(
        purchase.purchaseID!,
        product.currencyCode,
        product.rawPrice,
      );
    }
  }

  /// Acknowledges [purchase] once per purchase token in this process, even
  /// when the stream and the owned-purchases sync deliver separate objects
  /// for the same order. A failed acknowledge can be retried.
  Future<void> _acknowledge(PurchaseDetails purchase) async {
    // Play cannot acknowledge a pending purchase; acknowledging (and marking
    // the token) here would skip the real acknowledge once it is purchased.
    if (purchase.status == PurchaseStatus.pending) return;
    final key = _acknowledgeKey(purchase);
    if (key.isNotEmpty && !_acknowledgedTokens.add(key)) return;
    await _attemptAcknowledge(purchase, key, 0);
  }

  String _acknowledgeKey(PurchaseDetails purchase) {
    final token = purchase.verificationData.serverVerificationData;
    return token.isNotEmpty ? token : (purchase.purchaseID ?? '');
  }

  /// One acknowledge call. Android reports failures as a [BillingResultWrapper]
  /// (not an exception), so both are treated as failures and retried with
  /// [acknowledgeRetryDelays] while this process runs.
  Future<void> _attemptAcknowledge(
    PurchaseDetails purchase,
    String key,
    int attempt,
  ) async {
    bool ok;
    try {
      // `InAppPurchase.completePurchase` returns the platform's future as is:
      // a Future<BillingResultWrapper> on Android.
      final Future<Object?> call = _inAppPurchase.completePurchase(purchase);
      final result = await call;
      if (result is BillingResultWrapper &&
          result.responseCode != BillingResponse.ok) {
        ok = false;
        debugPrint('Acknowledge failed: ${result.responseCode}');
      } else {
        ok = true;
      }
    } catch (error) {
      ok = false;
      debugPrint('Acknowledge failed: $error');
    }
    if (ok || _disposed) return;
    if (attempt >= acknowledgeRetryDelays.length) {
      // Give up for this run; a Restore or the next launch's sync retries.
      if (key.isNotEmpty) _acknowledgedTokens.remove(key);
      return;
    }
    late final Timer timer;
    timer = Timer(acknowledgeRetryDelays[attempt], () {
      _acknowledgeRetryTimers.remove(timer);
      if (_disposed) return;
      unawaited(_attemptAcknowledge(purchase, key, attempt + 1));
    });
    _acknowledgeRetryTimers.add(timer);
  }

  void _finishRestore() {
    _restoreInProgress = false;
    _restoreTimer?.cancel();
    _restoreTimer = null;
  }

  Future<void> _handlePurchaseUpdates(List<PurchaseDetails> purchases) async {
    var entitlementChanged = false;
    for (final purchase in purchases) {
      final restoring = _restoreInProgress;
      if (!restoring && _takeLaunchEcho(purchase)) continue;
      PurchaseDetails? saleToReport;
      _OrderDecision? saleDecision;
      if (purchase.status != PurchaseStatus.pending) _finishRestore();
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _purchasePending = true;
          _setMessage(const PurchaseNotice(PurchaseNoticeCode.pending));
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (purchase.productID == proProductId) {
            _attemptOpen = false;
            // A purchased, not yet acknowledged Pro is a new sale even when
            // it arrives while a restore is running (e.g. a pending payment
            // that just cleared).
            final isNewSale =
                purchase.status == PurchaseStatus.purchased &&
                (purchase.pendingCompletePurchase || !restoring);
            if (isNewSale) {
              saleToReport = purchase;
              // Decided before the acknowledge round trip, so a Restore or
              // sync racing for the same order reports it as this sale.
              saleDecision = _decide(
                purchase,
                const _OrderDecision.sale(AnalyticsValues.sourcePurchaseFlow),
              );
            } else {
              _logRestore(AnalyticsValues.restored);
            }
            _grantEpoch++;
            await adSettingsRepository.setAdsRemoved(true);
            entitlementChanged = true;
            _setMessage(const PurchaseNotice(PurchaseNoticeCode.proActivated));
          }
          _purchasePending = false;
          break;
        case PurchaseStatus.error:
          if (restoring) {
            _logRestore(AnalyticsValues.error);
          } else if (_usesOwnedPurchasesQuery &&
              _isAlreadyOwnedError(purchase)) {
            await _handleAlreadyOwned(purchase);
            break;
          } else if (_closeAttempt() || !_isLaunchEcho(purchase)) {
            _logPurchaseFailed(
              AnalyticsValues.error,
              code: billingCodeOf(purchase),
            );
          } else {
            // The stream's copy of a launch failure already logged (and
            // shown) as start_failed.
            break;
          }
          _purchasePending = false;
          _setMessage(
            PurchaseNotice(
              PurchaseNoticeCode.purchaseError,
              purchase.error?.message,
            ),
          );
          break;
        case PurchaseStatus.canceled:
          if (!restoring) {
            // Once per attempt (not again for the stream's copy of a launch
            // that already failed).
            if (_closeAttempt() || !_isLaunchEcho(purchase)) {
              analytics.logEvent(AnalyticsEvents.proPurchaseCancelled);
            }
            // The purchase started here was abandoned: a Pro found later
            // (e.g. bought on another device) must not count as a sale here.
            unawaited(_clearStartRecord());
          }
          _purchasePending = false;
          _setMessage(const PurchaseNotice(PurchaseNoticeCode.canceled));
          break;
      }

      if (purchase.pendingCompletePurchase &&
          purchase.status != PurchaseStatus.pending) {
        await _acknowledge(purchase);
      }
      // Reported only after the acknowledge, so a crash in between leaves
      // the order unacknowledged and unreported (the next sync handles it).
      if (saleToReport != null) {
        await _reportOrder(saleToReport, saleDecision!);
      }
    }

    if (entitlementChanged) onEntitlementChanged?.call();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _restoreTimer?.cancel();
    _productRetryTimer?.cancel();
    _buyRetryCooldownTimer?.cancel();
    for (final timer in _acknowledgeRetryTimers) {
      timer.cancel();
    }
    _acknowledgeRetryTimers.clear();
    for (final timer in _queryTimers) {
      timer.cancel();
    }
    _queryTimers.clear();
    _subscription?.cancel();
    super.dispose();
  }
}

/// How an order is reported: a sale made on this device (`pro_purchase_success`
/// + GA4 `purchase`) or a found purchase (`pro_restored`), with its source.
@immutable
class _OrderDecision {
  final bool isSale;
  final String source;

  const _OrderDecision.sale(this.source) : isSale = true;
  const _OrderDecision.restored(this.source) : isSale = false;
}
