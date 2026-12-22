/// Google Analytics for Firebase event catalogue (the one place where event
/// names, parameter keys and parameter values are defined).
///
/// Privacy rule: never send anything the user typed or picked. No readings,
/// elevations, coordinates, project / field book / site / company / BM names,
/// notes, memo text or file names. Parameters are limited to booleans, numbers
/// (counts, buckets) and the fixed strings in [AnalyticsValues]; any other
/// string is dropped by [sanitizeAnalyticsParams] before it reaches Firebase.
///
/// | Event                     | Parameters                                          | Logged from |
/// |---------------------------|-----------------------------------------------------|-------------|
/// | `screen_view`             | `screen_name`, `screen_class` ([AnalyticsScreens])  | `AnalyticsRouteObserver` (named page routes) |
/// | `fieldbook_created`       | `method` (blank/copy/import), `reduction_method`    | field book list: create sheet, duplicate, import |
/// | `fieldbook_first_entry`   | `reduction_method`                                  | field book editor: first save with a BS/FS reading |
/// | `misclosure_checked`      | `result` (pass/fail/no_reference), `arithmetic_ok`, `tolerance_mode`, `unit`, `reduction_method`, `adjusted` | field book editor: export button |
/// | `export_success`          | `format`, `bulk`, `adjusted`, `share_status` (single) / `file_count` (bulk) | export screen, bulk export screen |
/// | `export_failed`           | `format`, `bulk`                                    | export screen, bulk export screen |
/// | `import_success`          | `format` (csv/xlsx), `row_count` (bucket), `has_warnings` | field book list: import dialog |
/// | `import_failed`           | `format` (csv/xlsx), `stage` (parse/save)           | field book list: import dialog |
/// | `backup_restored`         | `field_book_count` (bucket)                         | field book list: restore backup |
/// | `project_created`         | `method` (manual/sample)                            | project list notifier / sample project |
/// | `benchmark_created`       | `kind` (bm/tbm)                                     | benchmark list notifier |
/// | `quick_memo_used`         | `has_text`, `has_audio`                             | quick memo list notifier (saved memo) |
/// | `peg_test_used`           | `action` (save/copy), `result` (pass/fail), `unit`  | peg test screen |
/// | `pro_paywall_view`        | `source` (settings/project_banner/bulk_export/benchmark_location/profile_pdf) | settings Pro panel, bulk export lock, BM location panel |
/// | `pro_paywall_open`        | `gate` (bulk_export/benchmark_location)             | the Pro purchase screen (settings Pro panel) opened from a locked feature's "Get Pro" button; logged instead of that screen's `pro_paywall_view`, which the gate already logged |
/// | `pro_purchase_start`      | –                                                   | `PurchaseController.buyPro` |
/// | `pro_purchase_success`    | `source` (purchase_flow/store_sync/restore)         | a Pro sale whose purchase flow was started on this device: `purchase_flow` = completed while the app was running (purchase stream); `store_sync` / `restore` = completed while the app was closed and found unacknowledged by the startup sync / Restore, within 7 days of the saved start (`pro_purchase_started`). Once per order ID (persisted) |
/// | `purchase` (GA4)          | `currency`, `value`, `items`, `transaction_id`      | `AnalyticsService.logPurchase`, only together with `pro_purchase_success`; value/currency = price saved when the purchase was started; skipped without an order ID (promo code) |
/// | `pro_restored`            | `source` (store_sync/restore)                       | unacknowledged Pro found by the startup sync or Restore that was not started here within 7 days (other device, no or older start record, start cancelled). Never a GA4 `purchase`. Once per order ID (persisted) |
/// | `pro_purchase_cancelled`  | –                                                   | purchase stream: user closed the Play payment sheet |
/// | `pro_purchase_failed`     | `reason` (error/start_failed/already_owned; store_unavailable/product_not_found/timeout), `country` (product_not_found only: Play billing country, e.g. KR), `code` (error/start_failed/already_owned: Play BillingResponseCode in snake_case, e.g. item_unavailable, developer_error; unknown = no result copy, exception = the launch threw; 2.6.6) | `PurchaseController`, once per `pro_purchase_start`. store_unavailable / product_not_found / timeout: Buy tapped while the Pro product could not be loaded (no `pro_purchase_start`; each reason at most once per app run; before 2.6.5 all three were `product_not_ready`, once per tap). A launch that does not open the Play sheet waits up to 1.5 s for Play's copy of the result on the purchase stream and takes its code (error / already_owned, or `pro_purchase_cancelled`); start_failed = no copy. A copy that arrives before the launch call returns (plugin reconnect + relaunch) is not an outcome. already_owned = Play says the account owns Pro: the app syncs owned purchases and grants it (cancel is `pro_purchase_cancelled`) |
/// | `pro_restore`             | `result` (restored/nothing/pending/error/unavailable) | `PurchaseController.restorePurchases` |
/// | `review_prompt_requested` | `success`                                           | `ReviewPromptCoordinator.requestReview` |
/// | `rewarded_ad_offer`       | `feature` (profile_pdf)                             | export screen: Pro/ad choice sheet with the ad option |
/// | `rewarded_ad_shown`       | `feature`                                           | `RewardedUnlockFlow` |
/// | `rewarded_ad_earned`      | `feature`                                           | `RewardedUnlockFlow` (once per attempt) |
/// | `rewarded_ad_failed`      | `feature`, `reason` (load_failed/timeout/show_failed/not_earned) | `RewardedUnlockFlow` |
/// | `app_open_ad_shown`       | –                                                   | `AppOpenAdController`: cold start, over the start splash (`AppOpenStartup`) |
/// | `app_open_ad_skipped`     | `reason` (new_user/onboarding/cooldown/timeout/load_failed/busy/ads_not_ready) | `AppOpenAdController` (not logged for Pro / no unit); new_user/onboarding/cooldown = no splash, timeout = not ready within the 2 s splash, busy = app left the foreground, ads_not_ready = ad consent (UMP) / SDK not ready within the splash (no request) |
/// | `sample_fieldbook_opened` | –                                                   | home empty state: sample opened in the editor |
/// | `onboarding_step`         | `step` ([AnalyticsValues] `step*`)                  | first-use flow: new project → first book sheet, empty-state CTAs, editor next-step hint, sample guide |
///
/// User property: `is_pro` ("true"/"false"), set by `LvBookApp` whenever the
/// Pro entitlement (`adsRemovedProvider`) is known.
///
/// The app logs the GA4 `purchase` ecommerce event itself, only for sales
/// whose purchase flow was started on this device: completed while the app
/// was running, or completed while it was closed and found by the sync /
/// Restore within 7 days of the saved start. Value and currency are the
/// price saved at the start; `transaction_id` is the Play order ID so GA4
/// de-duplicates. Every other purchase found by sync / Restore is
/// `pro_restored`. Google Play's automatic `in_app_purchase` event is a
/// separate event; use `purchase` for revenue reports.
library;

