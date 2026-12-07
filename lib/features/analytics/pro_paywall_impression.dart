import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'analytics_events.dart';
import 'analytics_providers.dart';

/// Logs `pro_paywall_view` once, the first time [visible] is true (the Pro
/// entitlement is known to be absent), then just shows [child].
///
/// With a [gate] it logs `pro_paywall_open` (`gate` = [gate]) instead: the
/// Pro purchase screen was opened from that locked feature's button, whose
/// promo already logged its own `pro_paywall_view`.
class ProPaywallImpression extends ConsumerStatefulWidget {
  /// An `AnalyticsValues.source*` value.
  final String source;

  /// The locked feature (an `AnalyticsValues.source*` value) whose "Get Pro"
  /// button opened this paywall, or null.
  final String? gate;
  final bool visible;
  final Widget child;

  const ProPaywallImpression({
    super.key,
    required this.source,
    this.gate,
    required this.visible,
    required this.child,
  });

  @override
  ConsumerState<ProPaywallImpression> createState() =>
      _ProPaywallImpressionState();
}

class _ProPaywallImpressionState extends ConsumerState<ProPaywallImpression> {
  bool _logged = false;

  @override
  void initState() {
    super.initState();
    _maybeLog();
  }

  @override
  void didUpdateWidget(ProPaywallImpression oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeLog();
  }

  void _maybeLog() {
    if (_logged || !widget.visible) return;
    _logged = true;
    final gate = widget.gate;
    ref
        .read(analyticsServiceProvider)
        .logEvent(
          gate == null
              ? AnalyticsEvents.proPaywallView
              : AnalyticsEvents.proPaywallOpen,
          gate == null
              ? {AnalyticsParams.source: widget.source}
              : {AnalyticsParams.gate: gate},
        );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
