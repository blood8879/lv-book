import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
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
  late _FakePlayCountrySource country;

  setUp(() {
    country = _FakePlayCountrySource();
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
    ReportedPurchasesStore? reported,
    DateTime Function()? clock,
    List<Duration> ackRetryDelays = const [
      Duration(milliseconds: 10),
      Duration(milliseconds: 20),
    ],
    Duration buyRetryCooldown = Duration.zero,
  }) {
    return PurchaseController(
      buyRetryCooldown: buyRetryCooldown,
      playCountrySource: country,
      acknowledgeRetryDelays: ackRetryDelays,
      clock: clock ?? DateTime.now,
      reportedPurchasesStore: reported,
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

    test('Buy while the store is still unreachable reports store_unavailable '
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
        AnalyticsParams.reason: AnalyticsValues.storeUnavailable,
      });
      expect(controller.notice?.code, PurchaseNoticeCode.billingUnavailable);
      expect(controller.productLoadFailed, isTrue);
      expect(
        controller.productUnavailableReason,
        ProductUnavailableReason.storeUnavailable,
      );
      controller.dispose();
    });

    group('2.6.5 product_not_ready split', () {
      test('L1 the real plugin reports a failed country lookup as "": '
          'timeout, not product_not_found', () async {
        store.productMissing = true;
        country.code = '';
        final controller = build(retryDelays: const []);
        await controller.initialize();
        expect(
          controller.productUnavailableReason,
          ProductUnavailableReason.timeout,
        );
        await controller.buyPro();
        expect(
          analytics.named(AnalyticsEvents.proPurchaseFailed).single.params,
          {AnalyticsParams.reason: AnalyticsValues.timeout},
        );
        controller.dispose();
      });

      test('M1 country is sent only with product_not_found and only as a '
          'two-letter code', () {
        expect(
          sanitizeAnalyticsParams({
            AnalyticsParams.reason: AnalyticsValues.productNotFound,
            AnalyticsParams.country: 'KR',
          }),
          {
            AnalyticsParams.reason: AnalyticsValues.productNotFound,
            AnalyticsParams.country: 'KR',
          },
        );
        for (final bad in ['', 'kr', 'KOR', 'K1', 'Seoul']) {
          expect(
            sanitizeAnalyticsParams({AnalyticsParams.country: bad}),
            isEmpty,
            reason: bad,
          );
        }
        expect(
          sanitizeAnalyticsParams({AnalyticsParams.reason: 'KR'}),
          isEmpty,
          reason: 'a country code is allowed only under `country`',
        );
      });

      test('M1 a lower-case country from Play is normalised', () async {
        store.productMissing = true;
        country.code = 'in';
        final controller = build(retryDelays: const []);
        await controller.initialize();
        await controller.buyPro();
        expect(
          analytics
              .named(AnalyticsEvents.proPurchaseFailed)
              .single
              .params[AnalyticsParams.country],
          'IN',
        );
        controller.dispose();
      });

      test('L2 Restore while the store does not answer shows the connection '
          'notice', () async {
        store.hangAvailability = true;
        final controller = build(
          retryDelays: const [],
          queryTimeout: const Duration(milliseconds: 20),
        );
        await controller.initialize();
        expect(
          controller.productUnavailableReason,
          ProductUnavailableReason.timeout,
        );

        await controller.restorePurchases();

        expect(controller.notice?.code, PurchaseNoticeCode.productNotReady);
        expect(analytics.named(AnalyticsEvents.proRestore).single.params, {
          AnalyticsParams.result: AnalyticsValues.unavailable,
        });
        controller.dispose();
      });

      test('L3 a purchase stream that cannot be subscribed still has a '
          'reason (store_unavailable)', () async {
        store.throwOnListen = true;
        final controller = build(retryDelays: const []);
        await controller.initialize();
        expect(controller.productLoadFailed, isTrue);
        expect(
          controller.productUnavailableReason,
          ProductUnavailableReason.storeUnavailable,
        );
        controller.dispose();
      });

      test('an empty answer while Play is unreachable is a timeout, not a '
          'region', () async {
        store.productMissing = true;
        country.code = null;
        final controller = build(retryDelays: const []);
        await controller.initialize();
        expect(
          controller.productUnavailableReason,
          ProductUnavailableReason.timeout,
        );
        expect(controller.notice?.code, PurchaseNoticeCode.productNotReady);

        await controller.buyPro();
        expect(
          analytics.named(AnalyticsEvents.proPurchaseFailed).single.params,
          {AnalyticsParams.reason: AnalyticsValues.timeout},
        );
        controller.dispose();
      });

      test(
        'a country lookup that throws or hangs also counts as no answer',
        () async {
          store.productMissing = true;
          country.error = true;
          final controller = build(
            retryDelays: const [],
            queryTimeout: const Duration(milliseconds: 20),
          );
          await controller.initialize();
          expect(
            controller.productUnavailableReason,
            ProductUnavailableReason.timeout,
          );

          country
            ..error = false
            ..hang = true;
          await controller.buyPro();
          expect(
            controller.productUnavailableReason,
            ProductUnavailableReason.timeout,
          );
          controller.dispose();
        },
      );

      test(
        'the country is asked only when the product query is empty',
        () async {
          final controller = build(retryDelays: const []);
          await controller.initialize();
          expect(controller.proProduct, isNotNull);
          expect(country.calls, 0);
          controller.dispose();
        },
      );

      test('no Pro in the Play country: product_not_found + country, but the '
          'connection notice (M1)', () async {
        store.productMissing = true;
        final controller = build(retryDelays: const []);
        await controller.initialize();
        expect(
          controller.notice?.code,
          PurchaseNoticeCode.productNotReady,
          reason:
              'no developer-facing "Play Console" text, and no region '
              'claim while the query response code is unknown',
        );
        expect(
          controller.productUnavailableReason,
          ProductUnavailableReason.productNotFound,
        );

        await controller.buyPro();

        expect(store.buyCalls, 0);
        expect(analytics.named(AnalyticsEvents.proPurchaseStart), isEmpty);
        expect(
          analytics.named(AnalyticsEvents.proPurchaseFailed).single.params,
          {
            AnalyticsParams.reason: AnalyticsValues.productNotFound,
            AnalyticsParams.country: 'KR',
          },
        );
        expect(controller.notice?.code, PurchaseNoticeCode.productNotReady);
        controller.dispose();
      });

      test(
        'a store that does not answer: timeout + connection notice',
        () async {
          store.hangProductQuery = true;
          final controller = build(
            retryDelays: const [],
            queryTimeout: const Duration(milliseconds: 20),
          );
          await controller.initialize();
          expect(
            controller.productUnavailableReason,
            ProductUnavailableReason.timeout,
          );

          await controller.buyPro();

          expect(
            analytics.named(AnalyticsEvents.proPurchaseFailed).single.params,
            {AnalyticsParams.reason: AnalyticsValues.timeout},
          );
          expect(controller.notice?.code, PurchaseNoticeCode.productNotReady);
          controller.dispose();
        },
      );

      test('a store query error counts as store_unavailable', () async {
        store.productError = true;
        final controller = build(retryDelays: const []);
        await controller.initialize();

        await controller.buyPro();

        expect(
          analytics.named(AnalyticsEvents.proPurchaseFailed).single.params,
          {AnalyticsParams.reason: AnalyticsValues.storeUnavailable},
        );
        expect(controller.notice?.code, PurchaseNoticeCode.billingUnavailable);
        controller.dispose();
      });

      test(
        'each reason is logged at most once per run, however many taps',
        () async {
          store.available = false;
          final controller = build(retryDelays: const []);
          await controller.initialize();

          for (var i = 0; i < 4; i++) {
            await controller.buyPro();
          }
          // The account's country turns out not to have Pro: a new reason.
          store.available = true;
          store.productMissing = true;
          await controller.buyPro();
          await controller.buyPro();

          expect(store.availabilityChecks, 1 + 6, reason: 'every tap reloads');
          expect(
            analytics
                .named(AnalyticsEvents.proPurchaseFailed)
                .map((e) => e.params[AnalyticsParams.reason])
                .toList(),
            [AnalyticsValues.storeUnavailable, AnalyticsValues.productNotFound],
          );
          expect(
            controller.messageSerial,
            greaterThanOrEqualTo(7),
            reason: 'every tap still tells the user why',
          );
          expect(analytics.named(AnalyticsEvents.proPurchaseStart), isEmpty);
          controller.dispose();
        },
      );

      test('the old product_not_ready value is no longer sent', () {
        expect(AnalyticsValues.all, isNot(contains('product_not_ready')));
        expect(
          AnalyticsValues.all,
          containsAll(['store_unavailable', 'product_not_found', 'timeout']),
        );
      });

      test(
        'a failed tap blocks Buy for the cooldown (no reload, no log)',
        () async {
          store.available = false;
          final controller = build(
            retryDelays: const [],
            buyRetryCooldown: const Duration(milliseconds: 60),
          );
          await controller.initialize();
          final checks = store.availabilityChecks;

          await controller.buyPro();
          expect(controller.buyRetryCoolingDown, isTrue);
          expect(
            controller.purchasePending,
            isFalse,
            reason: 'no "processing" spinner during the cooldown',
          );
          final serial = controller.messageSerial;

          await controller.buyPro();
          await controller.buyPro();
          expect(store.availabilityChecks, checks + 1, reason: 'taps ignored');
          expect(
            controller.messageSerial,
            serial,
            reason: 'no stacked notices',
          );

          var notified = false;
          controller.addListener(() => notified = true);
          await Future<void>.delayed(const Duration(milliseconds: 80));
          expect(controller.buyRetryCoolingDown, isFalse);
          expect(notified, isTrue, reason: 'the button re-enables itself');

          store.available = true;
          await controller.buyPro();
          expect(
            store.buyCalls,
            1,
            reason: 'Buy works again after the cooldown',
          );
          controller.dispose();
        },
      );

      test('a successful reload on tap starts no cooldown', () async {
        store.available = false;
        final controller = build(
          retryDelays: const [],
          buyRetryCooldown: const Duration(seconds: 30),
        );
        await controller.initialize();

        store.available = true;
        await controller.buyPro();
        expect(store.buyCalls, 1);
        expect(controller.buyRetryCoolingDown, isFalse);
        controller.dispose();
      });

      test(
        'Restore while billing is unusable shows the device notice',
        () async {
          store.available = false;
          final controller = build(retryDelays: const []);
          await controller.initialize();

          await controller.restorePurchases();

          expect(
            controller.notice?.code,
            PurchaseNoticeCode.billingUnavailable,
          );
          expect(analytics.named(AnalyticsEvents.proRestore).single.params, {
            AnalyticsParams.result: AnalyticsValues.unavailable,
          });
          controller.dispose();
        },
      );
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

    test('unacknowledged Pro found by the startup sync is pro_restored, '
        'not a GA4 purchase', () async {
      owned.purchases = [
        _pro(PurchaseStatus.purchased, id: 'GPA.7', pendingComplete: true),
      ];
      final controller = await ready();

      expect(repository.adsRemoved, isTrue);
      expect(analytics.named(AnalyticsEvents.proRestored).single.params, {
        AnalyticsParams.source: AnalyticsValues.sourceStoreSync,
      });
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), isEmpty);
      expect(analytics.purchases, isEmpty);
      expect(store.completed, hasLength(1));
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
        expect(analytics.named(AnalyticsEvents.proRestored), isEmpty);
        expect(store.completed, hasLength(1), reason: 'acknowledged once');
        controller.dispose();
      },
    );

    test('a pending payment that clears is a sale (purchase flow)', () async {
      final controller = await ready();
      await controller.buyPro();
      // The plugin reports pendingCompletePurchase=true for PENDING too, and
      // the purchase token stays the same when it becomes PURCHASED.
      store.emit([
        _pro(
          PurchaseStatus.pending,
          id: '',
          token: 'tok-3',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), isEmpty);
      expect(store.completed, isEmpty, reason: 'PENDING is never acknowledged');

      store.emit([
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.3',
          token: 'tok-3',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(
        analytics.named(AnalyticsEvents.proPurchaseSuccess).single.params,
        {AnalyticsParams.source: AnalyticsValues.sourcePurchaseFlow},
      );
      expect(analytics.purchases.single.transactionId, 'GPA.3');
      expect(
        store.completed.single.status,
        PurchaseStatus.purchased,
        reason: 'N1: the PURCHASED update is acknowledged',
      );
      controller.dispose();
    });

    test('a store error keeps reason=error on pro_purchase_failed', () async {
      final controller = await ready();
      await controller.buyPro();
      store.emit([_pro(PurchaseStatus.error)]);
      await Future<void>.delayed(Duration.zero);

      final params = analytics
          .named(AnalyticsEvents.proPurchaseFailed)
          .single
          .params;
      expect(params[AnalyticsParams.reason], AnalyticsValues.error);
      expect(
        AnalyticsValues.billingCodes,
        contains(params[AnalyticsParams.code]),
        reason: '2.6.6: the Play response code rides along',
      );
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

  group('cross-check fixes (PR #1 review)', () {
    // B1: Buy must not start twice while the first entitlement sync of a
    // reload (offline at startup) is still running.
    test('B1 second Buy / Restore during the first sync is ignored', () async {
      store.available = false;
      final controller = build(retryDelays: const []);
      await controller.initialize();

      store.available = true;
      final gate = owned.gate = Completer<void>();
      final first = controller.buyPro();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(controller.loading, isFalse, reason: 'product already loaded');
      expect(controller.purchasePending, isTrue, reason: 'buttons disabled');

      await controller.buyPro();
      await controller.restorePurchases();
      gate.complete();
      await first;

      expect(store.buyCalls, 1);
      expect(analytics.named(AnalyticsEvents.proPurchaseStart), hasLength(1));
      expect(analytics.named(AnalyticsEvents.proRestore), isEmpty);
      controller.dispose();
    });

    test('B1 Restore in progress blocks Buy', () async {
      // Offline at startup: Restore reloads the store and then waits for the
      // first entitlement sync. The product is already loaded (loading is
      // false), so only the restore-in-progress state can block Buy here.
      store.available = false;
      final controller = build(retryDelays: const []);
      await controller.initialize();

      store.available = true;
      final gate = owned.gate = Completer<void>();
      final restore = controller.restorePurchases();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(controller.loading, isFalse);
      expect(controller.proProduct, isNotNull);
      expect(controller.purchasePending, isTrue);

      await controller.buyPro();
      gate.complete();
      await restore;

      expect(store.buyCalls, 0);
      expect(analytics.named(AnalyticsEvents.proPurchaseStart), isEmpty);
      expect(analytics.named(AnalyticsEvents.proRestore), hasLength(1));
      controller.dispose();
    });

    // R2: the reload's first sync finds Pro already owned -> no Play sheet.
    test('R2 Buy does not open Play when the sync found Pro', () async {
      store.available = false;
      final controller = build(retryDelays: const []);
      await controller.initialize();

      store.available = true;
      owned.purchases = [_pro(PurchaseStatus.purchased, id: 'GPA.2')];
      await controller.buyPro();

      expect(repository.adsRemoved, isTrue);
      expect(store.buyCalls, 0);
      expect(controller.notice?.code, PurchaseNoticeCode.proActivated);
      expect(analytics.named(AnalyticsEvents.proPurchaseStart), isEmpty);
      expect(analytics.named(AnalyticsEvents.proPurchaseFailed), isEmpty);
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });

    // B2 (decision 3f): purchases found by sync are pro_restored, so the
    // missing-price path can no longer drop a GA4 purchase.
    test('B2 sync while the product is missing: pro_restored only, '
        'no GA4 purchase later either', () async {
      store.productError = true;
      owned.purchases = [
        _pro(PurchaseStatus.purchased, id: 'GPA.5', pendingComplete: true),
      ];
      final controller = build();
      await controller.initialize();
      store.productError = false;
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(controller.proProduct, isNotNull);
      expect(analytics.named(AnalyticsEvents.proRestored).single.params, {
        AnalyticsParams.source: AnalyticsValues.sourceStoreSync,
      });
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), isEmpty);
      expect(analytics.purchases, isEmpty);
      expect(store.completed, hasLength(1));
      controller.dispose();
    });

    test(
      'B2 Restore finding an unacknowledged Pro: pro_restored(restore)',
      () async {
        final controller = build();
        await controller.initialize();
        owned.purchases = [
          _pro(PurchaseStatus.purchased, id: 'GPA.8', pendingComplete: true),
        ];
        await controller.restorePurchases();

        expect(analytics.named(AnalyticsEvents.proRestored).single.params, {
          AnalyticsParams.source: AnalyticsValues.sourceRestore,
        });
        expect(analytics.purchases, isEmpty);
        expect(controller.notice?.code, PurchaseNoticeCode.proActivated);
        controller.dispose();
      },
    );

    test('B2 a sale on this device before the price is known is logged as '
        'GA4 purchase once the product loads', () async {
      store.productError = true;
      final controller = build();
      await controller.initialize();

      store.emit([
        _pro(PurchaseStatus.purchased, id: 'GPA.4', pendingComplete: true),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), hasLength(1));
      expect(analytics.purchases, isEmpty, reason: 'deferred: no price yet');

      store.productError = false;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(analytics.purchases.single.transactionId, 'GPA.4');
      expect(analytics.purchases.single.currency, 'KRW');
      controller.dispose();
    });

    // R1: reported order IDs survive a restart.
    test(
      'R1 an unacknowledged order is reported once across restarts',
      () async {
        final reported = MemoryReportedPurchasesStore();
        owned.purchases = [
          _pro(PurchaseStatus.purchased, id: 'GPA.6', pendingComplete: true),
        ];
        final first = build(reported: reported);
        await first.initialize();
        first.dispose();

        final second = build(reported: reported);
        await second.initialize();
        second.dispose();

        expect(analytics.named(AnalyticsEvents.proRestored), hasLength(1));
        expect(reported.ids, {'GPA.6'});
      },
    );

    test('R1 a sale on this device is reported once across restarts', () async {
      final reported = MemoryReportedPurchasesStore();
      final first = build(reported: reported);
      await first.initialize();
      final sale = _pro(
        PurchaseStatus.purchased,
        id: 'GPA.10',
        pendingComplete: true,
      );
      store.emit([sale]);
      await Future<void>.delayed(Duration.zero);
      first.dispose();

      // Acknowledge did not stick: the next launch's sync sees it again.
      owned.purchases = [sale];
      final second = build(reported: reported);
      await second.initialize();
      second.dispose();

      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), hasLength(1));
      expect(analytics.purchases, hasLength(1));
      expect(analytics.named(AnalyticsEvents.proRestored), isEmpty);
    });

    test('the sale is recorded after the acknowledge', () async {
      final controller = build();
      await controller.initialize();
      int? successAtAck;
      int? restoredAtAck;
      store.onComplete = (_) {
        successAtAck ??= analytics
            .named(AnalyticsEvents.proPurchaseSuccess)
            .length;
        restoredAtAck ??= analytics.named(AnalyticsEvents.proRestored).length;
      };

      await controller.buyPro();
      store.emit([
        _pro(PurchaseStatus.purchased, id: 'GPA.12', pendingComplete: true),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(successAtAck, 0);
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), hasLength(1));

      successAtAck = null;
      owned.purchases = [
        _pro(PurchaseStatus.purchased, id: 'GPA.13', pendingComplete: true),
      ];
      await controller.restorePurchases();
      expect(restoredAtAck, 0);
      expect(analytics.named(AnalyticsEvents.proRestored), hasLength(1));
      controller.dispose();
    });

    test('Restore shows progress while it reloads the store', () async {
      store.available = false;
      final controller = build(retryDelays: const []);
      await controller.initialize();
      expect(controller.purchasePending, isFalse);

      store.available = true;
      store.productGate = Completer<void>();
      final restore = controller.restorePurchases();
      await Future<void>.delayed(Duration.zero);
      expect(controller.purchasePending, isTrue, reason: 'tile disabled');

      await controller.restorePurchases();
      await controller.buyPro();
      store.productGate!.complete();
      await restore;

      expect(controller.purchasePending, isFalse);
      expect(analytics.named(AnalyticsEvents.proRestore), hasLength(1));
      expect(store.buyCalls, 0);
      controller.dispose();
    });

    test('GA4 purchase uses the price the purchase started with; no order '
        'ID means no purchase event', () async {
      final controller = build();
      await controller.initialize();
      await controller.buyPro();
      store.emit([
        _pro(PurchaseStatus.purchased, id: 'GPA.14', pendingComplete: true),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(analytics.purchases.single.value, 4900);
      expect(analytics.purchases.single.currency, 'KRW');

      // A promo-code redemption has no order ID.
      await controller.buyPro();
      store.emit([
        _pro(PurchaseStatus.purchased, id: '', pendingComplete: true),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), hasLength(2));
      expect(analytics.purchases, hasLength(1));
      controller.dispose();
    });

    // R3: the stream and the sync deliver separate objects for one order.
    test('R3 one order is acknowledged once', () async {
      final controller = build();
      await controller.initialize();
      store.emit([
        _pro(
          PurchaseStatus.pending,
          id: '',
          token: 'tok-11',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      store.emit([
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.11',
          token: 'tok-11',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      owned.purchases = [
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.11',
          token: 'tok-11',
          pendingComplete: true,
        ),
      ];
      await controller.restorePurchases();

      expect(store.completed, hasLength(1));
      expect(store.completed.single.status, PurchaseStatus.purchased);
      controller.dispose();
    });

    // N2: the stream (sale on this device) and Restore race for one order.
    test('N2 Restore during the sale acknowledge keeps it a sale', () async {
      final controller = build();
      await controller.initialize();
      await controller.buyPro();

      store.completeGate = Completer<void>();
      store.emit([
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.20',
          token: 'tok-20',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(controller.purchasePending, isFalse);

      owned.purchases = [
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.20',
          token: 'tok-20',
          pendingComplete: true,
        ),
      ];
      await controller.restorePurchases();
      store.completeGate!.complete();
      await Future<void>.delayed(Duration.zero);

      expect(
        analytics.named(AnalyticsEvents.proPurchaseSuccess).single.params,
        {AnalyticsParams.source: AnalyticsValues.sourcePurchaseFlow},
      );
      expect(analytics.purchases.single.transactionId, 'GPA.20');
      expect(analytics.named(AnalyticsEvents.proRestored), isEmpty);
      expect(store.completed, hasLength(1));
      controller.dispose();
    });

    test(
      'N2 a slow reported-orders load cannot report one order twice',
      () async {
        final reported = _SlowReportedStore();
        final controller = build(reported: reported);
        await controller.initialize();
        await controller.buyPro();

        final sale = _pro(
          PurchaseStatus.purchased,
          id: 'GPA.21',
          token: 'tok-21',
          pendingComplete: true,
        );
        store.emit([sale]);
        await Future<void>.delayed(Duration.zero);
        owned.purchases = [sale];
        final restore = controller.restorePurchases();
        await Future<void>.delayed(const Duration(milliseconds: 5));
        reported.gate.complete();
        await restore;
        await Future<void>.delayed(Duration.zero);

        expect(
          analytics.named(AnalyticsEvents.proPurchaseSuccess),
          hasLength(1),
        );
        expect(analytics.purchases, hasLength(1));
        expect(analytics.named(AnalyticsEvents.proRestored), isEmpty);
        controller.dispose();
      },
    );

    // N3: Restore tapped while a background retry is loading the store.
    test('N3 Restore during a background load waits and then runs', () async {
      store.available = false;
      final controller = build(retryDelays: const [Duration(milliseconds: 10)]);
      await controller.initialize();

      store.available = true;
      store.productGate = Completer<void>();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.loading, isTrue, reason: 'background retry running');

      final restore = controller.restorePurchases();
      await Future<void>.delayed(Duration.zero);
      expect(controller.purchasePending, isTrue, reason: 'tile shows progress');

      store.productGate!.complete();
      await restore;

      expect(analytics.named(AnalyticsEvents.proRestore).single.params, {
        AnalyticsParams.result: AnalyticsValues.nothing,
      });
      expect(controller.purchasePending, isFalse);
      controller.dispose();
    });

    // N7: a purchase started here that completes while the app is closed.
    test('N7 started here, completed while closed (within 7 days): GA4 '
        'purchase with the start price', () async {
      final reported = MemoryReportedPurchasesStore();
      var now = DateTime.utc(2026, 12, 1, 9);
      final first = build(reported: reported, clock: () => now);
      await first.initialize();
      await first.buyPro();
      store.emit([
        _pro(
          PurchaseStatus.pending,
          id: '',
          token: 'tok-30',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      first.dispose();
      expect(reported.start?.price, 4900);

      // Price changed meanwhile; the sale keeps the price it started with.
      store.priceKrw = 5900;
      now = now.add(const Duration(days: 2));
      owned.purchases = [
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.30',
          token: 'tok-30',
          pendingComplete: true,
        ),
      ];
      final second = build(reported: reported, clock: () => now);
      await second.initialize();

      expect(
        analytics.named(AnalyticsEvents.proPurchaseSuccess).single.params,
        {AnalyticsParams.source: AnalyticsValues.sourceStoreSync},
      );
      expect(analytics.purchases.single.value, 4900);
      expect(analytics.purchases.single.currency, 'KRW');
      expect(analytics.purchases.single.transactionId, 'GPA.30');
      expect(analytics.named(AnalyticsEvents.proRestored), isEmpty);
      expect(reported.start, isNull, reason: 'used once');
      second.dispose();
    });

    test('N7 a start older than 7 days is pro_restored', () async {
      final reported = MemoryReportedPurchasesStore()
        ..start = PurchaseStartRecord(
          productId: PurchaseController.proProductId,
          startedAt: DateTime.utc(2026, 11, 1),
          price: 4900,
          currency: 'KRW',
        );
      owned.purchases = [
        _pro(PurchaseStatus.purchased, id: 'GPA.31', pendingComplete: true),
      ];
      final controller = build(
        reported: reported,
        clock: () => DateTime.utc(2026, 12, 1),
      );
      await controller.initialize();

      expect(analytics.named(AnalyticsEvents.proRestored).single.params, {
        AnalyticsParams.source: AnalyticsValues.sourceStoreSync,
      });
      expect(analytics.purchases, isEmpty);
      controller.dispose();
    });

    // An acknowledge error comes back as a BillingResult, not an exception.
    test('acknowledge error response is retried in the same run', () async {
      final controller = build();
      await controller.initialize();
      store.ackResponses.addAll([
        BillingResponse.serviceUnavailable,
        BillingResponse.error,
      ]);
      store.emit([
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.40',
          token: 'tok-40',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(store.completed, hasLength(1));

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(store.completed, hasLength(3), reason: 'two retries, then OK');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(store.completed, hasLength(3), reason: 'no retry after OK');
      expect(analytics.named(AnalyticsEvents.proPurchaseSuccess), hasLength(1));
      controller.dispose();
    });

    test(
      'after the last acknowledge retry a Restore acknowledges again',
      () async {
        final controller = build(
          ackRetryDelays: const [Duration(milliseconds: 10)],
        );
        await controller.initialize();
        store.ackResponses.addAll([
          BillingResponse.serviceUnavailable,
          BillingResponse.serviceUnavailable,
        ]);
        final sale = _pro(
          PurchaseStatus.purchased,
          id: 'GPA.41',
          token: 'tok-41',
          pendingComplete: true,
        );
        store.emit([sale]);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(store.completed, hasLength(2), reason: 'first try + 1 retry');

        owned.purchases = [sale];
        await controller.restorePurchases();
        expect(store.completed, hasLength(3), reason: 'token released');
        expect(
          analytics.named(AnalyticsEvents.proPurchaseSuccess),
          hasLength(1),
        );
        expect(analytics.named(AnalyticsEvents.proRestored), isEmpty);
        controller.dispose();
      },
    );

    test('dispose cancels pending acknowledge retries', () async {
      final controller = build();
      await controller.initialize();
      store.ackResponses.add(BillingResponse.error);
      store.emit([
        _pro(
          PurchaseStatus.purchased,
          id: 'GPA.42',
          token: 'tok-42',
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      controller.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(store.completed, hasLength(1));
    });

    test('a cancelled purchase clears the start record, so a Pro bought '
        'elsewhere is pro_restored', () async {
      final reported = MemoryReportedPurchasesStore();
      final controller = build(reported: reported);
      await controller.initialize();
      await controller.buyPro();
      expect(reported.start, isNotNull);

      store.emit([_pro(PurchaseStatus.canceled)]);
      await Future<void>.delayed(Duration.zero);
      expect(reported.start, isNull);

      owned.purchases = [
        _pro(PurchaseStatus.purchased, id: 'GPA.43', pendingComplete: true),
      ];
      await controller.restorePurchases();
      expect(analytics.named(AnalyticsEvents.proRestored).single.params, {
        AnalyticsParams.source: AnalyticsValues.sourceRestore,
      });
      expect(analytics.purchases, isEmpty);
      controller.dispose();
    });

    test('a PENDING update keeps the start record', () async {
      final reported = MemoryReportedPurchasesStore();
      final controller = build(reported: reported);
      await controller.initialize();
      await controller.buyPro();
      store.emit([
        _pro(PurchaseStatus.pending, id: '', token: 't', pendingComplete: true),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(reported.start, isNotNull);
      controller.dispose();
    });

    test('N7 the start record round-trips through JSON', () {
      final record = PurchaseStartRecord(
        productId: 'lv_book_pro',
        startedAt: DateTime.utc(2026, 12, 5, 10),
        price: 4900,
        currency: 'KRW',
      );
      final back = PurchaseStartRecord.fromJson(record.toJson())!;
      expect(back.productId, 'lv_book_pro');
      expect(back.startedAt, DateTime.utc(2026, 12, 5, 10));
      expect(back.price, 4900);
      expect(back.currency, 'KRW');
      expect(PurchaseStartRecord.fromJson({'productId': 1}), isNull);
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
      find.text(
        "Google Play purchases aren't available on this device. Check that "
        "you're signed in to the Play Store with a Google account and that "
        'the Play Store is up to date, then reopen the app.',
      ),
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

  testWidgets('L2 dispose cancels the Buy retry cooldown timer', (
    tester,
  ) async {
    // testWidgets fails the test if a Timer is still pending at the end.
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    store.available = false;
    final controller = build(
      retryDelays: const [],
      buyRetryCooldown: const Duration(minutes: 5),
    );
    await controller.initialize();
    await controller.buyPro();
    expect(controller.buyRetryCoolingDown, isTrue);
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'Settings: connection hint for product_not_found (ko) and Buy disabled during the retry '
    'cooldown',
    (tester) async {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      store.productMissing = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adsRemovedProvider.overrideWith((ref) async => false),
            purchaseControllerProvider.overrideWith((ref) {
              final controller = build(
                retryDelays: const [],
                buyRetryCooldown: const Duration(seconds: 3),
              );
              controller.initialize();
              return controller;
            }),
          ],
          child: MaterialApp(
            locale: const Locale('ko'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final hint = find.byKey(const Key('pro-product-load-hint'));
      expect(hint, findsOneWidget);
      expect(tester.widget<Text>(hint).data, l10nKo.purchaseProductNotReady);
      final buy = find.widgetWithText(FilledButton, l10nKo.proBuyButton);
      expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);

      await tester.tap(buy);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        tester.widget<FilledButton>(buy).onPressed,
        isNull,
        reason: 'disabled right after a tap that found no product',
      );
      expect(analytics.named(AnalyticsEvents.proPurchaseFailed), hasLength(1));

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}

PurchaseDetails _pro(
  PurchaseStatus status, {
  String? id,
  String token = '',
  bool pendingComplete = false,
}) {
  return PurchaseDetails(
    purchaseID: id,
    productID: PurchaseController.proProductId,
    verificationData: PurchaseVerificationData(
      localVerificationData: '',
      serverVerificationData: token,
      source: 'test',
    ),
    transactionDate: null,
    status: status,
  )..pendingCompletePurchase = pendingComplete;
}

class _FakeOwnedPurchasesSource implements OwnedPurchasesSource {
  List<PurchaseDetails> purchases = const [];
  int calls = 0;

  /// When set, the next query waits for it (a slow first sync).
  Completer<void>? gate;

  @override
  Future<OwnedPurchasesResult> query() async {
    calls++;
    final g = gate;
    if (g != null) {
      gate = null;
      await g.future;
    }
    return OwnedPurchasesResult.success(purchases);
  }
}

class _FakeStore implements InAppPurchase {
  final _controller = StreamController<List<PurchaseDetails>>.broadcast();
  final completed = <PurchaseDetails>[];
  bool available = true;
  bool productError = false;
  bool hangProductQuery = false;

  /// The query succeeds but Play offers no Pro (not sold in this country).
  bool productMissing = false;
  Completer<void>? productGate;
  int availabilityChecks = 0;
  int productQueries = 0;
  int buyCalls = 0;
  int priceKrw = 4900;

  void emit(List<PurchaseDetails> purchases) => _controller.add(purchases);

  @override
  Stream<List<PurchaseDetails>> get purchaseStream {
    if (throwOnListen) throw StateError('no billing service');
    return _controller.stream;
  }

  /// The purchase stream cannot even be subscribed.
  bool throwOnListen = false;

  /// isAvailable() never answers (bounded by the controller's timeout).
  bool hangAvailability = false;

  @override
  Future<bool> isAvailable() async {
    availabilityChecks++;
    if (hangAvailability) await Completer<void>().future;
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
          message: 'platform_exception',
        ),
      );
    }
    if (productMissing) {
      return ProductDetailsResponse(
        productDetails: const [],
        notFoundIDs: identifiers.toList(),
      );
    }
    return ProductDetailsResponse(
      productDetails: [
        ProductDetails(
          id: PurchaseController.proProductId,
          title: 'Lv Book Pro',
          description: '',
          price: '₩$priceKrw',
          rawPrice: priceKrw.toDouble(),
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

  /// Called on every acknowledge (to inspect state at that moment).
  void Function(PurchaseDetails purchase)? onComplete;

  /// When set, acknowledges wait for it (a slow acknowledge round trip).
  Completer<void>? completeGate;

  /// Responses for the next acknowledges (like Android's BillingResult);
  /// OK once empty.
  final ackResponses = <BillingResponse>[];

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      _complete(purchase);

  Future<BillingResultWrapper> _complete(PurchaseDetails purchase) async {
    onComplete?.call(purchase);
    completed.add(purchase);
    final gate = completeGate;
    if (gate != null) await gate.future;
    final code = ackResponses.isEmpty
        ? BillingResponse.ok
        : ackResponses.removeAt(0);
    return BillingResultWrapper(responseCode: code);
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

/// Reported-orders store whose first load waits for [gate].
class _SlowReportedStore extends MemoryReportedPurchasesStore {
  final gate = Completer<void>();

  @override
  Future<Set<String>> load() async {
    await gate.future;
    return super.load();
  }
}

class _FakePlayCountrySource implements PlayCountrySource {
  String? code = 'KR';
  bool error = false;
  bool hang = false;
  int calls = 0;

  @override
  Future<String?> countryCode() async {
    calls++;
    if (hang) await Completer<void>().future;
    if (error) throw StateError('billing config failed');
    return code;
  }
}
