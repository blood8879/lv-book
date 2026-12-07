import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:lv_book/features/ads/ad_settings_repository.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';
import 'package:lv_book/features/purchase/purchase_controller.dart';

import '../analytics/fake_analytics_service.dart';

/// One purchase attempt logs at most one outcome, although Google Play
/// reports a failed launch twice (`launchBillingFlow`'s result and the same
/// code again on the purchase stream, as a product-less PurchaseDetails),
/// and Play's "already owned" answer grants Pro instead of an error.
void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  late _FakeStore store;
  late _MemoryAdSettingsRepository repository;
  late FakeAnalyticsService analytics;
  late _FakeOwnedPurchasesSource owned;

  setUp(() {
    store = _FakeStore();
    repository = _MemoryAdSettingsRepository();
    analytics = FakeAnalyticsService();
    owned = _FakeOwnedPurchasesSource();
  });

  Future<PurchaseController> ready({DateTime Function()? clock}) async {
    final controller = PurchaseController(
      adSettingsRepository: repository,
      inAppPurchase: store,
      analytics: analytics,
      ownedPurchasesSource: owned,
      reportedPurchasesStore: MemoryReportedPurchasesStore(),
      clock: clock ?? DateTime.now,
      productRetryDelays: const [Duration(milliseconds: 10)],
      restoreGracePeriod: const Duration(milliseconds: 10),
      acknowledgeRetryDelays: const [Duration(milliseconds: 10)],
    );
    await controller.initialize();
    return controller;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 1));

  List<Object?> failures() => [
    for (final e in analytics.named(AnalyticsEvents.proPurchaseFailed))
      e.params[AnalyticsParams.reason],
  ];

  test(
    'a failed launch echoed on the stream afterwards is one failure',
    () async {
      final controller = await ready();
      store.buyResult = false;

      await controller.buyPro();
      store.emit([
        _echo(PurchaseStatus.error, BillingResponse.billingUnavailable),
      ]);
      await settle();

      expect(analytics.named(AnalyticsEvents.proPurchaseStart), hasLength(1));
      expect(failures(), [AnalyticsValues.startFailed]);
      // The startFailed notice is not replaced by a second error notice.
      expect(controller.notice?.code, PurchaseNoticeCode.startFailed);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    },
  );

  test('a launch error echoed before the result is one failure', () async {
    final controller = await ready();
    store.buyResult = false;
    store.echoDuringBuy = _echo(
      PurchaseStatus.error,
      BillingResponse.developerError,
    );

    await controller.buyPro();
    await settle();

    expect(analytics.named(AnalyticsEvents.proPurchaseStart), hasLength(1));
    expect(failures(), [AnalyticsValues.error]);
    expect(controller.notice?.code, PurchaseNoticeCode.purchaseError);
    expect(controller.purchasePending, isFalse);
    controller.dispose();
  });

  test('a cancel echoed after a failed launch is not a cancel', () async {
    final controller = await ready();
    store.buyResult = false;

    await controller.buyPro();
    store.emit([_echo(PurchaseStatus.canceled, BillingResponse.userCanceled)]);
    await settle();

    expect(failures(), [AnalyticsValues.startFailed]);
    expect(analytics.named(AnalyticsEvents.proPurchaseCancelled), isEmpty);
    controller.dispose();
  });

  test('closing the Play sheet is one cancel and no failure', () async {
    final controller = await ready();

    await controller.buyPro();
    store.emit([_echo(PurchaseStatus.canceled, BillingResponse.userCanceled)]);
    await settle();

    expect(analytics.named(AnalyticsEvents.proPurchaseCancelled), hasLength(1));
    expect(failures(), isEmpty);
    controller.dispose();
  });

  test('a payment error after the sheet opened is one failure', () async {
    final controller = await ready();

    await controller.buyPro();
    store.emit([_echo(PurchaseStatus.error, BillingResponse.error)]);
    await settle();

    expect(failures(), [AnalyticsValues.error]);
    expect(controller.notice?.code, PurchaseNoticeCode.purchaseError);
    controller.dispose();
  });

  test('two attempts that fail log two failures', () async {
    final controller = await ready();
    store.buyResult = false;

    await controller.buyPro();
    store.emit([_echo(PurchaseStatus.error, BillingResponse.error)]);
    await settle();
    await controller.buyPro();
    store.emit([_echo(PurchaseStatus.error, BillingResponse.error)]);
    await settle();

    expect(analytics.named(AnalyticsEvents.proPurchaseStart), hasLength(2));
    expect(failures(), [
      AnalyticsValues.startFailed,
      AnalyticsValues.startFailed,
    ]);
    controller.dispose();
  });

  group('already owned', () {
    test(
      'grants Pro from the owned purchases, one already_owned, no sale',
      () async {
        final controller = await ready();
        // Startup sync saw nothing (e.g. it failed); Play knows better.
        owned.purchases = [_pro(id: 'GPA.1')];
        store.buyResult = false;
        store.echoDuringBuy = _echo(
          PurchaseStatus.error,
          BillingResponse.itemAlreadyOwned,
        );

        await controller.buyPro();
        await settle();

        expect(repository.adsRemoved, isTrue);
        expect(failures(), [AnalyticsValues.alreadyOwned]);
        expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), isEmpty);
        expect(analytics.purchases, isEmpty);
        expect(controller.notice?.code, PurchaseNoticeCode.proActivated);
        expect(controller.purchasePending, isFalse);
        controller.dispose();
      },
    );

    test(
      'echo after the start result: still one failure and Pro granted',
      () async {
        final controller = await ready();
        owned.purchases = [_pro(id: 'GPA.1')];
        store.buyResult = false;

        await controller.buyPro();
        store.emit([
          _echo(PurchaseStatus.error, BillingResponse.itemAlreadyOwned),
        ]);
        await settle();

        expect(repository.adsRemoved, isTrue);
        expect(failures(), [AnalyticsValues.startFailed]);
        expect(controller.notice?.code, PurchaseNoticeCode.proActivated);
        controller.dispose();
      },
    );

    test('an old unacknowledged order is acknowledged once and is '
        'pro_restored, not a sale of this attempt', () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final controller = await ready(clock: () => now);
      owned.purchases = [
        _pro(
          id: 'GPA.2',
          pendingComplete: true,
          completedAt: now.subtract(const Duration(days: 2)),
        ),
      ];
      store.buyResult = false;
      store.echoDuringBuy = _echo(
        PurchaseStatus.error,
        BillingResponse.itemAlreadyOwned,
      );

      await controller.buyPro();
      await settle();

      expect(repository.adsRemoved, isTrue);
      expect(store.completed, hasLength(1));
      expect(analytics.named(AnalyticsEvents.proRestored).single.params, {
        AnalyticsParams.source: AnalyticsValues.sourceStoreSync,
      });
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), isEmpty);
      expect(analytics.purchases, isEmpty);
      controller.dispose();
    });

    test('owned purchases unreadable: error notice, Pro not granted', () async {
      final controller = await ready();
      owned.fail = true;
      store.buyResult = false;
      store.echoDuringBuy = _echo(
        PurchaseStatus.error,
        BillingResponse.itemAlreadyOwned,
      );

      await controller.buyPro();
      await settle();

      expect(repository.adsRemoved, isFalse);
      expect(failures(), [AnalyticsValues.alreadyOwned]);
      expect(controller.notice?.code, PurchaseNoticeCode.purchaseError);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });
  });

  test(
    'a successful purchase logs success + GA4 purchase, no failure',
    () async {
      final controller = await ready();

      await controller.buyPro();
      store.emit([_pro(id: 'GPA.3', pendingComplete: true, token: 't3')]);
      await settle();

      expect(failures(), isEmpty);
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), hasLength(1));
      expect(analytics.purchases.single.transactionId, 'GPA.3');
      expect(analytics.purchases.single.value, 4900);
      controller.dispose();
    },
  );
}

