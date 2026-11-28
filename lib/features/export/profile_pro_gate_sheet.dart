import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../analytics/analytics_events.dart';
import '../analytics/analytics_providers.dart';

/// What a free user picked in [ProfileProGateSheet].
enum ProfileGateChoice { pro, ad }

/// Free users' choice for the profile PDF: Pro, or (when a rewarded unit
/// exists for this build) one export for watching an ad. Logs
/// `rewarded_ad_offer` when the ad option is shown.
class ProfileProGateSheet extends ConsumerStatefulWidget {
  final bool offerAd;

  const ProfileProGateSheet({super.key, required this.offerAd});

  @override
  ConsumerState<ProfileProGateSheet> createState() =>
      ProfileProGateSheetState();
}

class ProfileProGateSheetState extends ConsumerState<ProfileProGateSheet> {
  @override
  void initState() {
    super.initState();
    if (widget.offerAd) {
      ref.read(analyticsServiceProvider).logEvent(
        AnalyticsEvents.rewardedAdOffer,
        {AnalyticsParams.feature: AnalyticsValues.profilePdf},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.workspace_premium, color: colors.orange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.exportProfileProTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              widget.offerAd
                  ? l10n.exportProfileProBody
                  : l10n.exportProfileProBodyNoAd,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colors.subtext),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('profile-gate-pro'),
              onPressed: () => Navigator.pop(context, ProfileGateChoice.pro),
              icon: const Icon(Icons.workspace_premium),
              label: Text(l10n.exportProfileGetPro),
            ),
            if (widget.offerAd) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('profile-gate-ad'),
                onPressed: () => Navigator.pop(context, ProfileGateChoice.ad),
                icon: const Icon(Icons.ondemand_video),
                label: Text(l10n.exportProfileWatchAd),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
