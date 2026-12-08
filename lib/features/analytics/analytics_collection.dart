/// When Google Analytics collects (owner decision 2026-12-08): only when
/// UMP allows it (outside EEA / UK / CH, or with analytics consent) **and**
/// the user's "Share usage statistics" switch is on. Debug builds never.
///
/// Order, chosen to avoid two Firebase Analytics traps seen in quiet-noti QA
/// (B1, U1): switching `analytics_storage` from granted to denied makes FA
/// reset its data and upload a cookieless `first_open` (with a new
/// app_instance_id). So:
/// - the manifest default for analytics_storage is left as it was in 2.6.1
///   (changing it to denied would trigger that reset on every updated
///   install's first launch, U1); collection itself starts off (manifest
///   `firebase_analytics_collection_enabled=false`), is turned off natively
///   in `LvBookApplication.onCreate` before the Flutter engine and Dart
///   start (a 2.6.1 install may have it persisted as on), and again from
///   Dart as soon as Firebase is up, until this decision is made;
/// - to collect: `setConsent(analytics_storage granted)` first, then
///   `setAnalyticsCollectionEnabled(true)`;
/// - not allowed (no consent, refused, withdrawn, switch off):
///   `setAnalyticsCollectionEnabled(false)` only, never consent denied (B1).
///   With collection off FA records and sends nothing.
///
/// Events, screen views, user properties and purchases that arrive before
/// both inputs are known (Firebase starts with collection off, UMP answers
/// after its update) are kept in memory, at most [AnalyticsCollectionApplier
/// .maxPending]: sent in order right after collection is turned on, dropped
/// when the decision is "off". If no decision ever comes (e.g. offline first
/// launch) they are lost with the session.
library;

/// Whether collection must be held off at process start, from what UMP
/// stored in an earlier session (the same rule as `LvBookApplication`):
/// - nothing stored yet (first install, or an update from 2.6.1, which had
///   no UMP): hold;
/// - GDPR applies (`IABTCF_gdprApplies` 1) without analytics consent
///   (consent mode analytics digit 1, else TCF Purpose 1): hold;
/// - otherwise (GDPR does not apply, or consent given): keep Firebase's
///   persisted state, so its automatic session events (session_start,
///   screen_view, user_engagement) are not lost before the UMP update.
bool holdCollectionAtStart({
  String? gdprApplies,
  String? purposeConsents,
  String? consentModeValues,
}) {
  if (gdprApplies == null || gdprApplies.isEmpty) return true;
  if (gdprApplies != '1') return false;
  final mode = consentModeValues;
  if (mode != null && mode.length == 4) {
    if (mode[3] == '1') return false;
    if (mode[3] == '2') return true;
  }
  return !(purposeConsents ?? '').startsWith('1');
}

/// The two Firebase switches this decision uses (fake in tests).
abstract interface class AnalyticsCollectionSink {
  /// `setConsent(analyticsStorageConsentGranted: true)`; ad signals untouched.
  Future<void> grantAnalyticsStorage();

  /// `setAnalyticsCollectionEnabled`.
  Future<void> setCollectionEnabled(bool enabled);
}

class AnalyticsCollectionApplier {
  final AnalyticsCollectionSink _sink;

  /// Keeps collection off whatever is decided (debug builds).
  final bool forceDisabled;

  AnalyticsCollectionApplier(this._sink, {required this.forceDisabled});

  /// Calls kept while undecided.
  static const maxPending = 100;

  bool? _userEnabled;
  bool? _consentAllowed;
  final _pending = <Future<void> Function()>[];

  /// User properties kept while undecided: only the last value per name,
  /// outside [maxPending], so a late `is_pro` is never lost to the cap.
  final _pendingProperties = <String, Future<void> Function()>{};
  int _dropped = 0;

  /// Calls waiting for the decision (tests).
  int get pendingCount => _pending.length;

  /// Calls not kept because [maxPending] was reached (tests / debugging).
  int get droppedCount => _dropped;
  bool _storageGranted = false;
  bool? _collecting;

  /// Applies run one after another, in call order.
  Future<void> _queue = Future.value();

  /// Whether collection is on now (null before the first decision).
  bool? get collecting => _collecting;

  /// The usage-statistics switch.
  Future<void> setUserEnabled(bool enabled) {
    _userEnabled = enabled;
    return _apply();
  }

  /// UMP's analytics decision ([AdsGate.analyticsAllowed]).
  Future<void> setConsentAllowed(bool allowed) {
    _consentAllowed = allowed;
    return _apply();
  }

  /// Turns collection off until both inputs are known (startup: a value
  /// persisted by an earlier version may still be on).
  Future<void> holdUntilDecided() => _enqueue(() async {
    if (_collecting != null) return;
    await _sink.setCollectionEnabled(false);
    _collecting = false;
  });

  Future<void> _apply() => _enqueue(_applyNow);

  Future<void> _enqueue(Future<void> Function() step) {
    final next = _queue.then((_) => step());
    _queue = next.catchError((Object _) {});
    return next;
  }

  bool get _on =>
      !forceDisabled && _userEnabled == true && _consentAllowed == true;

  bool get _decidedOff =>
      forceDisabled || _userEnabled == false || _consentAllowed == false;

  /// Sends one analytics call ([send]) when collection is on, keeps it while
  /// undecided, drops it when the decision is "off". In call order with the
  /// on / off changes.
  Future<void> dispatch(Future<void> Function() send) => _enqueue(() async {
    if (_collecting == true && _on) return send();
    if (_decidedOff) return;
    if (_pending.length < maxPending) {
      _pending.add(send);
    } else {
      _dropped++;
    }
  });

  /// Like [dispatch] for a user property: while undecided only the last
  /// value of [name] is kept (sent before the kept events, so they carry
  /// it).
  Future<void> dispatchUserProperty(
    String name,
    Future<void> Function() send,
  ) => _enqueue(() async {
    if (_collecting == true && _on) return send();
    if (_decidedOff) return;
    _pendingProperties[name] = send;
  });

  Future<void> _applyNow() async {
    final on = _on;
    if (on) {
      if (!_storageGranted) {
        await _sink.grantAnalyticsStorage();
        _storageGranted = true;
      }
      if (_collecting != true) await _sink.setCollectionEnabled(true);
      _collecting = true;
      // What arrived before the decision, in order, now that FA records.
      final waiting = [..._pendingProperties.values, ..._pending];
      _pendingProperties.clear();
      _pending.clear();
      for (final send in waiting) {
        try {
          await send();
        } catch (_) {}
      }
      return;
    }
    if (_collecting != false) {
      // Never analytics_storage denied here (B1): collection off is enough.
      await _sink.setCollectionEnabled(false);
    }
    _collecting = false;
    if (_decidedOff) {
      _pending.clear();
      _pendingProperties.clear();
    }
  }
}