abstract final class AnalyticsEvents {
  static const fieldbookCreated = 'fieldbook_created';
  static const fieldbookFirstEntry = 'fieldbook_first_entry';
  static const misclosureChecked = 'misclosure_checked';
  static const exportSuccess = 'export_success';
  static const exportFailed = 'export_failed';
  static const importSuccess = 'import_success';
  static const importFailed = 'import_failed';
  static const backupRestored = 'backup_restored';
  static const projectCreated = 'project_created';
  static const benchmarkCreated = 'benchmark_created';
  static const quickMemoUsed = 'quick_memo_used';
  static const pegTestUsed = 'peg_test_used';
  static const proPaywallView = 'pro_paywall_view';
  static const proPaywallOpen = 'pro_paywall_open';
  static const proPurchaseStart = 'pro_purchase_start';
  static const proPurchaseSuccess = 'pro_purchase_success';
  static const proPurchaseCancelled = 'pro_purchase_cancelled';
  static const proRestored = 'pro_restored';
  static const proPurchaseFailed = 'pro_purchase_failed';
  static const proRestore = 'pro_restore';
  static const reviewPromptRequested = 'review_prompt_requested';
  static const rewardedAdOffer = 'rewarded_ad_offer';
  static const rewardedAdShown = 'rewarded_ad_shown';
  static const rewardedAdEarned = 'rewarded_ad_earned';
  static const rewardedAdFailed = 'rewarded_ad_failed';
  static const appOpenAdShown = 'app_open_ad_shown';
  static const appOpenAdSkipped = 'app_open_ad_skipped';
  static const sampleFieldbookOpened = 'sample_fieldbook_opened';
  static const onboardingStep = 'onboarding_step';

