import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../l10n/l10n.dart';
import '../fieldbook/domain/fieldbook.dart';
import '../fieldbook/domain/measurement.dart';
import '../fieldbook/domain/misclosure.dart';
import '../fieldbook/domain/misclosure_adjustment.dart';
import 'pdf_template.dart';
import 'csv_exporter.dart';
import 'xlsx_exporter.dart';
import '../ads/ad_manager.dart';
import '../ads/ad_providers.dart';
import '../ads/ad_settings_repository.dart';
import '../ads/ads_gate.dart';
import '../ads/rewarded_unlock.dart';
import '../analytics/analytics_events.dart';
import '../analytics/analytics_providers.dart';
import '../pro/pro_pdf_settings.dart';
import '../pro/pro_providers.dart';
import '../project/data/project_providers.dart';
import '../review/review_providers.dart';
import '../settings/misclosure_tolerance_repository.dart';
import '../settings/settings_screen.dart';
import 'export_file_namer.dart';
import 'export_history_repository.dart';
import 'profile_data.dart';
import 'profile_pdf.dart';
import 'profile_pro_gate_sheet.dart';

/// Whether the export screen may request its interstitial now: ads exist
/// on this platform, ad consent (UMP) / the SDK is ready ([adsReady]) and
/// the daily cap allows one. Nothing is requested otherwise.
@visibleForTesting
Future<bool> mayRequestExportInterstitial({
  required bool adsSupported,
  required bool adsReady,
  required AdSettingsRepository settings,
}) async {
  if (!adsSupported || !adsReady) return false;
  return settings.canShowInterstitial();
}

/// Shows the loaded export interstitial only if ads are still allowed
/// ([adsReady]: consent / SDK state may have changed since it was loaded)
/// and the daily cap allows it; otherwise disposes it. Returns whether it
/// was shown.
@visibleForTesting
Future<bool> showExportInterstitialIfAllowed({
  required bool Function() adsReady,
  required AdSettingsRepository settings,
  required Future<void> Function() show,
  required Future<void> Function() dispose,
}) async {
  if (!adsReady() || !await settings.canShowInterstitial()) {
    await dispose();
    return false;
  }
  await settings.recordInterstitialShown();
  await show();
  return true;
}

class ExportScreen extends ConsumerStatefulWidget {
  final FieldBook fieldBook;
  final List<Measurement> measurements;
  final String bmName;
  final double startElevation;

  /// Name of the closing BM when the book closes on another BM.
  final String? closingBmName;

  const ExportScreen({
    super.key,
    required this.fieldBook,
    required this.measurements,
    required this.bmName,
    required this.startElevation,
    this.closingBmName,
  });

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  InterstitialAd? _interstitialAd;
  ProPdfSettings? _proPdfSettings;
  String _projectName = '';

  /// Credit from an earned rewarded ad: exactly one profile PDF export. It
  /// is given back when building the file fails, so a retry needs no
  /// second ad; it is gone when the screen closes.
  final _profileUnlock = OneTimeUnlock();
  bool _profileBusy = false;

  @override
  void initState() {
    super.initState();
    _loadInterstitialAd();
    _loadProPdfSettings();
    _loadProjectName();
  }

