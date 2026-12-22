import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:lv_book/features/ads/ad_settings_repository.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';
import 'package:lv_book/features/purchase/purchase_controller.dart';

import '../analytics/fake_analytics_service.dart';

/// One purchase attempt logs exactly one outcome, although Google Play
/// reports a failed launch twice: `launchBillingFlow` returns the error and
/// Billing then posts the same result to the purchase stream (a
/// product-less PurchaseDetails). The outcome follows that copy's response
/// code; Play's "already owned" grants Pro instead of an error.
void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  late _FakeStore store;
  late _MemoryAdSettingsRepository repository;
  late FakeAnalyticsService analytics;
  late _FakeOwnedPurchasesSource owned;
  late List<PurchaseNoticeCode?> notices;

  setUp(() {
    store = _FakeStore();
    repository = _MemoryAdSettingsRepository();
    analytics = FakeAnalyticsService();
    owned = _FakeOwnedPurchasesSource();
    notices = [];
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
      launchEchoWait: const Duration(milliseconds: 100),
    );
    await controller.initialize();
    var serial = controller.messageSerial;
    controller.addListener(() {
      if (controller.messageSerial != serial) {
        serial = controller.messageSerial;
        notices.add(controller.notice?.code);
      }
    });
    return controller;
  }

  Future<void> settle([int ms = 5]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  List<Object?> failures() => [
    for (final e in analytics.named(AnalyticsEvents.proPurchaseFailed))
      e.params[AnalyticsParams.reason],
  ];

  int count(String event) => analytics.named(event).length;

  List<Object?> codes() => [
    for (final e in analytics.named(AnalyticsEvents.proPurchaseFailed))
      e.params[AnalyticsParams.code],
  ];

  group('2.6.6 Play response code on pro_purchase_failed', () {
    test('every BillingResponse maps to an allowed snake_case value', () {
      for (final response in BillingResponse.values) {
        final code = PurchaseController.billingCodeOf(
          _echo(PurchaseStatus.error, response),
        );
        expect(AnalyticsValues.all, contains(code), reason: '$response');
        expect(code, matches(RegExp(r'^[a-z_]+$')));
      }
      expect(
        PurchaseController.billingCodeOf(
          _echo(PurchaseStatus.error, BillingResponse.itemUnavailable),
        ),
        'item_unavailable',
      );
      expect(
        PurchaseController.billingCodeOf(
          _echo(PurchaseStatus.error, BillingResponse.error),
        ),
        AnalyticsValues.error,
      );
      expect(
        PurchaseController.billingCodeOf(null),
        AnalyticsValues.codeUnknown,
      );
    });

    test("a failed launch carries the copy's code", () async {
      final controller = await ready();
      store.buyResult = false;
      store.echoAfterBuy = _echo(
        PurchaseStatus.error,
        BillingResponse.developerError,
      );

      await controller.buyPro();
      await settle();

      expect(analytics.named(AnalyticsEvents.proPurchaseFailed).single.params, {
        AnalyticsParams.reason: AnalyticsValues.error,
        AnalyticsParams.code: 'developer_error',
      });
      controller.dispose();
    });

    test('an error after the sheet opened carries its code', () async {
      final controller = await ready();
      await controller.buyPro();
      store.emit([
        _echo(PurchaseStatus.error, BillingResponse.itemUnavailable),
      ]);
      await settle();

      expect(failures(), [AnalyticsValues.error]);
      expect(codes(), ['item_unavailable']);
      controller.dispose();
    });

    test('no copy -> start_failed with code unknown', () async {
      final controller = await ready();
      store.buyResult = false;
      await controller.buyPro();

      expect(failures(), [AnalyticsValues.startFailed]);
      expect(codes(), [AnalyticsValues.codeUnknown]);
      controller.dispose();
    });

    test('a launch that throws -> start_failed with code exception', () async {
      final controller = await ready();
      store.buyThrows = PlatformException(code: 'ACTIVITY_UNAVAILABLE');
      await controller.buyPro();

      expect(failures(), [AnalyticsValues.startFailed]);
      expect(codes(), [AnalyticsValues.codeException]);
      expect(notices, [PurchaseNoticeCode.startError]);
      controller.dispose();
    });

    test('already owned carries item_already_owned', () async {
      final controller = await ready();
      store.buyResult = false;
      store.echoAfterBuy = _echo(
        PurchaseStatus.error,
        BillingResponse.itemAlreadyOwned,
      );
      await controller.buyPro();
      await settle(20);

      expect(failures(), [AnalyticsValues.alreadyOwned]);
      expect(codes(), ['item_already_owned']);
      controller.dispose();
    });
  });

  group('failed launch (Play sheet never opened)', () {
    test('real order: result first, then the copy -> one outcome with the '
        "copy's code", () async {
      final controller = await ready();
      store.buyResult = false;
      store.echoAfterBuy = _echo(
        PurchaseStatus.error,
        BillingResponse.billingUnavailable,
      );

      await controller.buyPro();
      await settle();

      expect(count(AnalyticsEvents.proPurchaseStart), 1);
      expect(failures(), [AnalyticsValues.error]);
      expect(notices, [PurchaseNoticeCode.purchaseError]);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });

    test('copy before the result -> one outcome', () async {
      final controller = await ready();
      store.buyResult = false;
      store.echoDuringBuy = _echo(
        PurchaseStatus.error,
        BillingResponse.developerError,
      );

      await controller.buyPro();
      await settle();

      expect(failures(), [AnalyticsValues.error]);
      expect(notices, [PurchaseNoticeCode.purchaseError]);
      controller.dispose();
    });

    test('no copy within the wait -> start_failed', () async {
      final controller = await ready();
      store.buyResult = false;

      await controller.buyPro();

      expect(failures(), [AnalyticsValues.startFailed]);
      expect(notices, [PurchaseNoticeCode.startFailed]);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });

    test('a copy after the wait is ignored', () async {
      final controller = await ready();
      store.buyResult = false;

      await controller.buyPro();
      store.emit([_echo(PurchaseStatus.error, BillingResponse.error)]);
      await settle();

      expect(failures(), [AnalyticsValues.startFailed]);
      expect(notices, [PurchaseNoticeCode.startFailed]);
      controller.dispose();
    });

    test('Buy stays locked while waiting for the copy', () async {
      final controller = await ready();
      store.buyResult = false;

      final buy = controller.buyPro();
      await settle(20);
      expect(controller.purchasePending, isTrue);
      await controller.buyPro(); // ignored
      await buy;

      expect(store.buyCalls, 1);
      expect(count(AnalyticsEvents.proPurchaseStart), 1);
      controller.dispose();
    });

    test('a cancel copy is one cancel, no failure', () async {
      final controller = await ready();
      store.buyResult = false;
      store.echoAfterBuy = _echo(
        PurchaseStatus.canceled,
        BillingResponse.userCanceled,
      );

      await controller.buyPro();
      await settle();

      expect(failures(), isEmpty);
      expect(count(AnalyticsEvents.proPurchaseCancelled), 1);
      controller.dispose();
    });

    test('two failed attempts log two outcomes', () async {
      final controller = await ready();
      store.buyResult = false;
      store.echoAfterBuy = _echo(PurchaseStatus.error, BillingResponse.error);

      await controller.buyPro();
      await settle();
      await controller.buyPro();
      await settle();

      expect(count(AnalyticsEvents.proPurchaseStart), 2);
      expect(failures(), [AnalyticsValues.error, AnalyticsValues.error]);
      controller.dispose();
    });
  });

  group('sheet opened', () {
    test('closing the Play sheet is one cancel and no failure', () async {
      final controller = await ready();

      await controller.buyPro();
      store.emit([
        _echo(PurchaseStatus.canceled, BillingResponse.userCanceled),
      ]);
      await settle();

      expect(count(AnalyticsEvents.proPurchaseCancelled), 1);
      expect(failures(), isEmpty);
      controller.dispose();
    });

    test('a payment error is one failure', () async {
      final controller = await ready();

      await controller.buyPro();
      store.emit([_echo(PurchaseStatus.error, BillingResponse.error)]);
      await settle();

      expect(failures(), [AnalyticsValues.error]);
      expect(notices, [PurchaseNoticeCode.purchaseError]);
      controller.dispose();
    });

    test(
      'a successful purchase logs success + GA4 purchase, no failure',
      () async {
        final controller = await ready();

        await controller.buyPro();
        store.emit([_pro(id: 'GPA.3', pendingComplete: true, token: 't3')]);
        await settle();

        expect(failures(), isEmpty);
        expect(count(AnalyticsEvents.proPurchaseSuccess), 1);
        expect(analytics.purchases.single.transactionId, 'GPA.3');
        expect(analytics.purchases.single.value, 4900);
        controller.dispose();
      },
    );
  });

  group('reconnect and relaunch (SERVICE_DISCONNECTED)', () {
    // The plugin gets SERVICE_DISCONNECTED (Billing also posts it to the
    // stream), reconnects and launches again; the sheet opens.
    PurchaseDetails disconnected() =>
        _echo(PurchaseStatus.error, BillingResponse.serviceDisconnected);

    test('the first launch\'s copy is not the outcome: a later cancel is '
        'kept', () async {
      final controller = await ready();
      store.echoDuringBuy = disconnected();

      await controller.buyPro();
      await settle();
      expect(failures(), isEmpty);
      expect(notices, isEmpty);
      expect(controller.purchasePending, isTrue);

      store.emit([
        _echo(PurchaseStatus.canceled, BillingResponse.userCanceled),
      ]);
      await settle();

      expect(failures(), isEmpty);
      expect(count(AnalyticsEvents.proPurchaseCancelled), 1);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });

    test('a later success is the only outcome', () async {
      final controller = await ready();
      store.echoDuringBuy = disconnected();

      await controller.buyPro();
      store.emit([_pro(id: 'GPA.4', pendingComplete: true, token: 't4')]);
      await settle();

      expect(failures(), isEmpty);
      expect(count(AnalyticsEvents.proPurchaseSuccess), 1);
      expect(analytics.purchases, hasLength(1));
      controller.dispose();
    });
  });

  group('already owned', () {
    PurchaseDetails alreadyOwned() =>
        _echo(PurchaseStatus.error, BillingResponse.itemAlreadyOwned);

    test('real order (result first): already_owned once, Pro granted, no '
        'failure notice', () async {
      final controller = await ready();
      // Startup sync saw nothing (e.g. it failed); Play knows better.
      owned.purchases = [_pro(id: 'GPA.1')];
      store.buyResult = false;
      store.echoAfterBuy = alreadyOwned();

      await controller.buyPro();
      await settle();

      expect(repository.adsRemoved, isTrue);
      expect(failures(), [AnalyticsValues.alreadyOwned]);
      expect(notices, [PurchaseNoticeCode.proActivated]);
      expect(count(AnalyticsEvents.proPurchaseSuccess), 0);
      expect(analytics.purchases, isEmpty);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });

    test('copy before the result: same outcome', () async {
      final controller = await ready();
      owned.purchases = [_pro(id: 'GPA.1')];
      store.buyResult = false;
      store.echoDuringBuy = alreadyOwned();

      await controller.buyPro();
      await settle();

      expect(repository.adsRemoved, isTrue);
      expect(failures(), [AnalyticsValues.alreadyOwned]);
      expect(notices, [PurchaseNoticeCode.proActivated]);
      controller.dispose();
    });

    test('Buy stays locked while the owned purchases are checked', () async {
      final controller = await ready();
      owned.purchases = [_pro(id: 'GPA.1')];
      owned.gate = Completer<void>();
      store.buyResult = false;
      store.echoAfterBuy = alreadyOwned();

      final buy = controller.buyPro();
      await settle(20);
      expect(controller.purchasePending, isTrue);
      expect(notices, isEmpty, reason: 'no failure notice meanwhile');
      await controller.buyPro(); // ignored
      owned.gate!.complete();
      await buy;
      await settle();

      expect(store.buyCalls, 1);
      expect(count(AnalyticsEvents.proPurchaseStart), 1);
      expect(repository.adsRemoved, isTrue);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });

    test('a just-completed unacknowledged order is pro_restored, not a sale '
        'of this attempt (start record dropped)', () async {
      final now = DateTime.utc(2026, 12, 8, 12);
      final controller = await ready(clock: () => now);
      // Completed a minute ago: inside the 7-day window of this attempt's
      // start record, so only dropping that record keeps it from counting
      // as a sale.
      owned.purchases = [
        _pro(
          id: 'GPA.5',
          pendingComplete: true,
          completedAt: now.subtract(const Duration(minutes: 1)),
        ),
      ];
      store.buyResult = false;
      store.echoAfterBuy = alreadyOwned();

      await controller.buyPro();
      await settle();

      expect(repository.adsRemoved, isTrue);
      expect(store.completed, hasLength(1));
      expect(analytics.named(AnalyticsEvents.proRestored).single.params, {
        AnalyticsParams.source: AnalyticsValues.sourceStoreSync,
      });
      expect(count(AnalyticsEvents.proPurchaseSuccess), 0);
      expect(analytics.purchases, isEmpty);
      controller.dispose();
    });

    test(
      'an old unacknowledged order is acknowledged once, pro_restored',
      () async {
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
        store.echoAfterBuy = alreadyOwned();

        await controller.buyPro();
        await settle();

        expect(store.completed, hasLength(1));
        expect(count(AnalyticsEvents.proRestored), 1);
        expect(analytics.purchases, isEmpty);
        controller.dispose();
      },
    );

    test(
      'a PENDING owned Pro does not unlock Pro and is not acknowledged',
      () async {
        final controller = await ready();
        owned.purchases = [
          _pro(
            id: 'GPA.6',
            status: PurchaseStatus.pending,
            pendingComplete: true,
          ),
        ];
        store.buyResult = false;
        store.echoAfterBuy = alreadyOwned();

        await controller.buyPro();
        await settle();

        expect(repository.adsRemoved, isFalse);
        expect(store.completed, isEmpty);
        expect(failures(), [AnalyticsValues.alreadyOwned]);
        expect(notices, [PurchaseNoticeCode.purchaseError]);
        expect(controller.purchasePending, isFalse);
        controller.dispose();
      },
    );

    test('owned purchases unreadable: error notice, Pro not granted', () async {
      final controller = await ready();
      owned.fail = true;
      store.buyResult = false;
      store.echoAfterBuy = alreadyOwned();

      await controller.buyPro();
      await settle();

      expect(repository.adsRemoved, isFalse);
      expect(failures(), [AnalyticsValues.alreadyOwned]);
      expect(notices, [PurchaseNoticeCode.purchaseError]);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });
  });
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
  PurchaseStatus status = PurchaseStatus.purchased,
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
    status: status,
  )..pendingCompletePurchase = pendingComplete;
}