  static const all = {
    fieldbookCreated,
    fieldbookFirstEntry,
    misclosureChecked,
    exportSuccess,
    exportFailed,
    importSuccess,
    importFailed,
    backupRestored,
    projectCreated,
    benchmarkCreated,
    quickMemoUsed,
    pegTestUsed,
    proPaywallView,
    proPaywallOpen,
    proPurchaseStart,
    proPurchaseSuccess,
    proPurchaseCancelled,
    proRestored,
    proPurchaseFailed,
    proRestore,
    reviewPromptRequested,
    rewardedAdOffer,
    rewardedAdShown,
    rewardedAdEarned,
    rewardedAdFailed,
    appOpenAdShown,
    appOpenAdSkipped,
    sampleFieldbookOpened,
    onboardingStep,
  };
}

abstract final class AnalyticsParams {
  static const method = 'method';
  static const reductionMethod = 'reduction_method';
  static const result = 'result';
  static const arithmeticOk = 'arithmetic_ok';
  static const toleranceMode = 'tolerance_mode';
  static const unit = 'unit';
  static const format = 'format';
  static const bulk = 'bulk';
  static const shareStatus = 'share_status';
  static const fileCount = 'file_count';
  static const rowCount = 'row_count';
  static const hasWarnings = 'has_warnings';
  static const stage = 'stage';
  static const fieldBookCount = 'field_book_count';
  static const kind = 'kind';
  static const hasText = 'has_text';
  static const hasAudio = 'has_audio';
  static const action = 'action';
  static const source = 'source';
  static const gate = 'gate';
  static const reason = 'reason';

  /// pro_purchase_failed: Play's BillingResponseCode ([AnalyticsValues.billingCodes]).
  static const code = 'code';

  /// pro_purchase_failed{product_not_found}: Play billing country (ISO
  /// 3166-1 alpha-2, from Play, never typed by the user).
  static const country = 'country';
  static const success = 'success';

  /// rewarded_ad_*: the feature the reward unlocks.
  static const feature = 'feature';

  /// onboarding_step: which first-use step happened ([AnalyticsValues]).
  static const step = 'step';

  /// misclosure_checked / export_success: the misclosure was distributed
  /// (Correction / Adjusted RL); bulk: in at least one exported book.
  static const adjusted = 'adjusted';
}

/// The only string values a parameter may carry.
abstract final class AnalyticsValues {
  // fieldbook_created.method
  static const blank = 'blank';
  static const copy = 'copy';
  static const imported = 'import';

  // reduction_method
  static const heightOfInstrument = 'hi';
  static const riseAndFall = 'rise_fall';

  // misclosure_checked.result, peg_test_used.result
  static const pass = 'pass';
  static const fail = 'fail';
  static const noReference = 'no_reference';

  // tolerance_mode
  static const fixed = 'fixed';
  static const sqrtSetups = 'sqrt_setups';
  static const sqrtDistance = 'sqrt_distance';

  // unit
  static const metres = 'm';
  static const feet = 'ft';

  // format
  static const pdf = 'pdf';
  static const csv = 'csv';
  static const xlsx = 'xlsx';
  static const pdfCsv = 'pdf_csv';

  /// Longitudinal profile PDF: export format, pro_paywall_view.source and
  /// rewarded_ad_*.feature.
  static const profilePdf = 'profile_pdf';

  // share_status
  static const shared = 'shared';
  static const dismissed = 'dismissed';
  static const unavailable = 'unavailable';

