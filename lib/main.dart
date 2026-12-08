import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'features/ads/ad_manager.dart';
import 'features/ads/ad_consent.dart';
import 'features/ads/ads_gate.dart';
import 'features/ads/app_open_startup.dart';
import 'features/analytics/analytics_consent_link.dart';
import 'features/analytics/analytics_providers.dart';
import 'features/analytics/firebase_analytics_service.dart';
import 'features/backup/auto_backup_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars on every Android version (it
  // is only the default from Android 15 / targetSdk 35). Screens keep their
  // content clear of the bars through MediaQuery padding (SafeArea/Scaffold).
  // MainActivity does the same natively for the launch frames and API < 29.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  // Not awaited: Firebase initializes in the background and events wait for
  // it (and for the usage-statistics preference) inside the service. Android
  // only; elsewhere, or if it fails, analytics is a no-op.
  final analytics = AnalyticsBootstrap.start();
  // Cold start: a short splash with the app open ad over it, only when an ad
  // is allowed (AppOpenAdPolicy). A few local reads, bounded; no ad request.
  // Ads: nothing is initialized or requested until UMP consent allows it
  // (AdsGate, started right after runApp). The app open decision only reads
  // local policy state.
  final adsGate = AdManager.supportsMobileAds
      ? AdsGate(consent: UmpAdConsent())
      : AdsGate.disabled();
  final appOpen = await AppOpenStartup.decide(
    analytics: analytics,
    adsGate: adsGate,
  );
  runApp(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(analytics),
        adsGateProvider.overrideWith((ref) => adsGate),
      ],
      child: LvBookApp(appOpenStartup: appOpen),
    ),
  );
  // Usage statistics follow UMP too (EEA / UK / CH only with consent).
  linkAnalyticsToAdsGate(adsGate, analytics);
  unawaited(adsGate.start());
  _runAutoBackup();
}

/// Fire-and-forget daily snapshot; must never block or crash startup.
Future<void> _runAutoBackup() async {
  try {
    await AutoBackupService().runIfDue();
  } catch (_) {
    // Auto backup is a best-effort safety net.
  }
}
