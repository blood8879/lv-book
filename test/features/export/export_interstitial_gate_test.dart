import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/ads/ad_settings_repository.dart';
import 'package:lv_book/features/export/export_screen.dart';

/// The export interstitial is requested only once ad consent (UMP) / the
/// SDK is ready (cross-check S2).
void main() {
  test('not ready: no request, the daily cap is not even read', () async {
    final settings = _Settings(capAllows: true);
    expect(
      await mayRequestExportInterstitial(
        adsSupported: true,
        adsReady: false,
        settings: settings,
      ),
      isFalse,
    );
    expect(settings.capReads, 0);
  });

  test('ready: follows the daily cap', () async {
    expect(
      await mayRequestExportInterstitial(
        adsSupported: true,
        adsReady: true,
        settings: _Settings(capAllows: true),
      ),
      isTrue,
    );
    expect(
      await mayRequestExportInterstitial(
        adsSupported: true,
        adsReady: true,
        settings: _Settings(capAllows: false),
      ),
      isFalse,
    );
  });

  test('no ads on this platform: no request', () async {
    expect(
      await mayRequestExportInterstitial(
        adsSupported: false,
        adsReady: true,
        settings: _Settings(capAllows: true),
      ),
      isFalse,
    );
  });

  group('show (cross-check: ready re-checked before show)', () {
    Future<(bool, int, int)> show({
      required bool ready,
      required bool cap,
    }) async {
      var shows = 0;
      var disposals = 0;
      final shown = await showExportInterstitialIfAllowed(
        adsReady: () => ready,
        settings: _Settings(capAllows: cap),
        show: () async => shows++,
        dispose: () async => disposals++,
      );
      return (shown, shows, disposals);
    }

    test('ads no longer allowed since the load: disposed, not shown', () async {
      expect(await show(ready: false, cap: true), (false, 0, 1));
    });

    test('allowed and within the cap: shown', () async {
      expect(await show(ready: true, cap: true), (true, 1, 0));
    });

    test('cap reached: disposed', () async {
      expect(await show(ready: true, cap: false), (false, 0, 1));
    });
  });
}

class _Settings extends AdSettingsRepository {
  final bool capAllows;
  int capReads = 0;

  @override
  Future<void> recordInterstitialShown({DateTime? now}) async {}

  _Settings({required this.capAllows});

  @override
  Future<bool> canShowInterstitial({DateTime? now}) async {
    capReads++;
    return capAllows;
  }
}