  // import_failed.stage
  static const parse = 'parse';
  static const save = 'save';

  // project_created.method
  static const manual = 'manual';
  static const sample = 'sample';

  // benchmark_created.kind
  static const bm = 'bm';
  static const tbm = 'tbm';

  // pro_paywall_view.source; bulk_export / benchmark_location are also
  // pro_paywall_open.gate
  static const sourceSettings = 'settings';
  static const sourceProjectBanner = 'project_banner';
  static const sourceBulkExport = 'bulk_export';
  static const sourceBenchmarkLocation = 'benchmark_location';

  // pro_purchase_success.source
  static const sourcePurchaseFlow = 'purchase_flow';
  static const sourceStoreSync = 'store_sync';
  static const sourceRestore = 'restore';

  // pro_purchase_failed.reason
  static const error = 'error';
  static const startFailed = 'start_failed';

  /// Buy tapped without a Pro product (replaces `product_not_ready`, 2.6.5):
  /// billing not usable on this device / account, Pro not sold in this
  /// account's Play country, or the store did not answer (`timeout`).
  static const storeUnavailable = 'store_unavailable';
  static const productNotFound = 'product_not_found';
  static const alreadyOwned = 'already_owned';

  /// pro_purchase_failed.code (2.6.6): Google Play's BillingResponseCode
  /// for error / start_failed / already_owned, as snake_case names of
  /// `BillingResponse` (fixed strings, see [billingCodes]). `unknown` = the
  /// launch failed without a result copy; `exception` = the launch threw
  /// (plugin error, e.g. no activity). Play's ERROR is the shared `error`.
  static const codeUnknown = 'unknown';
  static const codeException = 'exception';
  static const billingCodes = {
    'service_timeout',
    'feature_not_supported',
    'service_disconnected',
    'ok',
    'user_canceled',
    'service_unavailable',
    'billing_unavailable',
    'item_unavailable',
    'developer_error',
    // BillingResponse.error is the existing [error] value ('error').
    'item_already_owned',
    'item_not_owned',
    'network_error',
    codeUnknown,
    codeException,
  };

  // pro_restore.result (also error / unavailable / pending above)
  static const restored = 'restored';
  static const nothing = 'nothing';
  static const pending = 'pending';

  // rewarded_ad_failed.reason (also timeout below)
  static const loadFailed = 'load_failed';
  static const timeout = 'timeout';
  static const showFailed = 'show_failed';
  static const notEarned = 'not_earned';

  // app_open_ad_skipped.reason (also timeout / load_failed above)
  static const newUser = 'new_user';
  static const onboarding = 'onboarding';
  static const cooldown = 'cooldown';
  static const busy = 'busy';
  static const adsNotReady = 'ads_not_ready';
  // onboarding_step.step
  /// New project created → its first level book sheet opened automatically.
  static const stepFirstFieldbookPrompt = 'first_fieldbook_prompt';

  /// A level book was created from that automatically opened sheet.
  static const stepFirstFieldbookCreated = 'first_fieldbook_created';

  /// Empty level book list: primary "New level book" / secondary import.
  static const stepEmptyCreate = 'empty_create';
  static const stepEmptyImport = 'empty_import';

  /// Editor next-step hint (closing BM → Export): shown / Export / closed.
  static const stepEditorHintShown = 'editor_hint_shown';
  static const stepEditorHintExport = 'editor_hint_export';
  static const stepEditorHintDismissed = 'editor_hint_dismissed';

  /// Sample level book guide banner: Export tapped / closed.
  static const stepSampleExport = 'sample_export';
  static const stepSampleGuideDismissed = 'sample_guide_dismissed';

  // user property is_pro
  static const trueValue = 'true';
  static const falseValue = 'false';