class _FakeOwnedPurchasesSource implements OwnedPurchasesSource {
  List<PurchaseDetails> purchases = const [];
  bool fail = false;

  /// When set, queries wait for it (a slow owned-purchases query).
  Completer<void>? gate;

  @override
  Future<OwnedPurchasesResult> query() async {
    final g = gate;
    if (g != null) await g.future;
    return fail
        ? const OwnedPurchasesResult.failure('offline')
        : OwnedPurchasesResult.success(purchases);
  }
}

class _FakeStore implements InAppPurchase {
  final _controller = StreamController<List<PurchaseDetails>>.broadcast();
  final completed = <PurchaseDetails>[];
  bool buyResult = true;

  /// `buyNonConsumable` throws this (plugin error, e.g. no activity).
  Object? buyThrows;
  int buyCalls = 0;

  /// Emitted on the stream while `buyNonConsumable` is still running (e.g.
  /// the plugin reconnecting after SERVICE_DISCONNECTED).
  PurchaseDetails? echoDuringBuy;

  /// Emitted shortly after `buyNonConsumable` returned, like Billing's
  /// `Handler.post` of the same result.
  PurchaseDetails? echoAfterBuy;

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
    buyCalls++;
    final error = buyThrows;
    if (error != null) throw error;
    final during = echoDuringBuy;
    if (during != null) {
      emit([during]);
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    final after = echoAfterBuy;
    if (after != null) {
      Timer(const Duration(milliseconds: 2), () => emit([after]));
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
