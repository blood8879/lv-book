import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:lv_book/features/ads/ad_providers.dart';
import 'package:lv_book/features/ads/ad_settings_repository.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';
import 'package:lv_book/features/analytics/analytics_service.dart';
import 'package:lv_book/features/purchase/purchase_controller.dart';
import 'package:lv_book/features/purchase/purchase_providers.dart';
import 'package:lv_book/features/settings/settings_screen.dart';
import 'package:lv_book/l10n/l10n.dart';

import '../analytics/fake_analytics_service.dart';

/// Product loading must recover from a failed first load (offline at app
/// start, store hiccup) instead of blocking purchases until a restart, and
/// every Pro sale must be measured exactly once.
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

  PurchaseController build({
    List<Duration> retryDelays = const [
      Duration(milliseconds: 10),
      Duration(milliseconds: 20),
    ],
    Duration queryTimeout = const Duration(seconds: 5),
  }) {
    return PurchaseController(
      adSettingsRepository: repository,
      inAppPurchase: store,
      analytics: analytics,
      ownedPurchasesSource: owned,
      productRetryDelays: retryDelays,
      productQueryTimeout: queryTimeout,
      restoreGracePeriod: const Duration(milliseconds: 10),
    );
  }

  group('product load retry', () {
    test(
      'store unavailable at startup recovers on the backoff retry',
      () async {
        store.available = false;
        final controller = build();

        await controller.initialize();
        expect(controller.proProduct, isNull);
        expect(controller.productLoadFailed, isTrue);
        expect(controller.loading, isFalse);
        expect(controller.notice?.code, PurchaseNoticeCode.storeUnavailable);
        expect(owned.calls, 0, reason: 'no entitlement sync while unavailable');

        store.available = true;
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(controller.proProduct, isNotNull);
        expect(controller.productLoadFailed, isFalse);
        expect(owned.calls, 1, reason: 'sync runs once the store is reachable');
        controller.dispose();
      },
    );

    test('product query error retries with backoff, then stops', () async {
      store.productError = true;
      final controller = build();

      await controller.initialize();
      expect(store.productQueries, 1);
      expect(controller.notice?.code, PurchaseNoticeCode.productLoadError);
      final serial = controller.messageSerial;

      await Future<void>.delayed(const Duration(milliseconds: 15));
      expect(store.productQueries, 2);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(store.productQueries, 3);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(store.productQueries, 3, reason: 'retries are bounded');
      expect(
        controller.messageSerial,
        serial,
        reason: 'background retries stay silent',
      );
      expect(owned.calls, 1, reason: 'sync runs once, not per retry');
      controller.dispose();
    });

    test('a query that never answers counts as a failed load', () async {
      store.hangProductQuery = true;
      final controller = build(
        retryDelays: const [],
        queryTimeout: const Duration(milliseconds: 20),
      );

      await controller.initialize();

      expect(controller.loading, isFalse);
      expect(controller.productLoadFailed, isTrue);
      expect(controller.notice?.code, PurchaseNoticeCode.storeInitError);
      controller.dispose();
    });

    test('Buy reloads a missing product and starts the purchase', () async {
      store.productError = true;
      final controller = build(retryDelays: const []);
      await controller.initialize();
      expect(controller.proProduct, isNull);

      store.productError = false;
      await controller.buyPro();

      expect(store.buyCalls, 1);
      expect(controller.purchasePending, isTrue);
      expect(analytics.named(AnalyticsEvents.proPurchaseStart), hasLength(1));
      expect(analytics.named(AnalyticsEvents.proPurchaseFailed), isEmpty);
      controller.dispose();
    });

    test('Buy while the store is still unreachable reports product_not_ready '
        'and keeps retrying', () async {
      store.available = false;
      final controller = build(retryDelays: const [Duration(milliseconds: 10)]);
      await controller.initialize();
      // Use up the automatic retry, then tap Buy.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final queries = store.availabilityChecks;

      await controller.buyPro();

      expect(store.availabilityChecks, queries + 1, reason: 'reloaded on tap');
      expect(store.buyCalls, 0);
      expect(analytics.named(AnalyticsEvents.proPurchaseFailed).single.params, {
        AnalyticsParams.reason: AnalyticsValues.productNotReady,
      });
      expect(controller.notice?.code, PurchaseNoticeCode.productNotReady);
      expect(controller.productLoadFailed, isTrue);
      controller.dispose();
    });

    test('Buy is ignored while a load is in flight', () async {
      store.productError = true;
      final controller = build(retryDelays: const []);
      await controller.initialize();

      store.productError = false;
      store.productGate = Completer<void>();
      final first = controller.buyPro();
      await Future<void>.delayed(Duration.zero);
      expect(controller.loading, isTrue);
      expect(controller.productLoadFailed, isFalse);

      await controller.buyPro();
      expect(store.productQueries, 2, reason: 'second tap did not reload');

      store.productGate!.complete();
      await first;
      expect(store.buyCalls, 1);
      controller.dispose();
    });

    test('Restore reloads the store first when it was unavailable', () async {
      store.available = false;
      final controller = build(retryDelays: const []);
      await controller.initialize();

      store.available = true;
      owned.purchases = [_pro(PurchaseStatus.purchased, id: 'GPA.1')];
      await controller.restorePurchases();

      expect(controller.storeAvailable, isTrue);
      expect(repository.adsRemoved, isTrue);
      expect(controller.notice?.code, PurchaseNoticeCode.proActivated);
      controller.dispose();
    });

    test('dispose stops pending retries', () async {
      store.productError = true;
      final controller = build();
      await controller.initialize();
      controller.dispose();

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(store.productQueries, 1);
    });
  });

  group('purchase success measurement', () {
    Future<PurchaseController> ready() async {
      final controller = build();
      await controller.initialize();
      return controller;
    }

    test('unacknowledged Pro found by the startup sync is a sale', () async {
      owned.purchases = [
        _pro(PurchaseStatus.purchased, id: 'GPA.7', pendingComplete: true),
      ];
      final controller = await ready();

      expect(repository.adsRemoved, isTrue);
      expect(
        analytics.named(AnalyticsEvents.proPurchaseSuccess).single.params,
        {AnalyticsParams.source: AnalyticsValues.sourceStoreSync},
      );
      final purchase = analytics.purchases.single;
      expect(purchase.currency, 'KRW');
      expect(purchase.value, 4900);
      expect(purchase.itemId, PurchaseController.proProductId);
      expect(purchase.transactionId, 'GPA.7');
      controller.dispose();
    });

    test('acknowledged Pro on startup is not counted again', () async {
      owned.purchases = [_pro(PurchaseStatus.purchased, id: 'GPA.7')];
      final controller = await ready();

      expect(repository.adsRemoved, isTrue);
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), isEmpty);
      expect(analytics.purchases, isEmpty);
      controller.dispose();
    });

    test(
      'the same order seen by the stream and the sync counts once',
      () async {
        final controller = await ready();
        final purchase = _pro(
          PurchaseStatus.purchased,
          id: 'GPA.9',
          pendingComplete: true,
        );

        store.emit([purchase]);
        await Future<void>.delayed(Duration.zero);
        owned.purchases = [purchase];
        await controller.restorePurchases();

        expect(
          analytics.named(AnalyticsEvents.proPurchaseSuccess),
          hasLength(1),
        );
        expect(analytics.purchases, hasLength(1));
        controller.dispose();
      },
    );

    test('a pending payment that clears is a sale (purchase flow)', () async {
      final controller = await ready();
      await controller.buyPro();
      store.emit([_pro(PurchaseStatus.pending, id: 'GPA.3')]);
      await Future<void>.delayed(Duration.zero);
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), isEmpty);

      store.emit([
        _pro(PurchaseStatus.purchased, id: 'GPA.3', pendingComplete: true),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(
        analytics.named(AnalyticsEvents.proPurchaseSuccess).single.params,
        {AnalyticsParams.source: AnalyticsValues.sourcePurchaseFlow},
      );
      expect(analytics.purchases.single.transactionId, 'GPA.3');
      expect(store.completed, hasLength(1));
      controller.dispose();
    });

    test('a store error keeps reason=error on pro_purchase_failed', () async {
      final controller = await ready();
      await controller.buyPro();
      store.emit([_pro(PurchaseStatus.error)]);
      await Future<void>.delayed(Duration.zero);

      expect(analytics.named(AnalyticsEvents.proPurchaseFailed).single.params, {
        AnalyticsParams.reason: AnalyticsValues.error,
      });
      expect(analytics.named(AnalyticsEvents.proPurchaseCancelled), isEmpty);
      controller.dispose();
    });

    test('purchase events reject non-store data', () {
      expect(
        isValidPurchaseEvent(
          currency: 'KRW',
          value: 4900,
          itemId: 'lv_book_pro',
        ),
        isTrue,
      );
      expect(
        isValidPurchaseEvent(
          currency: 'won',
          value: 4900,
          itemId: 'lv_book_pro',
        ),
        isFalse,
      );
      expect(
        isValidPurchaseEvent(
          currency: 'KRW',
          value: double.nan,
          itemId: 'lv_book_pro',
        ),
        isFalse,
      );
      expect(
        isValidPurchaseEvent(currency: 'KRW', value: 1, itemId: 'Site A'),
        isFalse,
      );
    });
  });

  testWidgets('Settings shows a connection hint when Pro info did not load', (
    tester,
  ) async {
    // Widget tests must restore the platform override before they end.
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    store.available = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adsRemovedProvider.overrideWith((ref) async => false),
          purchaseControllerProvider.overrideWith((ref) {
            final controller = build(retryDelays: const []);
            controller.initialize();
            return controller;
          }),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pro-product-load-hint')), findsOneWidget);
    expect(
      find.text("Couldn't load Pro info. Check your connection and try again."),
      findsWidgets,
    );
    final buy = find.widgetWithText(FilledButton, 'Buy Lv Book Pro');
    expect(buy, findsOneWidget);
    expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);

    // The store comes back: tapping Buy reloads and starts the purchase.
    store.available = true;
    await tester.tap(buy);
    // The purchase is now pending (spinner animates), so pump instead of
    // settling.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(store.buyCalls, 1);
    expect(find.byKey(const Key('pro-product-load-hint')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}

PurchaseDetails _pro(
  PurchaseStatus status, {
  String? id,
  bool pendingComplete = false,
}) {
  return PurchaseDetails(
    purchaseID: id,
    productID: PurchaseController.proProductId,
    verificationData: PurchaseVerificationData(
      localVerificationData: '',
      serverVerificationData: '',
      source: 'test',
    ),
    transactionDate: null,
    status: status,
  )..pendingCompletePurchase = pendingComplete;
}

class _FakeOwnedPurchasesSource implements OwnedPurchasesSource {
  List<PurchaseDetails> purchases = const [];
  int calls = 0;

  @override
  Future<OwnedPurchasesResult> query() async {
    calls++;
    return OwnedPurchasesResult.success(purchases);
  }
}

class _FakeStore implements InAppPurchase {
  final _controller = StreamController<List<PurchaseDetails>>.broadcast();
  final completed = <PurchaseDetails>[];
  bool available = true;
  bool productError = false;
  bool hangProductQuery = false;
  Completer<void>? productGate;
  int availabilityChecks = 0;
  int productQueries = 0;
  int buyCalls = 0;

  void emit(List<PurchaseDetails> purchases) => _controller.add(purchases);

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _controller.stream;

  @override
  Future<bool> isAvailable() async {
    availabilityChecks++;
    return available;
  }

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async {
    productQueries++;
    if (hangProductQuery) await Completer<void>().future;
    final gate = productGate;
    if (gate != null) await gate.future;
    if (productError) {
      return ProductDetailsResponse(
        productDetails: const [],
        notFoundIDs: identifiers.toList(),
        error: IAPError(
          source: 'test',
          code: 'service_unavailable',
          message: 'offline',
        ),
      );
    }
    return ProductDetailsResponse(
      productDetails: [
        ProductDetails(
          id: PurchaseController.proProductId,
          title: 'Lv Book Pro',
          description: '',
          price: '₩4,900',
          rawPrice: 4900,
          currencyCode: 'KRW',
        ),
      ],
      notFoundIDs: const [],
    );
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    buyCalls++;
    return true;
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
