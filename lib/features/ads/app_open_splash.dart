import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// Launcher icon background (pubspec `adaptive_icon_background`).
const Color kAppOpenSplashColor = Color(0xFF2E7D32);

/// Cold-start splash (at most [kAppOpenSplashMax]); the app open ad is
/// shown only over it. Opaque and absorbs input, so nothing underneath can
/// be used and then covered by the ad.
class AppOpenSplash extends StatelessWidget {
  const AppOpenSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      label: l10n.coreAppName,
      child: AbsorbPointer(
        // Above the Navigator (no Scaffold): Material gives the background
        // and a text style.
        child: Material(
          key: const ValueKey('app-open-splash'),
          color: kAppOpenSplashColor,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.straighten, size: 64, color: Colors.white),
                const SizedBox(height: 16),
                Text(
                  l10n.coreAppName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 24),
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
