import '../ads/ads_gate.dart';
import 'analytics_service.dart';

/// Passes UMP's analytics decision ([AdsGate.analyticsAllowed]) to
/// [analytics] whenever it is decided or changes. Until the gate has decided,
/// nothing is passed: the analytics service keeps early calls until then
/// (see analytics_collection.dart). Returns a function that disconnects.
void Function() linkAnalyticsToAdsGate(
  AdsGate gate,
  AnalyticsService analytics,
) {
  bool? last;
  void push() {
    if (!gate.analyticsDecided) return;
    final allowed = gate.analyticsAllowed;
    if (allowed == last) return;
    last = allowed;
    analytics.setConsentAllowed(allowed);
  }

  gate.addListener(push);
  push();
  return () => gate.removeListener(push);
}