  static const all = {
    blank,
    copy,
    imported,
    heightOfInstrument,
    riseAndFall,
    pass,
    fail,
    noReference,
    fixed,
    sqrtSetups,
    sqrtDistance,
    metres,
    feet,
    pdf,
    csv,
    xlsx,
    pdfCsv,
    profilePdf,
    shared,
    dismissed,
    unavailable,
    parse,
    save,
    manual,
    sample,
    bm,
    tbm,
    sourceSettings,
    sourceProjectBanner,
    sourceBulkExport,
    sourceBenchmarkLocation,
    sourcePurchaseFlow,
    sourceStoreSync,
    sourceRestore,
    error,
    startFailed,
    storeUnavailable,
    productNotFound,
    alreadyOwned,
    ...billingCodes,
    restored,
    nothing,
    pending,
    loadFailed,
    timeout,
    showFailed,
    notEarned,
    newUser,
    onboarding,
    cooldown,
    busy,
    adsNotReady,
    trueValue,
    falseValue,
    stepFirstFieldbookPrompt,
    stepFirstFieldbookCreated,
    stepEmptyCreate,
    stepEmptyImport,
    stepEditorHintShown,
    stepEditorHintExport,
    stepEditorHintDismissed,
    stepSampleExport,
    stepSampleGuideDismissed,
    ...AnalyticsBuckets.all,
  };
}

/// Count buckets so exact sizes of a user's data are never sent.
abstract final class AnalyticsBuckets {
  static const all = {'0', '1', '2-5', '6-20', '21-50', '51-100', '101+'};

  static String count(int n) {
    if (n <= 0) return '0';
    if (n == 1) return '1';
    if (n <= 5) return '2-5';
    if (n <= 20) return '6-20';
    if (n <= 50) return '21-50';
    if (n <= 100) return '51-100';
    return '101+';
  }
}

/// User property names.
abstract final class AnalyticsUserProperties {
  static const isPro = 'is_pro';
}

/// `screen_view` names, set as [RouteSettings.name] at the push sites.
abstract final class AnalyticsScreens {
  static const projectList = 'project_list';
  static const projectDetail = 'project_detail';
  static const fieldbookEdit = 'fieldbook_edit';
  static const export = 'export';
  static const bulkExport = 'bulk_export';
  static const settings = 'settings';
  static const proPdfSettings = 'pro_pdf_settings';
  static const pegTest = 'peg_test';
  static const pegTestHistory = 'peg_test_history';
  static const pegTestRecord = 'peg_test_record';
  static const quickMemoList = 'quick_memo_list';

  static const all = {
    projectList,
    projectDetail,
    fieldbookEdit,
    export,
    bulkExport,
    settings,
    proPdfSettings,
    pegTest,
    pegTestHistory,
    pegTestRecord,
    quickMemoList,
  };
}

/// GA4 limits: event/param names ≤ 40 chars, string values ≤ 100 chars.
const analyticsMaxNameLength = 40;
const analyticsMaxValueLength = 100;

final _namePattern = RegExp(r'^[a-z][a-z0-9_]*$');

/// Whether [name] is a valid GA4 event / parameter name.
bool isValidAnalyticsName(String name) =>
    name.length <= analyticsMaxNameLength && _namePattern.hasMatch(name);

/// Keeps only safe parameters: booleans, finite numbers and strings from
/// [AnalyticsValues.all] (or [AnalyticsScreens.all]) under valid keys. Any
/// other value — in particular free text — is dropped.
Map<String, Object> sanitizeAnalyticsParams(Map<String, Object?> params) {
  final result = <String, Object>{};
  for (final entry in params.entries) {
    final key = entry.key;
    final value = entry.value;
    if (!isValidAnalyticsName(key)) continue;
    if (value is bool) {
      result[key] = value;
    } else if (value is num) {
      if (value.isFinite) result[key] = value;
    } else if (value is String) {
      if (value.length <= analyticsMaxValueLength &&
          (AnalyticsValues.all.contains(value) ||
              AnalyticsScreens.all.contains(value) ||
              (key == AnalyticsParams.country &&
                  isValidAnalyticsCountry(value)))) {
        result[key] = value;
      }
    }
  }
  return result;
}

/// A Play billing country code as sent in `country`: two uppercase ASCII
/// letters. Anything else is dropped.
bool isValidAnalyticsCountry(String value) =>
    RegExp(r'^[A-Z]{2}$').hasMatch(value);