  Future<void> _loadInterstitialAd() async {
    final allowed = await mayRequestExportInterstitial(
      adsSupported: AdManager.supportsMobileAds,
      adsReady: ref.read(adsReadyProvider),
      settings: ref.read(adSettingsRepositoryProvider),
    );
    if (!allowed) return;

    InterstitialAd.load(
      adUnitId: AdManager.interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          _interstitialAd?.dispose();
          _interstitialAd = ad;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) => ad.dispose(),
            onAdFailedToShowFullScreenContent: (ad, error) => ad.dispose(),
          );
        },
        onAdFailedToLoad: (error) {},
      ),
    );
  }

  Future<void> _loadProPdfSettings() async {
    // PDF/CSV 문서 설정은 무료 사용자에게도 적용됩니다. (무료는 내보내기 시
    // 광고가 노출되며, 이 광고가 수익 모델을 유지합니다.)
    final settings = await ref
        .read(proSettingsRepositoryProvider)
        .getPdfSettings();
    if (mounted) {
      setState(() => _proPdfSettings = settings);
    }
  }

  Future<void> _loadProjectName() async {
    final project = await ref
        .read(projectRepositoryProvider)
        .getById(widget.fieldBook.projectId);
    if (mounted) {
      setState(() => _projectName = project?.name ?? '');
    }
  }

  Future<void> _showInterstitialAd() async {
    final ad = _interstitialAd;
    if (ad == null) return;
    _interstitialAd = null;
    await showExportInterstitialIfAllowed(
      adsReady: () => ref.read(adsReadyProvider),
      settings: ref.read(adSettingsRepositoryProvider),
      show: ad.show,
      dispose: ad.dispose,
    );
  }

  /// Review first, then the interstitial (see
  /// [ReviewPromptCoordinator.handleShareResult]). When a review is requested
  /// the interstitial is skipped for this share and stays loaded for the next.
  /// A dismissed share sheet neither counts as an export nor triggers a review,
  /// but the interstitial behaves as before.
  Future<void> _afterShare(ShareResult result) async {
    // Read before awaiting: the screen may be closed while the ad is shown.
    final coordinator = ref.read(reviewPromptCoordinatorProvider);
    await coordinator.handleShareResult(
      dismissed: result.status == ShareResultStatus.dismissed,
      showInterstitial: _showInterstitialAd,
    );
  }

  /// Whether the exported file printed the distributed misclosure.
  bool _adjusted(MisclosureTolerance tolerance) => exportsAdjustment(
    widget.fieldBook,
    widget.measurements,
    startElevation: widget.startElevation,
    tolerance: tolerance,
  );

  /// `export_success` once the share sheet returned (with how it closed and
  /// whether the file was [adjusted]); `export_failed` when building or
  /// sharing the file threw.
  void _logExport(String format, {ShareResult? result, bool adjusted = false}) {
    ref.read(analyticsServiceProvider).logEvent(
      result == null
          ? AnalyticsEvents.exportFailed
          : AnalyticsEvents.exportSuccess,
      {
        AnalyticsParams.format: format,
        AnalyticsParams.bulk: false,
        if (result != null) AnalyticsParams.adjusted: adjusted,
        if (result != null)
          AnalyticsParams.shareStatus: switch (result.status) {
            ShareResultStatus.success => AnalyticsValues.shared,
            ShareResultStatus.dismissed => AnalyticsValues.dismissed,
            ShareResultStatus.unavailable => AnalyticsValues.unavailable,
          },
      },
    );
  }

  @override
  void dispose() {
    _interstitialAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tolerance =
        ref.watch(misclosureToleranceProvider).valueOrNull ??
        MisclosureTolerance.defaults;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.exportScreenTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: l10n.exportSharePdfTooltip,
            onPressed: () => _sharePdf(context),
          ),
          IconButton(
            icon: const Icon(Icons.table_chart),
            tooltip: l10n.exportShareCsvTooltip,
            onPressed: () => _shareCsv(context),
          ),
          IconButton(
            key: const ValueKey('export-share-xlsx'),
            icon: const Icon(Icons.grid_on),
            tooltip: l10n.exportShareXlsxTooltip,
            onPressed: () => _shareXlsx(context),
          ),
          IconButton(
            key: const ValueKey('export-share-profile'),
            icon: const Icon(Icons.area_chart),
            tooltip: l10n.exportProfilePdfTooltip,
            onPressed: _profileBusy ? null : () => _onProfilePdf(context),
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) => PdfExporter.generateFieldBookPdf(
          fieldBook: widget.fieldBook,
          measurements: widget.measurements,
          bmName: widget.bmName,
          startElevation: widget.startElevation,
          closingBmName: widget.closingBmName,
          tolerance: tolerance,
          proSettings: _proPdfSettings,
          l10n: l10n,
        ),
        scrollViewDecoration: BoxDecoration(color: context.appColors.soft),
        canChangeOrientation: false,
        canChangePageFormat: false,
        // 공유/인쇄는 AppBar의 공유 흐름(내보내기 이력·광고)으로만 제공합니다.
        allowPrinting: false,
        allowSharing: false,
      ),
    );
  }

  Future<void> _sharePdf(BuildContext context) async {
    final l10n = context.l10n;
    var shared = false;
    try {
      final tolerance = await ref.read(misclosureToleranceProvider.future);
      final pdfBytes = await PdfExporter.generateFieldBookPdf(
        fieldBook: widget.fieldBook,
        measurements: widget.measurements,
        bmName: widget.bmName,
        startElevation: widget.startElevation,
        closingBmName: widget.closingBmName,
        tolerance: tolerance,
        proSettings: _proPdfSettings,
        l10n: l10n,
      );
      final dir = await getTemporaryDirectory();
      final fileName = ExportFileNamer().next(
        fieldBook: widget.fieldBook,
        extension: 'pdf',
        projectName: _projectName,
        proSettings: _proPdfSettings,
      );
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(pdfBytes);
      final shareResult = await Share.shareXFiles([XFile(file.path)]);
      shared = true;
      _logExport(
        AnalyticsValues.pdf,
        result: shareResult,
        adjusted: _adjusted(tolerance),
      );
      await ExportHistoryRepository().record(
        ExportHistoryRecord(
          fileName: file.path.split('/').last,
          fieldBookTitle: widget.fieldBook.title,
          format: 'pdf',
          exportedAt: DateTime.now(),
        ),
      );
      await _afterShare(shareResult);
    } catch (e) {
      // Already counted as exported when only the history / ad step failed.
      if (!shared) _logExport(AnalyticsValues.pdf);
      if (context.mounted) {
        AppSnackbar.error(context, l10n.exportPdfError('$e'));
      }
    }
  }

  Future<void> _shareCsv(BuildContext context) async {
    final l10n = context.l10n;
    var shared = false;
    try {
      final tolerance = await ref.read(misclosureToleranceProvider.future);
      final csvString = CsvExporter.generateFieldBookCsv(
        fieldBook: widget.fieldBook,
        measurements: widget.measurements,
        bmName: widget.bmName,
        startElevation: widget.startElevation,
        closingBmName: widget.closingBmName,
        tolerance: tolerance,
        proSettings: _proPdfSettings,
        l10n: l10n,
      );
      final dir = await getTemporaryDirectory();
      final fileName = ExportFileNamer().next(
        fieldBook: widget.fieldBook,
        extension: 'csv',
        projectName: _projectName,
        proSettings: _proPdfSettings,
      );
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(CsvExporter.withBom(csvString));
      final shareResult = await Share.shareXFiles([XFile(file.path)]);
      shared = true;
      _logExport(
        AnalyticsValues.csv,
        result: shareResult,
        adjusted: _adjusted(tolerance),
      );
      await ExportHistoryRepository().record(
        ExportHistoryRecord(
          fileName: file.path.split('/').last,
          fieldBookTitle: widget.fieldBook.title,
          format: 'csv',
          exportedAt: DateTime.now(),
        ),
      );
      await _afterShare(shareResult);
    } catch (e) {
      // Already counted as exported when only the history / ad step failed.
      if (!shared) _logExport(AnalyticsValues.csv);
      if (context.mounted) {
        AppSnackbar.error(context, l10n.exportCsvError('$e'));
      }
    }
  }

  /// Native Excel workbook; same naming, share sheet, history and ad flow as
  /// the CSV.
  Future<void> _shareXlsx(BuildContext context) async {
    final l10n = context.l10n;
    var shared = false;
    try {
      final tolerance = await ref.read(misclosureToleranceProvider.future);
      final bytes = XlsxExporter.generateFieldBookXlsx(
        fieldBook: widget.fieldBook,
        measurements: widget.measurements,
        bmName: widget.bmName,
        startElevation: widget.startElevation,
        closingBmName: widget.closingBmName,
        projectName: _projectName,
        tolerance: tolerance,
        proSettings: _proPdfSettings,
        l10n: l10n,
      );
      final dir = await getTemporaryDirectory();
      final fileName = ExportFileNamer().next(
        fieldBook: widget.fieldBook,
        extension: 'xlsx',
        projectName: _projectName,
        proSettings: _proPdfSettings,
      );
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      final shareResult = await Share.shareXFiles([
        XFile(file.path, mimeType: XlsxExporter.mimeType),
      ]);
      shared = true;
      _logExport(
        AnalyticsValues.xlsx,
        result: shareResult,
        adjusted: _adjusted(tolerance),
      );
      await ExportHistoryRepository().record(
        ExportHistoryRecord(
          fileName: file.path.split('/').last,
          fieldBookTitle: widget.fieldBook.title,
          format: 'xlsx',
          exportedAt: DateTime.now(),
        ),
      );
      await _afterShare(shareResult);
    } catch (e) {
      // Already counted as exported when only the history / ad step failed.
      if (!shared) _logExport(AnalyticsValues.xlsx);
      if (context.mounted) {
        AppSnackbar.error(context, l10n.exportXlsxError('$e'));
      }
    }
  }

  // ── Longitudinal profile PDF (Pro; free users may watch a rewarded ad) ──

  /// Pro (or an unused ad credit) exports right away; a free user chooses
  /// between Pro and watching an ad. Nothing is offered when the book has
  /// fewer than two stations with an RL.
  Future<void> _onProfilePdf(BuildContext context) async {
    final l10n = context.l10n;
    final tolerance = await ref.read(misclosureToleranceProvider.future);
    final data = profileDataForFieldBook(
      widget.fieldBook,
      widget.measurements,
      startElevation: widget.startElevation,
      tolerance: tolerance,
    );
    if (!context.mounted) return;
    if (!data.canPlot) {
      AppSnackbar.error(context, l10n.exportProfileNoData);
      return;
    }
    final isPro = await ref.read(adsRemovedProvider.future);
    if (!context.mounted) return;
    if (isPro) {
      await _shareProfilePdf(context);
      return;
    }
    if (_profileUnlock.isAvailable) {
      await _shareProfileWithUnlock(context);
      return;
    }

    final loader = ref.read(rewardedAdLoaderProvider);
    final choice = await showModalBottomSheet<ProfileGateChoice>(
      context: context,
      showDragHandle: true,
      builder: (_) => ProfileProGateSheet(offerAd: loader != null),
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case ProfileGateChoice.pro:
        await _openProFromProfile(context);
      case ProfileGateChoice.ad:
        if (loader != null) await _watchAdForProfile(context, loader);
    }
  }

  /// The existing paywall (Settings' Pro panel); exports right away when
  /// the user comes back with Pro.
  Future<void> _openProFromProfile(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: AnalyticsScreens.settings),
        builder: (_) =>
            const SettingsScreen(paywallSource: AnalyticsValues.profilePdf),
      ),
    );
    if (!context.mounted) return;
    final isPro = await ref.read(adsRemovedProvider.future);
    if (isPro && context.mounted) await _shareProfilePdf(context);
  }

  Future<void> _watchAdForProfile(
    BuildContext context,
    RewardedAdLoader loader,
  ) async {
    final l10n = context.l10n;
    setState(() => _profileBusy = true);
    try {
      final flow = RewardedUnlockFlow(
        loader: loader,
        analytics: ref.read(analyticsServiceProvider),
        feature: AnalyticsValues.profilePdf,
      );
      final navigator = Navigator.of(context, rootNavigator: true);
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _AdLoadingDialog(message: l10n.exportProfileAdLoading),
      );
      final loaded = await flow.load();
      navigator.pop();
      final ad = loaded.ad;
      final failure = ad == null ? loaded.failure : await flow.show(ad);
      if (!context.mounted) return;
      if (failure == null) {
        _profileUnlock.grant();
        await _shareProfileWithUnlock(context);
      } else if (failure == RewardedFailure.notEarned) {
        AppSnackbar.error(context, l10n.exportProfileAdNotEarned);
      } else {
        final seePro = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.exportProfileAdFailedTitle),
            content: Text(l10n.exportProfileAdFailedBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.coreClose),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.exportProfileGetPro),
              ),
            ],
          ),
        );
        if (seePro == true && context.mounted) {
          await _openProFromProfile(context);
        }
      }
    } finally {
      if (mounted) setState(() => _profileBusy = false);
    }
  }

  /// Spends the ad credit on one export; gives it back if the file could
  /// not be built or shared.
  Future<void> _shareProfileWithUnlock(BuildContext context) async {
    if (!_profileUnlock.consume()) return;
    final shared = await _shareProfilePdf(context);
    if (!shared) _profileUnlock.grant();
  }

  /// Builds and shares the profile PDF; true once the share sheet returned.
  /// No interstitial follows: Pro users see none, and a free user has just
  /// watched a rewarded ad for this export.
  Future<bool> _shareProfilePdf(BuildContext context) async {
    final l10n = context.l10n;
    var shared = false;
    try {
      final tolerance = await ref.read(misclosureToleranceProvider.future);
      final bytes = await ProfilePdfExporter.generate(
        fieldBook: widget.fieldBook,
        measurements: widget.measurements,
        bmName: widget.bmName,
        startElevation: widget.startElevation,
        closingBmName: widget.closingBmName,
        projectName: _projectName,
        tolerance: tolerance,
        proSettings: _proPdfSettings,
        l10n: l10n,
      );
      final dir = await getTemporaryDirectory();
      final fileName = ExportFileNamer()
          .next(
            fieldBook: widget.fieldBook,
            extension: 'pdf',
            projectName: _projectName,
            proSettings: _proPdfSettings,
          )
          .replaceFirst(RegExp(r'\.pdf$'), '_profile.pdf');
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      final shareResult = await Share.shareXFiles([XFile(file.path)]);
      shared = true;
      _logExport(
        AnalyticsValues.profilePdf,
        result: shareResult,
        adjusted: _adjusted(tolerance),
      );
      await ExportHistoryRepository().record(
        ExportHistoryRecord(
          fileName: file.path.split('/').last,
          fieldBookTitle: widget.fieldBook.title,
          format: 'pdf',
          exportedAt: DateTime.now(),
        ),
      );
      await ref
          .read(reviewPromptCoordinatorProvider)
          .handleShareResult(
            dismissed: shareResult.status == ShareResultStatus.dismissed,
            showInterstitial: () async {},
          );
    } catch (e) {
      // Already counted as exported when only the history step failed.
      if (!shared) _logExport(AnalyticsValues.profilePdf);
      if (context.mounted) {
        AppSnackbar.error(context, l10n.exportProfileError('$e'));
      }
    }
    return shared;
  }
}

class _AdLoadingDialog extends StatelessWidget {
  final String message;

  const _AdLoadingDialog({required this.message});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}
