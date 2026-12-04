import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../l10n/l10n.dart';
import '../ads/ad_settings_repository.dart';
import '../analytics/analytics_events.dart';
import '../analytics/analytics_service.dart';
import 'owned_purchases_source.dart';

export 'owned_purchases_source.dart';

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
  bool _entitlementSyncStarted = false;
  final _queryTimers = <Timer>{};

  /// Purchase IDs already reported as `pro_purchase_success` (this process),
  /// so the purchase stream and the owned-purchases sync never double count.
  final _reportedPurchaseIds = <String>{};

  OwnedPurchasesSource? _ownedPurchasesSource;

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
  }) : _inAppPurchase = inAppPurchase ?? InAppPurchase.instance,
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
  bool get purchasePending => _purchasePending;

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
    try {
      _storeAvailable = await _bounded(_inAppPurchase.isAvailable());
      if (!_storeAvailable) {
        failure = const PurchaseNotice(PurchaseNoticeCode.storeUnavailable);
      } else {
        final response = await _bounded(
          _inAppPurchase.queryProductDetails({proProductId}),
        );
        if (response.error != null) {
          failure = PurchaseNotice(
            PurchaseNoticeCode.productLoadError,
            response.error!.message,
          );
        } else if (response.productDetails.isEmpty) {
          failure = const PurchaseNotice(
            PurchaseNoticeCode.productNotFound,
            proProductId,
          );
        } else {
          _proProduct = response.productDetails.first;
        }
      }
    } on TimeoutException {
      failure = const PurchaseNotice(
        PurchaseNoticeCode.storeInitError,
        'timeout',
      );
    } catch (error) {
      failure = PurchaseNotice(PurchaseNoticeCode.storeInitError, '$error');
    }

    final ok = _proProduct != null;
    _loading = false;
    _productLoadFailed = !ok;
    if (!ok && reportFailure && failure != null) _setMessage(failure);
    _notify();
    return ok;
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
    await _applyOwnedPurchases(result, epochAtQuery: epoch);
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
          // Never acknowledged: a purchase the app has not processed yet
          // (completed while the app was closed, or a pending payment that
          // cleared). Count it as a sale.
          _reportPurchaseSuccess(owned, AnalyticsValues.sourceStoreSync);
          await _inAppPurchase.completePurchase(owned);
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
    if (_purchasePending || _loading) return;
    if (_proProduct == null) {
      // The product could not be loaded earlier (offline at startup, store
      // hiccup): try again right now instead of failing until a restart.
      await _reloadProductNow();
      if (_disposed) return;
    }
    final product = _proProduct;
    if (product == null) {
      _logPurchaseFailed(AnalyticsValues.productNotReady);
      _setMessage(const PurchaseNotice(PurchaseNoticeCode.productNotReady));
      _notify();
      return;
    }

    analytics.logEvent(AnalyticsEvents.proPurchaseStart);
    _purchasePending = true;
    _setMessage(null);
    _notify();

    final purchaseParam = PurchaseParam(productDetails: product);
    bool started;
    try {
      started = await _inAppPurchase.buyNonConsumable(
        purchaseParam: purchaseParam,
      );
    } catch (error) {
      _logPurchaseFailed(AnalyticsValues.startFailed);
      _purchasePending = false;
      _setMessage(PurchaseNotice(PurchaseNoticeCode.startError, '$error'));
      _notify();
      return;
    }

    if (!started) {
      _logPurchaseFailed(AnalyticsValues.startFailed);
      _purchasePending = false;
      _setMessage(const PurchaseNotice(PurchaseNoticeCode.startFailed));
      _notify();
    }
  }

  Future<void> restorePurchases() async {
    if (!_storeAvailable) {
      await _reloadProductNow();
      if (_disposed) return;
    }
    if (!_storeAvailable) {
      _logRestore(AnalyticsValues.unavailable);
      _setMessage(const PurchaseNotice(PurchaseNoticeCode.storeUnavailable));
      _notify();
      return;
    }

    _restoreTimer?.cancel();
    _restoreInProgress = true;
    _purchasePending = true;
    _setMessage(null);
    _notify();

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
    final entitled = await _applyOwnedPurchases(result, epochAtQuery: epoch);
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

  void _logPurchaseFailed(String reason) => analytics.logEvent(
    AnalyticsEvents.proPurchaseFailed,
    {AnalyticsParams.reason: reason},
  );

  /// Logs `pro_purchase_success` plus the GA4 `purchase` event (store
  /// currency and price) once per purchase ID.
  void _reportPurchaseSuccess(PurchaseDetails purchase, String source) {
    final id = purchase.purchaseID;
    if (id != null && !_reportedPurchaseIds.add(id)) return;
    analytics.logEvent(AnalyticsEvents.proPurchaseSuccess, {
      AnalyticsParams.source: source,
    });
    final product = _proProduct;
    if (product != null) {
      analytics.logPurchase(
        currency: product.currencyCode,
        value: product.rawPrice,
        itemId: proProductId,
        transactionId: id,
      );
    }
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
      if (purchase.status != PurchaseStatus.pending) _finishRestore();
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _purchasePending = true;
          _setMessage(const PurchaseNotice(PurchaseNoticeCode.pending));
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (purchase.productID == proProductId) {
            // A purchased, not yet acknowledged Pro is a new sale even when
            // it arrives while a restore is running (e.g. a pending payment
            // that just cleared).
            final isNewSale =
                purchase.status == PurchaseStatus.purchased &&
                (purchase.pendingCompletePurchase || !restoring);
            if (isNewSale) {
              _reportPurchaseSuccess(
                purchase,
                AnalyticsValues.sourcePurchaseFlow,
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
          } else {
            _logPurchaseFailed(AnalyticsValues.error);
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
            analytics.logEvent(AnalyticsEvents.proPurchaseCancelled);
          }
          _purchasePending = false;
          _setMessage(const PurchaseNotice(PurchaseNoticeCode.canceled));
          break;
      }

      if (purchase.pendingCompletePurchase) {
        await _inAppPurchase.completePurchase(purchase);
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
    for (final timer in _queryTimers) {
      timer.cancel();
    }
    _queryTimers.clear();
    _subscription?.cancel();
    super.dispose();
  }
}
