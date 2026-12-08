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
}

class _Settings extends AdSettingsRepository {
  final bool capAllows;
  int capReads = 0;

  _Settings({required this.capAllows});

  @override
  Future<bool> canShowInterstitial({DateTime? now}) async {
    capReads++;
    return capAllows;
  }
}