/// What the Android plugin puts on the stream for a billing result without
/// purchases (failed launch, closed sheet, payment error).
PurchaseDetails _echo(PurchaseStatus status, BillingResponse code) {
  return PurchaseDetails(
      purchaseID: '',
      productID: '',
      status: status,
      transactionDate: null,
      verificationData: PurchaseVerificationData(
        localVerificationData: '',
        serverVerificationData: '',
        source: 'google_play',
      ),
    )
    ..error = IAPError(
      source: 'google_play',
      code: 'purchase_error',
      message: code.toString(),
    );
}

PurchaseDetails _pro({
  required String id,
  bool pendingComplete = false,
  String token = 'tok',
  DateTime? completedAt,
}) {
  return PurchaseDetails(
    purchaseID: id,
    productID: PurchaseController.proProductId,
    verificationData: PurchaseVerificationData(
      localVerificationData: '',
      serverVerificationData: token,
      source: 'test',
    ),
    transactionDate: completedAt?.millisecondsSinceEpoch.toString(),
    status: PurchaseStatus.purchased,
  )..pendingCompletePurchase = pendingComplete;
}

class _FakeOwnedPurchasesSource implements OwnedPurchasesSource {
  List<PurchaseDetails> purchases = const [];
  bool fail = false;

  @override
  Future<OwnedPurchasesResult> query() async => fail
      ? const OwnedPurchasesResult.failure('offline')
      : OwnedPurchasesResult.success(purchases);
}

class _FakeStore implements InAppPurchase {
  final _controller = StreamController<List<PurchaseDetails>>.broadcast();
  final completed = <PurchaseDetails>[];
  bool buyResult = true;

  /// Emitted on the stream while `buyNonConsumable` is still running.
  PurchaseDetails? echoDuringBuy;

  void emit(List<PurchaseDetails> purchases) => _controller.add(purchases);

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _controller.stream;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async => ProductDetailsResponse(
    productDetails: [
      ProductDetails(
        id: PurchaseController.proProductId,
        title: 'Lv Book Pro',
        description: '',
        price: '₩4900',
        rawPrice: 4900,
        currencyCode: 'KRW',
      ),
    ],
    notFoundIDs: const [],
  );

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    final echo = echoDuringBuy;
    if (echo != null) {
      emit([echo]);
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return buyResult;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryAdSettingsRepository extends AdSettingsRepository {
  bool adsRemoved = false;

  @override
  Future<bool> areAdsRemoved() async => adsRemoved;

  @override
  Future<void> setAdsRemoved(bool removed) async {
    adsRemoved = removed;
  }
}
