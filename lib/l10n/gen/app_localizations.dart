import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_ko.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('ko'),
  ];

  /// Small label above the native ad card.
  ///
  /// In en, this message translates to:
  /// **'Ad'**
  String get adsNativeAdLabel;

  /// Fixed ad policy rule; translate faithfully.
  ///
  /// In en, this message translates to:
  /// **'An adaptive banner that fits the screen width is shown at the bottom.'**
  String get adsPolicyBannerSubtitle;

  /// No description provided for @adsPolicyBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Banner ads'**
  String get adsPolicyBannerTitle;

  /// Fixed ad policy rule; translate faithfully.
  ///
  /// In en, this message translates to:
  /// **'Shown only after sharing completes, at most 3 times a day and at least 10 minutes apart.'**
  String get adsPolicyExportSubtitle;

  /// No description provided for @adsPolicyExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export ads'**
  String get adsPolicyExportTitle;

  /// No description provided for @adsPolicySection.
  ///
  /// In en, this message translates to:
  /// **'Ad policy'**
  String get adsPolicySection;

  /// No description provided for @backupErrorBenchmarkCorrupted.
  ///
  /// In en, this message translates to:
  /// **'BM data is corrupted.'**
  String get backupErrorBenchmarkCorrupted;

  /// No description provided for @backupErrorCorrupted.
  ///
  /// In en, this message translates to:
  /// **'The backup data is corrupted.'**
  String get backupErrorCorrupted;

  /// No description provided for @backupErrorFieldBookCorrupted.
  ///
  /// In en, this message translates to:
  /// **'Level book data is corrupted.'**
  String get backupErrorFieldBookCorrupted;

  /// No description provided for @backupErrorInvalidFormat.
  ///
  /// In en, this message translates to:
  /// **'The backup file format is invalid.'**
  String get backupErrorInvalidFormat;

  /// No description provided for @backupErrorMeasurementCorrupted.
  ///
  /// In en, this message translates to:
  /// **'Station data is corrupted.'**
  String get backupErrorMeasurementCorrupted;

  /// No description provided for @backupErrorPhotoCorrupted.
  ///
  /// In en, this message translates to:
  /// **'Photo backup data is corrupted.'**
  String get backupErrorPhotoCorrupted;

  /// No description provided for @backupErrorProjectNotFound.
  ///
  /// In en, this message translates to:
  /// **'Project not found.'**
  String get backupErrorProjectNotFound;

  /// No description provided for @backupErrorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This backup file isn\'t supported.'**
  String get backupErrorUnsupported;

  /// GPS accuracy, 1 decimal, formatted by caller.
  ///
  /// In en, this message translates to:
  /// **'Accuracy {accuracy} m'**
  String benchmarkAccuracy(String accuracy);

  /// No description provided for @benchmarkAddDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Add BM'**
  String get benchmarkAddDialogTitle;

  /// No description provided for @benchmarkCopyCoordinateButton.
  ///
  /// In en, this message translates to:
  /// **'Copy coordinates'**
  String get benchmarkCopyCoordinateButton;

  /// Clipboard text; 6 decimals formatted by caller.
  ///
  /// In en, this message translates to:
  /// **'Lat {latitude}, Lon {longitude}'**
  String benchmarkCopyCoordinateText(String latitude, String longitude);

  /// No description provided for @benchmarkDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\" (elevation: {elevation})?'**
  String benchmarkDeleteConfirm(String name, String elevation);

  /// No description provided for @benchmarkDeleteDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete BM'**
  String get benchmarkDeleteDialogTitle;

  /// No description provided for @benchmarkDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get benchmarkDescriptionLabel;

  /// No description provided for @benchmarkEditDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit BM'**
  String get benchmarkEditDialogTitle;

  /// No description provided for @benchmarkElevationHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 100.000'**
  String get benchmarkElevationHint;

  /// BM form error. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Enter the elevation as a number ({unit})'**
  String benchmarkElevationInvalidError(String unit);

  /// BM form label. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Elevation ({unit}) *'**
  String benchmarkElevationLabel(String unit);

  /// BM list line. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Elevation {elevation} {unit}'**
  String benchmarkElevationLine(String elevation, String unit);

  /// No description provided for @benchmarkEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add a BM/TBM as your elevation reference with the + button,\nthen load it as the start RL when writing a level book.'**
  String get benchmarkEmptyMessage;

  /// No description provided for @benchmarkEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a BM (benchmark)'**
  String get benchmarkEmptyTitle;

  /// No description provided for @benchmarkKindLabel.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get benchmarkKindLabel;

  /// kind is BM or TBM.
  ///
  /// In en, this message translates to:
  /// **'Type: {kind}'**
  String benchmarkKindLine(String kind);

  /// No description provided for @benchmarkLocationHintLabel.
  ///
  /// In en, this message translates to:
  /// **'Location hint'**
  String get benchmarkLocationHintLabel;

  /// No description provided for @benchmarkLocationLine.
  ///
  /// In en, this message translates to:
  /// **'Location: {hint}'**
  String benchmarkLocationLine(String hint);

  /// No description provided for @benchmarkLocationPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Location permission was denied.'**
  String get benchmarkLocationPermissionDenied;

  /// Location permission notice (design rule: keep exact Korean).
  ///
  /// In en, this message translates to:
  /// **'Location permission was permanently denied. Allow it in the app settings.'**
  String get benchmarkLocationPermissionDeniedForever;

  /// No description provided for @benchmarkLocationServiceOff.
  ///
  /// In en, this message translates to:
  /// **'Location services are turned off on this device.'**
  String get benchmarkLocationServiceOff;

  /// No description provided for @benchmarkMapOpenError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open a map app. Copy the coordinates instead.'**
  String get benchmarkMapOpenError;

  /// No description provided for @benchmarkNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. BM.1'**
  String get benchmarkNameHint;

  /// No description provided for @benchmarkNameLabel.
  ///
  /// In en, this message translates to:
  /// **'BM name *'**
  String get benchmarkNameLabel;

  /// No description provided for @benchmarkNameRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Enter a BM name'**
  String get benchmarkNameRequiredError;

  /// No description provided for @benchmarkNoSavedCoordinate.
  ///
  /// In en, this message translates to:
  /// **'No saved coordinates.'**
  String get benchmarkNoSavedCoordinate;

  /// No description provided for @benchmarkNoSavedPhoto.
  ///
  /// In en, this message translates to:
  /// **'No saved photo.'**
  String get benchmarkNoSavedPhoto;

  /// No description provided for @benchmarkOpenMapButton.
  ///
  /// In en, this message translates to:
  /// **'Open map'**
  String get benchmarkOpenMapButton;

  /// No description provided for @benchmarkPhotoFileMissing.
  ///
  /// In en, this message translates to:
  /// **'Photo file not found.'**
  String get benchmarkPhotoFileMissing;

  /// No description provided for @benchmarkPhotoNeedsSavedBm.
  ///
  /// In en, this message translates to:
  /// **'Photos can only be added to a saved BM.'**
  String get benchmarkPhotoNeedsSavedBm;

  /// No description provided for @benchmarkPhotoSaveError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the photo.'**
  String get benchmarkPhotoSaveError;

  /// No description provided for @benchmarkPhotoSaved.
  ///
  /// In en, this message translates to:
  /// **'Photo saved'**
  String get benchmarkPhotoSaved;

  /// No description provided for @benchmarkPickPhotoButton.
  ///
  /// In en, this message translates to:
  /// **'Choose photo'**
  String get benchmarkPickPhotoButton;

  /// BM location panel button (free users) that opens the Pro purchase screen (one-time purchase).
  ///
  /// In en, this message translates to:
  /// **'Get Pro'**
  String get benchmarkProGetButton;

  /// No description provided for @benchmarkProLocationPromo.
  ///
  /// In en, this message translates to:
  /// **'With Pro you can save TBM/BM photos and coordinates.'**
  String get benchmarkProLocationPromo;

  /// No description provided for @benchmarkProLocationSaved.
  ///
  /// In en, this message translates to:
  /// **'Pro location info saved'**
  String get benchmarkProLocationSaved;

  /// No description provided for @benchmarkProLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Pro location record'**
  String get benchmarkProLocationTitle;

  /// Pro is a one-time purchase.
  ///
  /// In en, this message translates to:
  /// **'Available after buying Lv Book Pro.'**
  String get benchmarkProRequired;

  /// No description provided for @benchmarkProtectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Protection/check notes'**
  String get benchmarkProtectionLabel;

  /// No description provided for @benchmarkProtectionLine.
  ///
  /// In en, this message translates to:
  /// **'Protection: {note}'**
  String benchmarkProtectionLine(String note);

  /// BM re-check warning (design rule: keep exact Korean).
  ///
  /// In en, this message translates to:
  /// **'No last-checked date. Re-check required'**
  String get benchmarkRecheckNoVerifiedDate;

  /// BM re-check warning (design rule: keep exact Korean).
  ///
  /// In en, this message translates to:
  /// **'This BM is out of service. It can\'t be used as the start BM of a new level book.'**
  String get benchmarkRecheckOutOfService;

  /// BM re-check warning (design rule: keep exact Korean).
  ///
  /// In en, this message translates to:
  /// **'This BM is possibly damaged. Re-check it on site before use.'**
  String get benchmarkRecheckPossiblyDamaged;

  /// BM re-check warning (design rule: keep exact Korean).
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day since the last check. Re-check required} other{{days} days since the last check. Re-check required}}'**
  String benchmarkRecheckStale(int days);

  /// No description provided for @benchmarkRemovePhotoButton.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get benchmarkRemovePhotoButton;

  /// No description provided for @benchmarkSaveCurrentCoordinate.
  ///
  /// In en, this message translates to:
  /// **'Save current coordinates'**
  String get benchmarkSaveCurrentCoordinate;

  /// No description provided for @benchmarkSavingCoordinate.
  ///
  /// In en, this message translates to:
  /// **'Saving coordinates'**
  String get benchmarkSavingCoordinate;

  /// No description provided for @benchmarkStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get benchmarkStatusLabel;

  /// BM status (enum stopped).
  ///
  /// In en, this message translates to:
  /// **'Out of service'**
  String get benchmarkStatusOutOfService;

  /// BM status (enum damagedSuspected).
  ///
  /// In en, this message translates to:
  /// **'Possibly damaged'**
  String get benchmarkStatusPossiblyDamaged;

  /// BM status (enum available).
  ///
  /// In en, this message translates to:
  /// **'Usable'**
  String get benchmarkStatusUsable;

  /// No description provided for @benchmarkTakePhotoButton.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get benchmarkTakePhotoButton;

  /// No description provided for @coreAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get coreAdd;

  /// App name (MaterialApp title, app bar). Korean: 레벨야장.
  ///
  /// In en, this message translates to:
  /// **'Lv Book'**
  String get coreAppName;

  /// Name of the one-time Pro purchase. Never call it a subscription.
  ///
  /// In en, this message translates to:
  /// **'Lv Book Pro'**
  String get coreAppProName;

  /// No description provided for @coreCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get coreCancel;

  /// No description provided for @coreClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get coreClose;

  /// Generic confirm/acknowledge button (Korean 확인).
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get coreConfirm;

  /// No description provided for @coreDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get coreDelete;

  /// Generic edit button (Korean 수정).
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get coreEdit;

  /// Generic error with technical detail appended.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String coreErrorWithDetail(String error);

  /// Shown when a picked CSV/JSON file is not valid UTF-8.
  ///
  /// In en, this message translates to:
  /// **'Only UTF-8 files are supported. In Excel, save the file again as \"CSV UTF-8 (Comma delimited)\".'**
  String get coreFileNotUtf8;

  /// Misclosure judgement: exceeds tolerance (Korean 확인 필요). A warning, never 'Fail'/'Rejected'.
  ///
  /// In en, this message translates to:
  /// **'Check required'**
  String get coreJudgementCheckRequired;

  /// Short form of the within-tolerance judgement for tight cells/pills (Korean 적합).
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get coreJudgementOk;

  /// Misclosure judgement: within tolerance (Korean 적합). Long form.
  ///
  /// In en, this message translates to:
  /// **'Within tolerance'**
  String get coreJudgementWithinTolerance;

  /// No description provided for @coreProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get coreProcessing;

  /// No description provided for @coreRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get coreRetry;

  /// No description provided for @coreSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get coreSave;

  /// No description provided for @coreSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get coreSaved;

  /// Number of selected items.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None selected} =1{1 selected} other{{count} selected}}'**
  String coreSelectedCount(int count);

  /// Distribution note under the table. misclosure: signed value with unit, e.g. '+4 mm' or '-0.013 ft'.
  ///
  /// In en, this message translates to:
  /// **'Misclosure {misclosure} distributed equally over {setups, plural, =1{1 setup} other{{setups} setups}}'**
  String exportAdjustmentNote(String misclosure, int setups);

  /// App bar action: deselect all.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get exportBulkDeselectAll;

  /// No description provided for @exportBulkError.
  ///
  /// In en, this message translates to:
  /// **'Bulk export didn\'t complete: {error}'**
  String exportBulkError(String error);

  /// Bulk export format segment: PDF and CSV.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get exportBulkFormatBoth;

  /// Bulk export format segment: Excel (.xlsx) workbooks.
  ///
  /// In en, this message translates to:
  /// **'Excel'**
  String get exportBulkFormatXlsx;

  /// No description provided for @exportBulkManifestSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Lists the selected level books, generated files and station counts.'**
  String get exportBulkManifestSubtitle;

  /// No description provided for @exportBulkManifestTitle.
  ///
  /// In en, this message translates to:
  /// **'Include submission package manifest'**
  String get exportBulkManifestTitle;

  /// No description provided for @exportBulkNothingToExport.
  ///
  /// In en, this message translates to:
  /// **'No selected level book has data to export'**
  String get exportBulkNothingToExport;

  /// Bulk export lock banner button that opens the Pro purchase screen (one-time purchase).
  ///
  /// In en, this message translates to:
  /// **'Get Pro'**
  String get exportBulkProGetButton;

  /// No description provided for @exportBulkProOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Share several level books as PDF/CSV/Excel at once.'**
  String get exportBulkProOnlyBody;

  /// No description provided for @exportBulkProOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Pro feature'**
  String get exportBulkProOnlyTitle;

  /// Shown when a non-Pro user tries bulk export.
  ///
  /// In en, this message translates to:
  /// **'Available with Lv Book Pro (one-time purchase).'**
  String get exportBulkProRequired;

  /// App bar action: select all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get exportBulkSelectAll;

  /// No description provided for @exportBulkShareButton.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Share 1 level book} other{Share {count} level books}}'**
  String exportBulkShareButton(int count);

  /// No description provided for @exportBulkShared.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Shared 1 file} other{Shared {count} files}}'**
  String exportBulkShared(int count);

  /// No description provided for @exportBulkSummarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Puts each level book\'s BM, section, misclosure and result in one file.'**
  String get exportBulkSummarySubtitle;

  /// No description provided for @exportBulkSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Include check/submission summary CSV'**
  String get exportBulkSummaryTitle;

  /// Bulk export screen title.
  ///
  /// In en, this message translates to:
  /// **'Bulk export'**
  String get exportBulkTitle;

  /// Check box / CSV / Excel label before the distribution note.
  ///
  /// In en, this message translates to:
  /// **'Misclosure distribution'**
  String get exportCheckAdjustment;

  /// Allowed misclosure label, value like '±0.0050'.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get exportCheckAllowed;

  /// Allowed misclosure value when the K·√L rule has no route length.
  ///
  /// In en, this message translates to:
  /// **'n/a (enter the route length)'**
  String get exportCheckAllowedUnavailable;

  /// Arithmetic check: ΣBS − ΣFS.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get exportCheckDifference;

  /// Arithmetic check: final reduced level.
  ///
  /// In en, this message translates to:
  /// **'Final RL'**
  String get exportCheckFinalRl;

  /// Misclosure = Final RL - closing RL (4 decimals, signed).
  ///
  /// In en, this message translates to:
  /// **'Misclosure'**
  String get exportCheckMisclosure;

  /// Misclosure value when no closing BM/RL is set; only the arithmetic check is judged.
  ///
  /// In en, this message translates to:
  /// **'n/a (no closing RL)'**
  String get exportCheckMisclosureUnavailable;

  /// Arithmetic check judgement label. Never 'Pass/Fail'.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get exportCheckResult;

  /// Check box: ΣRise − ΣFall (equals ΣBS − ΣFS and Final − Start).
  ///
  /// In en, this message translates to:
  /// **'ΣRise − ΣFall'**
  String get exportCheckRiseFallDifference;

  /// Arithmetic check: Final RL − Start RL (equals ΣBS − ΣFS).
  ///
  /// In en, this message translates to:
  /// **'Final - Start'**
  String get exportCheckRlDifference;

  /// Arithmetic check: first reduced level.
  ///
  /// In en, this message translates to:
  /// **'Start RL'**
  String get exportCheckStartRl;

  /// Check box / CSV summary: sum of backsights. Must start with Σ (CsvImporter stops the table at a Σ row).
  ///
  /// In en, this message translates to:
  /// **'ΣBS'**
  String get exportCheckSumBs;

  /// Check box: sum of falls.
  ///
  /// In en, this message translates to:
  /// **'ΣFall'**
  String get exportCheckSumFall;

  /// Check box / CSV summary: sum of foresights. Must start with Σ.
  ///
  /// In en, this message translates to:
  /// **'ΣFS'**
  String get exportCheckSumFs;

  /// Check box: sum of rises.
  ///
  /// In en, this message translates to:
  /// **'ΣRise'**
  String get exportCheckSumRise;

  /// Title of the arithmetic check box.
  ///
  /// In en, this message translates to:
  /// **'Arithmetic check'**
  String get exportCheckTitle;

  /// PDF check box title when a closing RL is known.
  ///
  /// In en, this message translates to:
  /// **'Arithmetic check and misclosure'**
  String get exportCheckTitleWithClosure;

  /// Check box label before the formula, e.g. '±10 mm·√2.40 km = ±15.5 mm'.
  ///
  /// In en, this message translates to:
  /// **'Tolerance rule'**
  String get exportCheckToleranceRule;

  /// An arithmetic-check line in the PDF, e.g. 'ΣBS = 2.700'. Value is preformatted.
  ///
  /// In en, this message translates to:
  /// **'{label} = {value}'**
  String exportCheckValue(String label, String value);

  /// PDF header value when the run closes on the start BM.
  ///
  /// In en, this message translates to:
  /// **'{name} (loop)'**
  String exportClosingLoopName(String name);

  /// Measurement table column: RL + correction. Derived: CsvImporter recognises and ignores it.
  ///
  /// In en, this message translates to:
  /// **'Adjusted RL'**
  String get exportColumnAdjustedRl;

  /// Measurement table column: backsight.
  ///
  /// In en, this message translates to:
  /// **'BS'**
  String get exportColumnBs;

  /// Measurement table column: distributed misclosure correction (signed). Only for books distributing their misclosure. Derived: CsvImporter recognises and ignores it.
  ///
  /// In en, this message translates to:
  /// **'Correction'**
  String get exportColumnCorrection;

  /// Measurement table column: cut (+) / fill (−) = RL − design level.
  ///
  /// In en, this message translates to:
  /// **'Cut(+)/Fill(−)'**
  String get exportColumnCutFill;

  /// Measurement table column: design (planned) level. Only when the book shows design levels. CsvImporter matches it in both languages.
  ///
  /// In en, this message translates to:
  /// **'Design level'**
  String get exportColumnDesign;

  /// Table column of a rise-and-fall book.
  ///
  /// In en, this message translates to:
  /// **'Fall'**
  String get exportColumnFall;

  /// Measurement table column: foresight.
  ///
  /// In en, this message translates to:
  /// **'FS'**
  String get exportColumnFs;

  /// Measurement table column: height of instrument.
  ///
  /// In en, this message translates to:
  /// **'HI'**
  String get exportColumnHi;

  /// Table column: intermediate sight reading (English exports only).
  ///
  /// In en, this message translates to:
  /// **'IS'**
  String get exportColumnIs;

  /// Measurement table column: row number.
  ///
  /// In en, this message translates to:
  /// **'No.'**
  String get exportColumnNo;

  /// Measurement table column: remarks (TP marker).
  ///
  /// In en, this message translates to:
  /// **'Remarks'**
  String get exportColumnRemarks;

  /// Table column of a rise-and-fall book.
  ///
  /// In en, this message translates to:
  /// **'Rise'**
  String get exportColumnRise;

  /// Measurement table column: reduced level.
  ///
  /// In en, this message translates to:
  /// **'RL'**
  String get exportColumnRl;

  /// Measurement table column: station name.
  ///
  /// In en, this message translates to:
  /// **'Station'**
  String get exportColumnStation;

  /// Measurement table column after Cut/Fill: stakeout target staff reading = HI of the current setup − design level. Not read back by CsvImporter (derived).
  ///
  /// In en, this message translates to:
  /// **'Target reading'**
  String get exportColumnTarget;

  /// PDF header when Pro branding is on but no company name was entered.
  ///
  /// In en, this message translates to:
  /// **'Company name not set'**
  String get exportCompanyNotSet;

  /// No description provided for @exportCsvError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the CSV: {error}'**
  String exportCsvError(String error);

  /// PDF prefix of a cut value ('C 0.125').
  ///
  /// In en, this message translates to:
  /// **'C'**
  String get exportCutLetter;

  /// Title printed at the top of the exported PDF/CSV level book.
  ///
  /// In en, this message translates to:
  /// **'Differential leveling level book'**
  String get exportDocTitle;

  /// PDF title with the selected document template name.
  ///
  /// In en, this message translates to:
  /// **'Differential leveling level book · {template}'**
  String exportDocTitleWithTemplate(String template);

  /// Exported document field: author.
  ///
  /// In en, this message translates to:
  /// **'Prepared by'**
  String get exportFieldAuthor;

  /// Exported document field: starting benchmark elevation.
  ///
  /// In en, this message translates to:
  /// **'BM elevation'**
  String get exportFieldBmElevation;

  /// Exported document field.
  ///
  /// In en, this message translates to:
  /// **'Checker'**
  String get exportFieldChecker;

  /// Header/CSV metadata label: BM the run closes on.
  ///
  /// In en, this message translates to:
  /// **'Closing BM'**
  String get exportFieldClosingBm;

  /// Header/CSV metadata label: known RL the run closes on (3 decimals).
  ///
  /// In en, this message translates to:
  /// **'Closing RL'**
  String get exportFieldClosingRl;

  /// Exported document field: company name.
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get exportFieldCompany;

  /// Exported document field: survey date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get exportFieldDate;

  /// Exported document field.
  ///
  /// In en, this message translates to:
  /// **'Instrument'**
  String get exportFieldInstrument;

  /// Exported document field: job number.
  ///
  /// In en, this message translates to:
  /// **'Job no.'**
  String get exportFieldJobNumber;

  /// Exported document field: level book memo.
  ///
  /// In en, this message translates to:
  /// **'Memo'**
  String get exportFieldMemo;

  /// Excel header field: project name.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get exportFieldProject;

  /// Header/CSV metadata label: HI or rise and fall. CsvImporter accepts both languages.
  ///
  /// In en, this message translates to:
  /// **'Reduction method'**
  String get exportFieldReductionMethod;

  /// Exported document field.
  ///
  /// In en, this message translates to:
  /// **'Review date'**
  String get exportFieldReviewDate;

  /// Exported document field.
  ///
  /// In en, this message translates to:
  /// **'Review memo'**
  String get exportFieldReviewMemo;

  /// Exported document field.
  ///
  /// In en, this message translates to:
  /// **'Review status'**
  String get exportFieldReviewStatus;

  /// Header/CSV metadata: one-way route length L of the run (km for metres, mi for feet) used by the K·√L tolerance. CsvImporter matches it in every language.
  ///
  /// In en, this message translates to:
  /// **'Route length'**
  String get exportFieldRouteLength;

  /// Exported document field: work section.
  ///
  /// In en, this message translates to:
  /// **'Section'**
  String get exportFieldSection;

  /// Exported document field: starting benchmark.
  ///
  /// In en, this message translates to:
  /// **'Start BM'**
  String get exportFieldStartBm;

  /// Exported document field.
  ///
  /// In en, this message translates to:
  /// **'Surveyor'**
  String get exportFieldSurveyor;

  /// Exported document field: level book title.
  ///
  /// In en, this message translates to:
  /// **'Level book'**
  String get exportFieldTitle;

  /// Header/CSV metadata label for the length unit (m / ft).
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get exportFieldUnit;

  /// Exported document field.
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get exportFieldWeather;

  /// PDF prefix of a fill value ('F 0.040').
  ///
  /// In en, this message translates to:
  /// **'F'**
  String get exportFillLetter;

  /// CSV import warning.
  ///
  /// In en, this message translates to:
  /// **'The file has no date, so it was set to {date}.'**
  String exportImportDateMissing(String date);

  /// CSV import warning.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the date \"{value}\", so it was set to {date}.'**
  String exportImportDateUnrecognized(String value, String date);

  /// Title for an imported level book when the CSV has none.
  ///
  /// In en, this message translates to:
  /// **'Imported level book'**
  String get exportImportDefaultTitle;

  /// CSV/Excel import error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find the measurement table header.'**
  String get exportImportHeaderNotFound;

  /// CSV import error; row is the 1-based CSV line.
  ///
  /// In en, this message translates to:
  /// **'Row {row}: {column} is not a valid number.'**
  String exportImportInvalidNumber(int row, String column);

  /// CSV import warning when the file unit differs from the app unit.
  ///
  /// In en, this message translates to:
  /// **'The file is in {fileUnit} but the app is set to {appUnit}. Numbers were imported unchanged.'**
  String exportImportUnitMismatch(String fileUnit, String appUnit);

  /// CSV import error: not UTF-8.
  ///
  /// In en, this message translates to:
  /// **'Only UTF-8 CSV is supported. Some characters are garbled, so the file can\'t be imported. In Excel, save it again as \"CSV UTF-8 (Comma delimited)\".'**
  String get exportImportUtf8Only;

  /// Excel import error: old binary .xls or an encrypted workbook.
  ///
  /// In en, this message translates to:
  /// **'Old .xls files and password-protected workbooks can\'t be read. In Excel, save it as .xlsx (Excel Workbook) without a password.'**
  String get exportImportXlsxLegacy;

  /// Excel import error: the .xlsx is damaged or not a workbook.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read this Excel file. It may be damaged. Open it in Excel and save it again as .xlsx.'**
  String get exportImportXlsxUnreadable;

  /// Result when the K·√L tolerance cannot be computed (no route length). Never a pass/fail word.
  ///
  /// In en, this message translates to:
  /// **'Tolerance unavailable — enter the route length'**
  String get exportJudgementToleranceUnavailable;

  /// A label/value pair in an exported document.
  ///
  /// In en, this message translates to:
  /// **'{label}: {value}'**
  String exportLabelValue(String label, String value);

  /// Manifest: one level book line.
  ///
  /// In en, this message translates to:
  /// **'- {title}: {count, plural, =1{1 station} other{{count} stations}}, review status {status}'**
  String exportManifestFieldBookLine(String title, int count, String status);

  /// Manifest: number of files.
  ///
  /// In en, this message translates to:
  /// **'Files: {count}'**
  String exportManifestFileCount(int count);

  /// Manifest: heading for the file list.
  ///
  /// In en, this message translates to:
  /// **'Included files'**
  String get exportManifestIncludedFiles;

  /// Manifest: site name.
  ///
  /// In en, this message translates to:
  /// **'Site: {name}'**
  String exportManifestSite(String name);

  /// Manifest: no site name.
  ///
  /// In en, this message translates to:
  /// **'Site name not set'**
  String get exportManifestSiteNotSet;

  /// First line of the submission package manifest.
  ///
  /// In en, this message translates to:
  /// **'Lv Book submission package'**
  String get exportManifestTitle;

  /// Submission package error.
  ///
  /// In en, this message translates to:
  /// **'There are no level books to package.'**
  String get exportPackageNoFieldBooks;

  /// Submission package error.
  ///
  /// In en, this message translates to:
  /// **'There are no files to package.'**
  String get exportPackageNoFiles;

  /// Submission package error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the submission package ZIP.'**
  String get exportPackageZipError;

  /// No description provided for @exportPdfError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the PDF: {error}'**
  String exportPdfError(String error);

  /// No description provided for @exportProfileAdFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Please try again later, or upgrade to Pro to export right away without ads.'**
  String get exportProfileAdFailedBody;

  /// No description provided for @exportProfileAdFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the ad'**
  String get exportProfileAdFailedTitle;

  /// No description provided for @exportProfileAdLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading the ad…'**
  String get exportProfileAdLoading;

  /// No description provided for @exportProfileAdNotEarned.
  ///
  /// In en, this message translates to:
  /// **'Watch the ad to the end to export the profile.'**
  String get exportProfileAdNotEarned;

  /// Profile PDF: horizontal distance along the line (row label in the data table).
  ///
  /// In en, this message translates to:
  /// **'Chainage'**
  String get exportProfileChainage;

  /// Title of the profile PDF.
  ///
  /// In en, this message translates to:
  /// **'Longitudinal profile'**
  String get exportProfileDocTitle;

  /// No description provided for @exportProfileError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the profile PDF: {error}'**
  String exportProfileError(String error);

  /// Profile PDF: vertical scale divided by horizontal scale, e.g. ×20.
  ///
  /// In en, this message translates to:
  /// **'Vertical exaggeration {ratio}'**
  String exportProfileExaggeration(String ratio);

  /// Profile PDF when stations are equally spaced.
  ///
  /// In en, this message translates to:
  /// **'Vertical exaggeration: n/a (horizontal axis not to scale)'**
  String get exportProfileExaggerationNotApplicable;

  /// No description provided for @exportProfileGetPro.
  ///
  /// In en, this message translates to:
  /// **'See Pro'**
  String get exportProfileGetPro;

  /// Snackbar when the field book has fewer than two stations with an RL.
  ///
  /// In en, this message translates to:
  /// **'A profile needs at least two stations with a ground level (RL).'**
  String get exportProfileNoData;

  /// Profile PDF footnote: benchmark / turning points left out of the profile.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 BM/TP point without chainage is not plotted.} other{{count} BM/TP points without chainage are not plotted.}}'**
  String exportProfileOmitted(int count);

  /// Export screen app bar button: share a longitudinal profile (ground level along the stations) as a PDF. Pro feature.
  ///
  /// In en, this message translates to:
  /// **'Profile PDF'**
  String get exportProfilePdfTooltip;

  /// No description provided for @exportProfileProBody.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to Pro to export profiles any time without ads, or watch a short ad to export this profile once.'**
  String get exportProfileProBody;

  /// No description provided for @exportProfileProBodyNoAd.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to Pro to export the longitudinal profile as a PDF.'**
  String get exportProfileProBodyNoAd;

  /// No description provided for @exportProfileProTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile PDF is a Pro feature'**
  String get exportProfileProTitle;

  /// Profile PDF footnote when stations are placed at their real chainage.
  ///
  /// In en, this message translates to:
  /// **'Horizontal axis: chainage read from the station names (No. stations 20 apart).'**
  String get exportProfileSpacingChainage;

  /// Profile PDF footnote when stations are equally spaced.
  ///
  /// In en, this message translates to:
  /// **'Horizontal axis: stations equally spaced; the station names carry no chainage (not to scale).'**
  String get exportProfileSpacingEqual;

  /// No description provided for @exportProfileWatchAd.
  ///
  /// In en, this message translates to:
  /// **'Watch an ad to export once'**
  String get exportProfileWatchAd;

  /// Reduction method value in PDF/CSV.
  ///
  /// In en, this message translates to:
  /// **'Height of instrument'**
  String get exportReductionHi;

  /// Reduction method value in PDF/CSV.
  ///
  /// In en, this message translates to:
  /// **'Rise and fall'**
  String get exportReductionRiseFall;

  /// Review status in exported documents.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get exportReviewStatusDraft;

  /// Review status in exported documents.
  ///
  /// In en, this message translates to:
  /// **'Needs check'**
  String get exportReviewStatusNeedsCheck;

  /// Review status in exported documents.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get exportReviewStatusReviewed;

  /// Export screen title.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportScreenTitle;

  /// No description provided for @exportShareCsvTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share CSV'**
  String get exportShareCsvTooltip;

  /// No description provided for @exportSharePdfTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share PDF'**
  String get exportSharePdfTooltip;

  /// Export screen app bar button: share the level book as an Excel workbook.
  ///
  /// In en, this message translates to:
  /// **'Share Excel (.xlsx)'**
  String get exportShareXlsxTooltip;

  /// PDF signature box.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get exportSignatureApproved;

  /// PDF signature box.
  ///
  /// In en, this message translates to:
  /// **'Checked'**
  String get exportSignatureChecked;

  /// PDF signature box.
  ///
  /// In en, this message translates to:
  /// **'Prepared'**
  String get exportSignaturePrepared;

  /// Word appended to the summary CSV file name ('<site>_summary.csv').
  ///
  /// In en, this message translates to:
  /// **'summary'**
  String get exportSummaryFileSuffix;

  /// Summary report error.
  ///
  /// In en, this message translates to:
  /// **'Select level books to summarize.'**
  String get exportSummaryNoSelection;

  /// No description provided for @exportXlsxError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the Excel file: {error}'**
  String exportXlsxError(String error);

  /// Excel worksheet (tab) name of the level book. Max 31 characters, no []:*?/\.
  ///
  /// In en, this message translates to:
  /// **'Level book'**
  String get exportXlsxSheetName;

  /// No description provided for @fieldbookAddTenRowsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add 10 rows'**
  String get fieldbookAddTenRowsTooltip;

  /// Editor summary line when distribution is on but the arithmetic check fails or the tolerance cannot be computed.
  ///
  /// In en, this message translates to:
  /// **'Check required — not distributed'**
  String get fieldbookAdjustmentNotApplied;

  /// Editor summary line when the misclosure is distributed. misclosure: signed value with unit, e.g. '+4 mm' or '-0.013 ft'.
  ///
  /// In en, this message translates to:
  /// **'Misclosure {misclosure} distributed equally over {setups, plural, =1{1 setup} other{{setups} setups}}'**
  String fieldbookAdjustmentNote(String misclosure, int setups);

  /// Editor summary line when distribution is on but the misclosure exceeds the tolerance.
  ///
  /// In en, this message translates to:
  /// **'Outside tolerance — not distributed'**
  String get fieldbookAdjustmentOutsideTolerance;

  /// Helper under the misclosure distribution switch.
  ///
  /// In en, this message translates to:
  /// **'With a closing RL within tolerance, spreads the misclosure equally over the instrument setups and adds Correction and Adjusted RL columns.'**
  String get fieldbookAdjustmentToggleHelp;

  /// Switch in the editor's review panel (next to the tolerance) that distributes the misclosure over the instrument setups for this level book.
  ///
  /// In en, this message translates to:
  /// **'Distribute misclosure'**
  String get fieldbookAdjustmentToggleLabel;

  /// Validation bar headline; result is a judgement such as 'Within tolerance'.
  ///
  /// In en, this message translates to:
  /// **'Arithmetic check: {result}'**
  String fieldbookArithmeticCheckResult(String result);

  /// No description provided for @fieldbookBackupPasteHint.
  ///
  /// In en, this message translates to:
  /// **'Or paste the contents of a shared lvbook_backup.json.'**
  String get fieldbookBackupPasteHint;

  /// No description provided for @fieldbookBackupRestoredMessage.
  ///
  /// In en, this message translates to:
  /// **'Backup restored as a new project.'**
  String get fieldbookBackupRestoredMessage;

  /// No description provided for @fieldbookBmNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. BM.1'**
  String get fieldbookBmNameHint;

  /// No description provided for @fieldbookBmNameLabel.
  ///
  /// In en, this message translates to:
  /// **'BM name (optional)'**
  String get fieldbookBmNameLabel;

  /// No description provided for @fieldbookBulkExportButton.
  ///
  /// In en, this message translates to:
  /// **'Bulk export'**
  String get fieldbookBulkExportButton;

  /// Checklist chip: ΣBS − ΣFS = Final RL − Start RL.
  ///
  /// In en, this message translates to:
  /// **'Arithmetic check'**
  String get fieldbookCheckArithmetic;

  /// No description provided for @fieldbookCheckEmptyRows.
  ///
  /// In en, this message translates to:
  /// **'Empty rows'**
  String get fieldbookCheckEmptyRows;

  /// No description provided for @fieldbookCheckFirstBs.
  ///
  /// In en, this message translates to:
  /// **'First BS'**
  String get fieldbookCheckFirstBs;

  /// No description provided for @fieldbookCheckLastFs.
  ///
  /// In en, this message translates to:
  /// **'Last FS'**
  String get fieldbookCheckLastFs;

  /// Validation chip: ΣRise − ΣFall = ΣBS − ΣFS = Final RL − Start RL.
  ///
  /// In en, this message translates to:
  /// **'Rise/Fall check'**
  String get fieldbookCheckRiseFall;

  /// No description provided for @fieldbookCheckStationRows.
  ///
  /// In en, this message translates to:
  /// **'Station rows'**
  String get fieldbookCheckStationRows;

  /// No description provided for @fieldbookCheckTolerance.
  ///
  /// In en, this message translates to:
  /// **'Tolerance'**
  String get fieldbookCheckTolerance;

  /// No description provided for @fieldbookCheckTpComplete.
  ///
  /// In en, this message translates to:
  /// **'TP complete'**
  String get fieldbookCheckTpComplete;

  /// No description provided for @fieldbookCheckerLabel.
  ///
  /// In en, this message translates to:
  /// **'Checker'**
  String get fieldbookCheckerLabel;

  /// No description provided for @fieldbookChooseBackupFile.
  ///
  /// In en, this message translates to:
  /// **'Choose backup file (.json)'**
  String get fieldbookChooseBackupFile;

  /// No description provided for @fieldbookChooseCsvFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file (.csv, .xlsx)'**
  String get fieldbookChooseCsvFile;

  /// Bottom sheet button.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get fieldbookClosingApply;

  /// Dropdown label.
  ///
  /// In en, this message translates to:
  /// **'Closing BM'**
  String get fieldbookClosingBmLabel;

  /// Manual closing RL input label. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Closing RL ({unit})'**
  String fieldbookClosingElevationLabel(String unit);

  /// Validation error for the closing reference sheet.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid RL.'**
  String get fieldbookClosingInvalid;

  /// Editor top bar: label of the closing reference control.
  ///
  /// In en, this message translates to:
  /// **'Closing RL'**
  String get fieldbookClosingLabel;

  /// Closing reference option: the run returns to the start BM.
  ///
  /// In en, this message translates to:
  /// **'Start BM (loop)'**
  String get fieldbookClosingLoop;

  /// Short name of the loop closing (closes on the start BM).
  ///
  /// In en, this message translates to:
  /// **'Loop'**
  String get fieldbookClosingLoopShort;

  /// Closing reference option: type a known RL.
  ///
  /// In en, this message translates to:
  /// **'Manual RL'**
  String get fieldbookClosingManual;

  /// Short name of a manually entered closing RL.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get fieldbookClosingManualShort;

  /// Shown when the project has no selectable BM.
  ///
  /// In en, this message translates to:
  /// **'No usable BM in this project.'**
  String get fieldbookClosingNoBm;

  /// Closing reference option: none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get fieldbookClosingNone;

  /// Editor top bar: no closing reference.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get fieldbookClosingNotSet;

  /// Closing reference option: another project BM.
  ///
  /// In en, this message translates to:
  /// **'Other BM'**
  String get fieldbookClosingOtherBm;

  /// Bottom sheet help text.
  ///
  /// In en, this message translates to:
  /// **'Misclosure = Final RL − closing RL. Without a closing reference only the arithmetic check is shown.'**
  String get fieldbookClosingSheetHelp;

  /// Bottom sheet title.
  ///
  /// In en, this message translates to:
  /// **'Closing reference'**
  String get fieldbookClosingSheetTitle;

  /// Editor top bar value, e.g. 'Loop · 100.000'.
  ///
  /// In en, this message translates to:
  /// **'{name} · {rl}'**
  String fieldbookClosingSummary(String name, String rl);

  /// Editor table header of the read-only adjusted RL column (RL + correction); must fit ~68 px.
  ///
  /// In en, this message translates to:
  /// **'Adj. RL'**
  String get fieldbookColumnAdjustedRl;

  /// Editor table header: backsight (Spanish VAt). Keep very short.
  ///
  /// In en, this message translates to:
  /// **'BS'**
  String get fieldbookColumnBs;

  /// Editor table header of the read-only distributed correction column ('−0.002'); must fit ~58 px.
  ///
  /// In en, this message translates to:
  /// **'Corr.'**
  String get fieldbookColumnCorrection;

  /// Editor table header of the read-only cut/fill column (RL − design).
  ///
  /// In en, this message translates to:
  /// **'Cut(+)/Fill(−)'**
  String get fieldbookColumnCutFill;

  /// Editor table header of the editable design level column; must fit ~68 px.
  ///
  /// In en, this message translates to:
  /// **'Design'**
  String get fieldbookColumnDesign;

  /// Editor table header: foresight (Spanish VAd). Keep very short.
  ///
  /// In en, this message translates to:
  /// **'FS'**
  String get fieldbookColumnFs;

  /// No description provided for @fieldbookColumnHi.
  ///
  /// In en, this message translates to:
  /// **'HI'**
  String get fieldbookColumnHi;

  /// No description provided for @fieldbookColumnNo.
  ///
  /// In en, this message translates to:
  /// **'Stn'**
  String get fieldbookColumnNo;

  /// Editor table header of the signed rise(+)/fall(−) column; must fit ~68 px.
  ///
  /// In en, this message translates to:
  /// **'Rise/Fall'**
  String get fieldbookColumnRiseFall;

  /// No description provided for @fieldbookColumnRl.
  ///
  /// In en, this message translates to:
  /// **'RL'**
  String get fieldbookColumnRl;

  /// Editor table header of the read-only stakeout target staff reading (HI in effect − design level); must fit ~70 px.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get fieldbookColumnTarget;

  /// No description provided for @fieldbookContinueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get fieldbookContinueButton;

  /// Name given to a duplicated level book or row.
  ///
  /// In en, this message translates to:
  /// **'{name} copy'**
  String fieldbookCopyName(String name);

  /// No description provided for @fieldbookCreateButton.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get fieldbookCreateButton;

  /// No description provided for @fieldbookCsvImportError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t import: {error}'**
  String fieldbookCsvImportError(String error);

  /// No description provided for @fieldbookCsvImported.
  ///
  /// In en, this message translates to:
  /// **'Level book imported'**
  String get fieldbookCsvImported;

  /// No description provided for @fieldbookCsvImportedWithWarnings.
  ///
  /// In en, this message translates to:
  /// **'Level book imported. {warnings}'**
  String fieldbookCsvImportedWithWarnings(String warnings);

  /// No description provided for @fieldbookCsvPasteHint.
  ///
  /// In en, this message translates to:
  /// **'Or paste CSV exported from Lv Book.'**
  String get fieldbookCsvPasteHint;

  /// One-letter prefix of a cut value in the editor ('C 0.125'): ground above design.
  ///
  /// In en, this message translates to:
  /// **'C'**
  String get fieldbookCutLetter;

  /// New level book: title used when the title field is left blank (also its hint). number: 1-based count of books in the site.
  ///
  /// In en, this message translates to:
  /// **'Level book {number}'**
  String fieldbookDefaultTitle(int number);

  /// No description provided for @fieldbookDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete level book \"{title}\"?'**
  String fieldbookDeleteConfirm(String title);

  /// No description provided for @fieldbookDeleteRowConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete row {row}?'**
  String fieldbookDeleteRowConfirm(int row);

  /// No description provided for @fieldbookDeleteRowTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete row'**
  String get fieldbookDeleteRowTitle;

  /// No description provided for @fieldbookDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete level book'**
  String get fieldbookDeleteTitle;

  /// Helper under the design level switch.
  ///
  /// In en, this message translates to:
  /// **'Adds a Design column. Cut/fill = RL − design: C (cut) when the ground is above design, F (fill) when below. Target = HI − design: the staff reading to stake out.'**
  String get fieldbookDesignToggleHelp;

  /// Switch in the editor's review panel that shows the Design / Cut-Fill columns for this level book.
  ///
  /// In en, this message translates to:
  /// **'Design level & cut/fill'**
  String get fieldbookDesignToggleLabel;

  /// No description provided for @fieldbookDuplicateError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t duplicate level book: {error}'**
  String fieldbookDuplicateError(String error);

  /// No description provided for @fieldbookDuplicateStructure.
  ///
  /// In en, this message translates to:
  /// **'Duplicate structure'**
  String get fieldbookDuplicateStructure;

  /// No description provided for @fieldbookDuplicatedMessage.
  ///
  /// In en, this message translates to:
  /// **'Level book structure duplicated'**
  String get fieldbookDuplicatedMessage;

  /// No description provided for @fieldbookEditStationTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit station'**
  String get fieldbookEditStationTitle;

  /// No description provided for @fieldbookEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter the start BM and its RL, then type BS/FS: HI and RL are calculated as you go.\nYou can also import existing records from CSV or Excel.'**
  String get fieldbookEmptyMessage;

  /// No description provided for @fieldbookEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your first level book'**
  String get fieldbookEmptyTitle;

  /// No description provided for @fieldbookEnterManually.
  ///
  /// In en, this message translates to:
  /// **'Enter manually'**
  String get fieldbookEnterManually;

  /// No description provided for @fieldbookExportCheckTitle.
  ///
  /// In en, this message translates to:
  /// **'Check before export'**
  String get fieldbookExportCheckTitle;

  /// No description provided for @fieldbookExportTooltip.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get fieldbookExportTooltip;

  /// No description provided for @fieldbookFabLabel.
  ///
  /// In en, this message translates to:
  /// **'Level book'**
  String get fieldbookFabLabel;

  /// One-letter prefix of a fill value in the editor ('F 0.040'): ground below design.
  ///
  /// In en, this message translates to:
  /// **'F'**
  String get fieldbookFillLetter;

  /// No description provided for @fieldbookImportButton.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get fieldbookImportButton;

  /// No description provided for @fieldbookImportCsv.
  ///
  /// In en, this message translates to:
  /// **'Import CSV / Excel'**
  String get fieldbookImportCsv;

  /// No description provided for @fieldbookInstrumentLabel.
  ///
  /// In en, this message translates to:
  /// **'Instrument'**
  String get fieldbookInstrumentLabel;

  /// Warning: ΣBS − ΣFS differs from Final RL − Start RL.
  ///
  /// In en, this message translates to:
  /// **'Arithmetic check doesn\'t balance — check the RLs.'**
  String get fieldbookIssueArithmeticMismatch;

  /// No description provided for @fieldbookIssueEmptyRows.
  ///
  /// In en, this message translates to:
  /// **'Remove rows with no readings.'**
  String get fieldbookIssueEmptyRows;

  /// No description provided for @fieldbookIssueExceedsTolerance.
  ///
  /// In en, this message translates to:
  /// **'Exceeds tolerance — check the readings.'**
  String get fieldbookIssueExceedsTolerance;

  /// No description provided for @fieldbookIssueFirstBsMissing.
  ///
  /// In en, this message translates to:
  /// **'The first row needs a backsight (BS).'**
  String get fieldbookIssueFirstBsMissing;

  /// No description provided for @fieldbookIssueLastFsMissing.
  ///
  /// In en, this message translates to:
  /// **'The last row needs a foresight (FS).'**
  String get fieldbookIssueLastFsMissing;

  /// No description provided for @fieldbookIssueNoStationRows.
  ///
  /// In en, this message translates to:
  /// **'Add at least one station row.'**
  String get fieldbookIssueNoStationRows;

  /// Validation warning for rise-and-fall books.
  ///
  /// In en, this message translates to:
  /// **'ΣRise − ΣFall does not match ΣBS − ΣFS. Check the readings.'**
  String get fieldbookIssueRiseFallMismatch;

  /// Validation message when the K·√L tolerance has no route length.
  ///
  /// In en, this message translates to:
  /// **'Enter the route length to judge the misclosure (K·√L).'**
  String get fieldbookIssueRouteLengthMissing;

  /// No description provided for @fieldbookIssueTpIncomplete.
  ///
  /// In en, this message translates to:
  /// **'TP rows need both BS and FS.'**
  String get fieldbookIssueTpIncomplete;

  /// No description provided for @fieldbookJobNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Job no.'**
  String get fieldbookJobNumberLabel;

  /// Validation bar headline when a closing RL is known; result is 'Within tolerance' / 'Check required'.
  ///
  /// In en, this message translates to:
  /// **'Misclosure: {result}'**
  String fieldbookMisclosureCheckResult(String result);

  /// No description provided for @fieldbookNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New level book'**
  String get fieldbookNewTitle;

  /// Editor: body of the one-time next-step hint (closing BM -> misclosure -> export).
  ///
  /// In en, this message translates to:
  /// **'End on a known BM: set it with Closing RL at the top and enter its FS. The misclosure is checked below, and Export makes the PDF.'**
  String get fieldbookNextStepHintMessage;

  /// Editor: title of the one-time hint shown after the first few readings.
  ///
  /// In en, this message translates to:
  /// **'Next: close the run'**
  String get fieldbookNextStepHintTitle;

  /// No description provided for @fieldbookNoDataToExport.
  ///
  /// In en, this message translates to:
  /// **'No data to export'**
  String get fieldbookNoDataToExport;

  /// No description provided for @fieldbookNoSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get fieldbookNoSearchResults;

  /// Helper under the reduction method selector.
  ///
  /// In en, this message translates to:
  /// **'Rise & Fall shows the rise/fall of each reading and adds the ΣRise − ΣFall check. RLs are the same.'**
  String get fieldbookReductionHelp;

  /// Reduction method: height of instrument (short, segmented button).
  ///
  /// In en, this message translates to:
  /// **'HI'**
  String get fieldbookReductionHi;

  /// Label for the HI / Rise & Fall selector.
  ///
  /// In en, this message translates to:
  /// **'Reduction method'**
  String get fieldbookReductionMethodLabel;

  /// Reduction method: rise and fall (short, segmented button).
  ///
  /// In en, this message translates to:
  /// **'Rise & Fall'**
  String get fieldbookReductionRiseFall;

  /// No description provided for @fieldbookRestoreBackupError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restore backup: {error}'**
  String fieldbookRestoreBackupError(String error);

  /// No description provided for @fieldbookRestoreBackupJson.
  ///
  /// In en, this message translates to:
  /// **'Restore backup JSON'**
  String get fieldbookRestoreBackupJson;

  /// No description provided for @fieldbookRestoreButton.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get fieldbookRestoreButton;

  /// No description provided for @fieldbookReviewMemoHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Confirmed by supervisor'**
  String get fieldbookReviewMemoHint;

  /// No description provided for @fieldbookReviewMemoLabel.
  ///
  /// In en, this message translates to:
  /// **'Review notes'**
  String get fieldbookReviewMemoLabel;

  /// No description provided for @fieldbookReviewPanelTitle.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get fieldbookReviewPanelTitle;

  /// No description provided for @fieldbookReviewSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save review'**
  String get fieldbookReviewSaveButton;

  /// No description provided for @fieldbookReviewSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Review info saved'**
  String get fieldbookReviewSavedMessage;

  /// No description provided for @fieldbookReviewStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Review status'**
  String get fieldbookReviewStatusLabel;

  /// No description provided for @fieldbookReviewTodayButton.
  ///
  /// In en, this message translates to:
  /// **'Set review date to today'**
  String get fieldbookReviewTodayButton;

  /// No description provided for @fieldbookReviewedOn.
  ///
  /// In en, this message translates to:
  /// **'Reviewed {date}'**
  String fieldbookReviewedOn(String date);

  /// Helper under the route length input.
  ///
  /// In en, this message translates to:
  /// **'One-way length of the run, used by the K·√L tolerance.'**
  String get fieldbookRouteLengthHelper;

  /// Review panel input: one-way length L of the run for the K·√L tolerance. unit: km or mi.
  ///
  /// In en, this message translates to:
  /// **'Route length ({unit})'**
  String fieldbookRouteLengthLabel(String unit);

  /// No description provided for @fieldbookRowActionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Row actions'**
  String get fieldbookRowActionsTooltip;

  /// Snack bar after deleting a level book row; offers Undo.
  ///
  /// In en, this message translates to:
  /// **'Row deleted'**
  String get fieldbookRowDeletedMessage;

  /// No description provided for @fieldbookRowDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate row'**
  String get fieldbookRowDuplicate;

  /// No description provided for @fieldbookRowInsertBelow.
  ///
  /// In en, this message translates to:
  /// **'Insert row below'**
  String get fieldbookRowInsertBelow;

  /// No description provided for @fieldbookRowSetManualTp.
  ///
  /// In en, this message translates to:
  /// **'Set manual TP'**
  String get fieldbookRowSetManualTp;

  /// No description provided for @fieldbookRowUnsetManualTp.
  ///
  /// In en, this message translates to:
  /// **'Unset manual TP'**
  String get fieldbookRowUnsetManualTp;

  /// Editor: body of the sample guide card.
  ///
  /// In en, this message translates to:
  /// **'HI/RL are calculated as you type and the misclosure is checked below. Tap Export to see the PDF. Delete the sample site anytime from the home screen.'**
  String get fieldbookSampleGuideMessage;

  /// Editor: title of the guide card shown when the sample book is opened from the first-run home screen.
  ///
  /// In en, this message translates to:
  /// **'This is a sample level book'**
  String get fieldbookSampleGuideTitle;

  /// No description provided for @fieldbookSaveStatusAutosaved.
  ///
  /// In en, this message translates to:
  /// **'Autosaved'**
  String get fieldbookSaveStatusAutosaved;

  /// No description provided for @fieldbookSaveStatusError.
  ///
  /// In en, this message translates to:
  /// **'Not saved'**
  String get fieldbookSaveStatusError;

  /// No description provided for @fieldbookSaveStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Autosave pending'**
  String get fieldbookSaveStatusPending;

  /// No description provided for @fieldbookSaveStatusSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get fieldbookSaveStatusSaved;

  /// No description provided for @fieldbookSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get fieldbookSavedMessage;

  /// No description provided for @fieldbookSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Title, section, surveyor, date'**
  String get fieldbookSearchHint;

  /// No description provided for @fieldbookSearchLabel.
  ///
  /// In en, this message translates to:
  /// **'Search level books'**
  String get fieldbookSearchLabel;

  /// No description provided for @fieldbookSelectBm.
  ///
  /// In en, this message translates to:
  /// **'Select BM'**
  String get fieldbookSelectBm;

  /// No description provided for @fieldbookShareBackup.
  ///
  /// In en, this message translates to:
  /// **'Share project backup'**
  String get fieldbookShareBackup;

  /// No description provided for @fieldbookShareBackupError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share backup: {error}'**
  String fieldbookShareBackupError(String error);

  /// No description provided for @fieldbookSiteDetailsSummary.
  ///
  /// In en, this message translates to:
  /// **'Surveyor, instrument, weather…'**
  String get fieldbookSiteDetailsSummary;

  /// No description provided for @fieldbookSiteDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Site details'**
  String get fieldbookSiteDetailsTitle;

  /// No description provided for @fieldbookStartBmLabel.
  ///
  /// In en, this message translates to:
  /// **'Start BM'**
  String get fieldbookStartBmLabel;

  /// No description provided for @fieldbookStartElevationHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 100.000'**
  String get fieldbookStartElevationHint;

  /// New level book: start RL input. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Start RL ({unit}) *'**
  String fieldbookStartElevationLabel(String unit);

  /// New level book: error under the start RL field when Create is tapped without a valid number.
  ///
  /// In en, this message translates to:
  /// **'Enter the start RL'**
  String get fieldbookStartElevationRequired;

  /// No description provided for @fieldbookStartRlLabel.
  ///
  /// In en, this message translates to:
  /// **'Start RL'**
  String get fieldbookStartRlLabel;

  /// No description provided for @fieldbookStationHelper.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to show the row number ({row})'**
  String fieldbookStationHelper(int row);

  /// No description provided for @fieldbookStationHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. No.1, BM.1, TP.1'**
  String get fieldbookStationHint;

  /// No description provided for @fieldbookStationLabel.
  ///
  /// In en, this message translates to:
  /// **'Station'**
  String get fieldbookStationLabel;

  /// No description provided for @fieldbookStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get fieldbookStatusDraft;

  /// No description provided for @fieldbookStatusNeedsCheck.
  ///
  /// In en, this message translates to:
  /// **'Needs check'**
  String get fieldbookStatusNeedsCheck;

  /// No description provided for @fieldbookStatusReviewed.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get fieldbookStatusReviewed;

  /// Caption under the misclosure, e.g. 'Allowed ±0.0050'.
  ///
  /// In en, this message translates to:
  /// **'Allowed {value}'**
  String fieldbookSummaryAllowed(String value);

  /// Caption under the misclosure when the K·√L tolerance has no route length; keep short.
  ///
  /// In en, this message translates to:
  /// **'Enter route length'**
  String get fieldbookSummaryAllowedUnavailable;

  /// Editor summary cell label when no closing RL is set: arithmetic check residual (not a misclosure). Keep short.
  ///
  /// In en, this message translates to:
  /// **'Arith. check'**
  String get fieldbookSummaryArithmetic;

  /// No description provided for @fieldbookSummaryDiff.
  ///
  /// In en, this message translates to:
  /// **'Diff'**
  String get fieldbookSummaryDiff;

  /// No description provided for @fieldbookSummaryFinal.
  ///
  /// In en, this message translates to:
  /// **'Final RL'**
  String get fieldbookSummaryFinal;

  /// No description provided for @fieldbookSummaryMisclosure.
  ///
  /// In en, this message translates to:
  /// **'Misclosure'**
  String get fieldbookSummaryMisclosure;

  /// Caption under the arithmetic check cell: the closing misclosure is not available.
  ///
  /// In en, this message translates to:
  /// **'No closing RL'**
  String get fieldbookSummaryNoClosing;

  /// Caption under Diff: ΣRise − ΣFall, must equal Diff (short; ~100 px).
  ///
  /// In en, this message translates to:
  /// **'R − F {value}'**
  String fieldbookSummaryRiseMinusFall(String value);

  /// No description provided for @fieldbookSummaryStart.
  ///
  /// In en, this message translates to:
  /// **'Start RL'**
  String get fieldbookSummaryStart;

  /// Editor summary cell label: sum of backsights.
  ///
  /// In en, this message translates to:
  /// **'ΣBS'**
  String get fieldbookSummarySumBs;

  /// Caption under ΣFS for rise-and-fall books.
  ///
  /// In en, this message translates to:
  /// **'ΣFall {value}'**
  String fieldbookSummarySumFall(String value);

  /// Editor summary cell label: sum of foresights (turning points and last point).
  ///
  /// In en, this message translates to:
  /// **'ΣFS'**
  String get fieldbookSummarySumFs;

  /// Caption under ΣBS for rise-and-fall books (3 decimals by caller).
  ///
  /// In en, this message translates to:
  /// **'ΣRise {value}'**
  String fieldbookSummarySumRise(String value);

  /// No description provided for @fieldbookSurveyorLabel.
  ///
  /// In en, this message translates to:
  /// **'Surveyor'**
  String get fieldbookSurveyorLabel;

  /// No description provided for @fieldbookSurveyorSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Surveyor {name}'**
  String fieldbookSurveyorSubtitle(String name);

  /// No description provided for @fieldbookTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Level book title'**
  String get fieldbookTitleHint;

  /// No description provided for @fieldbookTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Level book title'**
  String get fieldbookTitleLabel;

  /// No description provided for @fieldbookToleranceCheckTitle.
  ///
  /// In en, this message translates to:
  /// **'Tolerance check required'**
  String get fieldbookToleranceCheckTitle;

  /// Review panel line with the tolerance formula and numbers, e.g. 'Tolerance ±10 mm·√2.40 km = ±15.5 mm'.
  ///
  /// In en, this message translates to:
  /// **'Tolerance {formula}'**
  String fieldbookToleranceFormula(String formula);

  /// Snack bar action that restores the deleted row.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get fieldbookUndoAction;

  /// No description provided for @fieldbookWeatherLabel.
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get fieldbookWeatherLabel;

  /// No description provided for @fieldbookWorkSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Section'**
  String get fieldbookWorkSectionLabel;

  /// Shown when adjustment is required. reading: 3 decimals; unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Adjust the reticle until the B staff reads {reading} {unit}.'**
  String pegTestAdjustInstruction(String reading, String unit);

  /// Verdict when the collimation error exceeds the tolerance. A warning, never 'Fail'.
  ///
  /// In en, this message translates to:
  /// **'Adjustment required'**
  String get pegTestAdjustmentRequired;

  /// No description provided for @pegTestAngle.
  ///
  /// In en, this message translates to:
  /// **'Line of sight angle'**
  String get pegTestAngle;

  /// No description provided for @pegTestCollimationError.
  ///
  /// In en, this message translates to:
  /// **'Collimation error over A–B'**
  String get pegTestCollimationError;

  /// No description provided for @pegTestCopied.
  ///
  /// In en, this message translates to:
  /// **'Result copied'**
  String get pegTestCopied;

  /// No description provided for @pegTestCopyResult.
  ///
  /// In en, this message translates to:
  /// **'Copy result'**
  String get pegTestCopyResult;

  /// Expected staff reading on B from setup 2 (a2 − true difference).
  ///
  /// In en, this message translates to:
  /// **'Correct B reading'**
  String get pegTestCorrectReading;

  /// No description provided for @pegTestDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'The saved two-peg test will be removed. This cannot be undone.'**
  String get pegTestDeleteConfirm;

  /// No description provided for @pegTestDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this record?'**
  String get pegTestDeleteTitle;

  /// No description provided for @pegTestDeleted.
  ///
  /// In en, this message translates to:
  /// **'Record deleted'**
  String get pegTestDeleted;

  /// No description provided for @pegTestDistanceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a distance greater than 0.'**
  String get pegTestDistanceInvalid;

  /// Input label: horizontal distance between the pegs. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Peg distance A–B ({unit})'**
  String pegTestDistanceLabel(String unit);

  /// Result row label. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Error per 100 {unit}'**
  String pegTestErrorPer100(String unit);

  /// No description provided for @pegTestHistoryEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Save a two-peg test result to keep a dated record of the instrument check.'**
  String get pegTestHistoryEmptyMessage;

  /// No description provided for @pegTestHistoryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No saved tests yet'**
  String get pegTestHistoryEmptyTitle;

  /// Title of the saved peg test list screen.
  ///
  /// In en, this message translates to:
  /// **'Saved two-peg tests'**
  String get pegTestHistoryTitle;

  /// App bar icon tooltip opening the list of saved peg tests.
  ///
  /// In en, this message translates to:
  /// **'Saved tests'**
  String get pegTestHistoryTooltip;

  /// No description provided for @pegTestHowToStep1.
  ///
  /// In en, this message translates to:
  /// **'Set pegs A and B on firm ground and set up the level exactly midway between them.'**
  String get pegTestHowToStep1;

  /// No description provided for @pegTestHowToStep2.
  ///
  /// In en, this message translates to:
  /// **'Read the staff on A, then on B (Setup 1). Equal sight lengths cancel the collimation error.'**
  String get pegTestHowToStep2;

  /// No description provided for @pegTestHowToStep3.
  ///
  /// In en, this message translates to:
  /// **'Move the level close to A, just behind or beside it, and level it again.'**
  String get pegTestHowToStep3;

  /// No description provided for @pegTestHowToStep4.
  ///
  /// In en, this message translates to:
  /// **'Read A, then B again (Setup 2) and enter the peg distance.'**
  String get pegTestHowToStep4;

  /// No description provided for @pegTestHowToTitle.
  ///
  /// In en, this message translates to:
  /// **'How to do the test'**
  String get pegTestHowToTitle;

  /// No description provided for @pegTestInclinedDown.
  ///
  /// In en, this message translates to:
  /// **'Line of sight points downward'**
  String get pegTestInclinedDown;

  /// No description provided for @pegTestInclinedUp.
  ///
  /// In en, this message translates to:
  /// **'Line of sight points upward'**
  String get pegTestInclinedUp;

  /// Level (instrument) name / serial number of the tested level.
  ///
  /// In en, this message translates to:
  /// **'Instrument'**
  String get pegTestInstrumentLabel;

  /// List subtitle when a saved peg test has no instrument.
  ///
  /// In en, this message translates to:
  /// **'Instrument not entered'**
  String get pegTestNoInstrument;

  /// Free note saved with a peg test record.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get pegTestNoteLabel;

  /// Person who carried out the two-peg test (Korean 관측자).
  ///
  /// In en, this message translates to:
  /// **'Observer'**
  String get pegTestObserverLabel;

  /// Snackbar when the peg test PDF fails.
  ///
  /// In en, this message translates to:
  /// **'Could not create the PDF: {error}'**
  String pegTestPdfError(String error);

  /// Input label: staff reading on peg A. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Staff on A ({unit})'**
  String pegTestReadingALabel(String unit);

  /// Input label: staff reading on peg B. unit: m or ft.
  ///
  /// In en, this message translates to:
  /// **'Staff on B ({unit})'**
  String pegTestReadingBLabel(String unit);

  /// Section title for the setup 1/2 staff readings.
  ///
  /// In en, this message translates to:
  /// **'Readings'**
  String get pegTestReadingsTitle;

  /// Subtitle of the collapsed record details section when nothing is filled in.
  ///
  /// In en, this message translates to:
  /// **'Instrument, observer and note for the saved record'**
  String get pegTestRecordDetailsHint;

  /// Collapsed section on the peg test screen with instrument, observer and note for a saved record.
  ///
  /// In en, this message translates to:
  /// **'Record details (optional)'**
  String get pegTestRecordDetailsTitle;

  /// No description provided for @pegTestRecordSaved.
  ///
  /// In en, this message translates to:
  /// **'Record saved'**
  String get pegTestRecordSaved;

  /// Saved record detail screen title and PDF document title.
  ///
  /// In en, this message translates to:
  /// **'Two-peg test record'**
  String get pegTestRecordTitle;

  /// No description provided for @pegTestResultEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter all four readings and the peg distance to see the result.'**
  String get pegTestResultEmpty;

  /// No description provided for @pegTestResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get pegTestResultTitle;

  /// Button: save the current result as a peg test record.
  ///
  /// In en, this message translates to:
  /// **'Save record'**
  String get pegTestSaveRecord;

  /// Input group: level set up exactly midway between pegs A and B.
  ///
  /// In en, this message translates to:
  /// **'Setup 1 · midway between A and B'**
  String get pegTestSetup1Title;

  /// Input group: level moved close to peg A.
  ///
  /// In en, this message translates to:
  /// **'Setup 2 · close to A'**
  String get pegTestSetup2Title;

  /// No description provided for @pegTestSharePdfTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share PDF'**
  String get pegTestSharePdfTooltip;

  /// Settings tile subtitle / screen subtitle.
  ///
  /// In en, this message translates to:
  /// **'Level collimation check'**
  String get pegTestSubtitle;

  /// One 'label: value' line of the copied summary.
  ///
  /// In en, this message translates to:
  /// **'{label}: {value}'**
  String pegTestSummaryLine(String label, String value);

  /// No description provided for @pegTestSummaryResult.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get pegTestSummaryResult;

  /// Copied text line; a/b are readings with unit.
  ///
  /// In en, this message translates to:
  /// **'Setup 1 (midway): A {a}, B {b}'**
  String pegTestSummarySetup1(String a, String b);

  /// Copied text line; a/b are readings with unit.
  ///
  /// In en, this message translates to:
  /// **'Setup 2 (near A): A {a}, B {b}'**
  String pegTestSummarySetup2(String a, String b);

  /// Screen and settings tile title for the level collimation check (Korean 2점법 시준 검사).
  ///
  /// In en, this message translates to:
  /// **'Two-peg test'**
  String get pegTestTitle;

  /// No description provided for @pegTestToleranceDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-peg tolerance'**
  String get pegTestToleranceDialogTitle;

  /// No description provided for @pegTestToleranceEditTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit tolerance'**
  String get pegTestToleranceEditTooltip;

  /// Tolerance dialog input label. unit: mm or ft.
  ///
  /// In en, this message translates to:
  /// **'Allowed error over A–B ({unit})'**
  String pegTestToleranceFieldLabel(String unit);

  /// Allowed collimation error over the peg distance.
  ///
  /// In en, this message translates to:
  /// **'Tolerance'**
  String get pegTestToleranceLabel;

  /// Tolerance row value. unit: mm (metres) or ft (feet).
  ///
  /// In en, this message translates to:
  /// **'±{value} {unit} over A–B'**
  String pegTestToleranceValue(String value, String unit);

  /// No description provided for @pegTestTrueDifference.
  ///
  /// In en, this message translates to:
  /// **'True difference (A − B)'**
  String get pegTestTrueDifference;

  /// No description provided for @proActiveSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create submission documents without ads.'**
  String get proActiveSubtitle;

  /// No description provided for @proActiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Pro activated'**
  String get proActiveTitle;

  /// One-time purchase button.
  ///
  /// In en, this message translates to:
  /// **'Buy Lv Book Pro'**
  String get proBuyButton;

  /// Short feature pill.
  ///
  /// In en, this message translates to:
  /// **'TBM/BM photo & location'**
  String get proFeatureBenchmarkPhotoLocation;

  /// Short feature pill.
  ///
  /// In en, this message translates to:
  /// **'Bulk export'**
  String get proFeatureBulkExport;

  /// Short feature pill.
  ///
  /// In en, this message translates to:
  /// **'No ads'**
  String get proFeatureNoAds;

  /// Short feature pill: longitudinal profile PDF export.
  ///
  /// In en, this message translates to:
  /// **'Profile PDF'**
  String get proFeatureProfilePdf;

  /// Short feature pill.
  ///
  /// In en, this message translates to:
  /// **'Summary report'**
  String get proFeatureSummaryReport;

  /// No description provided for @proFileNameSiteDateTitle.
  ///
  /// In en, this message translates to:
  /// **'Site_Date_Level book'**
  String get proFileNameSiteDateTitle;

  /// No description provided for @proFileNameSiteSectionDateTitle.
  ///
  /// In en, this message translates to:
  /// **'Site_Section_Date_Level book'**
  String get proFileNameSiteSectionDateTitle;

  /// No description provided for @proFileNameTitleOnly.
  ///
  /// In en, this message translates to:
  /// **'Level book name'**
  String get proFileNameTitleOnly;

  /// Default watermark text of the built-in Inspection preset (new installs only).
  ///
  /// In en, this message translates to:
  /// **'Inspection'**
  String get proInspectionWatermarkDefault;

  /// No description provided for @proPdfAuthorHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Alex Kim'**
  String get proPdfAuthorHint;

  /// No description provided for @proPdfAuthorLabel.
  ///
  /// In en, this message translates to:
  /// **'Author'**
  String get proPdfAuthorLabel;

  /// No description provided for @proPdfCompanyHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Acme Surveying Co.'**
  String get proPdfCompanyHint;

  /// No description provided for @proPdfCompanyLabel.
  ///
  /// In en, this message translates to:
  /// **'Company name'**
  String get proPdfCompanyLabel;

  /// Button and dialog title.
  ///
  /// In en, this message translates to:
  /// **'Export history'**
  String get proPdfExportHistory;

  /// No description provided for @proPdfExportHistoryClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get proPdfExportHistoryClearAll;

  /// No description provided for @proPdfExportHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No export history.'**
  String get proPdfExportHistoryEmpty;

  /// No description provided for @proPdfFileNamePreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'File name preview'**
  String get proPdfFileNamePreviewLabel;

  /// No description provided for @proPdfFileNameRuleLabel.
  ///
  /// In en, this message translates to:
  /// **'File name rule'**
  String get proPdfFileNameRuleLabel;

  /// No description provided for @proPdfFooterNoteHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Confirmed by site agent'**
  String get proPdfFooterNoteHint;

  /// No description provided for @proPdfFooterNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Footer note'**
  String get proPdfFooterNoteLabel;

  /// No description provided for @proPdfLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load settings: {error}'**
  String proPdfLoadError(String error);

  /// Tooltip and dialog title.
  ///
  /// In en, this message translates to:
  /// **'Add preset'**
  String get proPdfPresetAdd;

  /// No description provided for @proPdfPresetDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete preset'**
  String get proPdfPresetDeleteTooltip;

  /// No description provided for @proPdfPresetDeletedMessage.
  ///
  /// In en, this message translates to:
  /// **'Preset deleted'**
  String get proPdfPresetDeletedMessage;

  /// No description provided for @proPdfPresetLabel.
  ///
  /// In en, this message translates to:
  /// **'Document preset'**
  String get proPdfPresetLabel;

  /// No description provided for @proPdfPresetNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Preset name'**
  String get proPdfPresetNameLabel;

  /// No description provided for @proPdfPresetNewName.
  ///
  /// In en, this message translates to:
  /// **'New preset'**
  String get proPdfPresetNewName;

  /// Tooltip and dialog title.
  ///
  /// In en, this message translates to:
  /// **'Rename preset'**
  String get proPdfPresetRename;

  /// Sample project name in the file name preview.
  ///
  /// In en, this message translates to:
  /// **'Riverside site'**
  String get proPdfPreviewSampleSite;

  /// Sample level book title in the file name preview.
  ///
  /// In en, this message translates to:
  /// **'Section A level book'**
  String get proPdfPreviewSampleTitle;

  /// No description provided for @proPdfSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Pro PDF settings saved'**
  String get proPdfSavedMessage;

  /// No description provided for @proPdfSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pro PDF settings'**
  String get proPdfSettingsTitle;

  /// No description provided for @proPdfShowJudgementSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Include Within tolerance / Check required in PDF and CSV.'**
  String get proPdfShowJudgementSubtitle;

  /// No description provided for @proPdfShowJudgementTitle.
  ///
  /// In en, this message translates to:
  /// **'Show arithmetic check result'**
  String get proPdfShowJudgementTitle;

  /// No description provided for @proPdfSignatureDescription.
  ///
  /// In en, this message translates to:
  /// **'Register a handwritten signature for the PDF \'Prepared by\' box.'**
  String get proPdfSignatureDescription;

  /// No description provided for @proPdfSignatureDisplayError.
  ///
  /// In en, this message translates to:
  /// **'Can\'t display the signature'**
  String get proPdfSignatureDisplayError;

  /// No description provided for @proPdfSignatureEmpty.
  ///
  /// In en, this message translates to:
  /// **'No signature registered'**
  String get proPdfSignatureEmpty;

  /// No description provided for @proPdfSignatureLinesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adds Prepared / Checked / Approved boxes at the bottom of the submission PDF.'**
  String get proPdfSignatureLinesSubtitle;

  /// No description provided for @proPdfSignatureLinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Show sign-off boxes'**
  String get proPdfSignatureLinesTitle;

  /// No description provided for @proPdfSignatureRedo.
  ///
  /// In en, this message translates to:
  /// **'Sign again'**
  String get proPdfSignatureRedo;

  /// No description provided for @proPdfSignatureRegister.
  ///
  /// In en, this message translates to:
  /// **'Add signature'**
  String get proPdfSignatureRegister;

  /// No description provided for @proPdfSignatureTitle.
  ///
  /// In en, this message translates to:
  /// **'Author signature'**
  String get proPdfSignatureTitle;

  /// No description provided for @proPdfTemplateLabel.
  ///
  /// In en, this message translates to:
  /// **'Document template'**
  String get proPdfTemplateLabel;

  /// No description provided for @proPdfWatermarkHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Inspection'**
  String get proPdfWatermarkHint;

  /// No description provided for @proPdfWatermarkLabel.
  ///
  /// In en, this message translates to:
  /// **'Watermark'**
  String get proPdfWatermarkLabel;

  /// Pro is a one-time purchase; never say subscription.
  ///
  /// In en, this message translates to:
  /// **'Unlock Pro field features with a one-time purchase.'**
  String get proPitchSubtitle;

  /// Store-formatted price (already localized by the store) + one-time purchase.
  ///
  /// In en, this message translates to:
  /// **'{price} · one-time purchase'**
  String proPriceOneTimePurchase(String price);

  /// No description provided for @proSignatureClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get proSignatureClear;

  /// No description provided for @proSignatureDialogHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in the box below with your finger or a stylus.'**
  String get proSignatureDialogHint;

  /// No description provided for @proSignatureDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Draw signature'**
  String get proSignatureDialogTitle;

  /// No description provided for @proSignatureEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Please draw your signature'**
  String get proSignatureEmptyError;

  /// No description provided for @proSignatureSaveError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the signature'**
  String get proSignatureSaveError;

  /// PDF document template / default preset name.
  ///
  /// In en, this message translates to:
  /// **'Standard level book'**
  String get proTemplateBasic;

  /// PDF document template / default preset name.
  ///
  /// In en, this message translates to:
  /// **'Inspection'**
  String get proTemplateInspection;

  /// PDF document template / default preset name.
  ///
  /// In en, this message translates to:
  /// **'Submission'**
  String get proTemplateSubmission;

  /// No description provided for @projectBackupLastSharedTitle.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Last backup shared 1 day ago} other{Last backup shared {days} days ago}}'**
  String projectBackupLastSharedTitle(int days);

  /// No description provided for @projectBackupLaterButton.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get projectBackupLaterButton;

  /// No description provided for @projectBackupNeverSharedTitle.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t shared a backup yet'**
  String get projectBackupNeverSharedTitle;

  /// No description provided for @projectBackupReminderMessage.
  ///
  /// In en, this message translates to:
  /// **'If you lose your phone or delete the app, your site records are lost. Keep the backup file in email or a cloud drive.'**
  String get projectBackupReminderMessage;

  /// No description provided for @projectBackupShareButton.
  ///
  /// In en, this message translates to:
  /// **'Share backup'**
  String get projectBackupShareButton;

  /// No description provided for @projectBackupShareError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share the backup: {error}'**
  String projectBackupShareError(String error);

  /// No description provided for @projectBackupSharedMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Shared the backup of 1 project.} other{Shared backups of {count} projects.}}'**
  String projectBackupSharedMessage(int count);

  /// No description provided for @projectCardStats.
  ///
  /// In en, this message translates to:
  /// **'{books, plural, =1{1 level book} other{{books} level books}}'**
  String projectCardStats(int books);

  /// No description provided for @projectCardStatsOpen.
  ///
  /// In en, this message translates to:
  /// **'{books, plural, =1{1 level book} other{{books} level books}} · {open} to review'**
  String projectCardStatsOpen(int books, int open);

  /// date is yyyy-MM-dd.
  ///
  /// In en, this message translates to:
  /// **'Updated · {date}'**
  String projectCardUpdated(String date);

  /// Cascade delete warning (design rule: keep exact Korean).
  ///
  /// In en, this message translates to:
  /// **'Delete project \"{name}\"?\nAll of its level books and BMs will also be deleted.'**
  String projectDeleteConfirm(String name);

  /// No description provided for @projectDeleteDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete project'**
  String get projectDeleteDialogTitle;

  /// No description provided for @projectDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get projectDescriptionLabel;

  /// Project detail tab for BM/TBM management (Korean BM 관리).
  ///
  /// In en, this message translates to:
  /// **'Benchmarks'**
  String get projectDetailTabBenchmarks;

  /// Project detail tab listing level books (Korean 야장).
  ///
  /// In en, this message translates to:
  /// **'Level books'**
  String get projectDetailTabLevelBooks;

  /// No description provided for @projectEditDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit project'**
  String get projectEditDialogTitle;

  /// No description provided for @projectEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a site (project) to record BMs and level books.\nTry the sample project to see automatic calculation and the closure check first.'**
  String get projectEmptyMessage;

  /// No description provided for @projectEmptyNewButton.
  ///
  /// In en, this message translates to:
  /// **'Create project'**
  String get projectEmptyNewButton;

  /// No description provided for @projectEmptySampleButton.
  ///
  /// In en, this message translates to:
  /// **'Try sample project'**
  String get projectEmptySampleButton;

  /// No description provided for @projectEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Add your first site'**
  String get projectEmptyTitle;

  /// No description provided for @projectListQuickMemoTooltip.
  ///
  /// In en, this message translates to:
  /// **'Quick memo'**
  String get projectListQuickMemoTooltip;

  /// No description provided for @projectListSettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get projectListSettingsTooltip;

  /// No description provided for @projectNewDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'New project'**
  String get projectNewDialogTitle;

  /// No description provided for @projectProActiveMessage.
  ///
  /// In en, this message translates to:
  /// **'Profile PDF, TBM/BM photos & coordinates, bulk export and ad removal are available.'**
  String get projectProActiveMessage;

  /// No description provided for @projectProActiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Pro active'**
  String get projectProActiveTitle;

  /// Home Pro panel button that opens settings (one-time purchase).
  ///
  /// In en, this message translates to:
  /// **'Get Pro'**
  String get projectProGetButton;

  /// No description provided for @projectProPromoMessage.
  ///
  /// In en, this message translates to:
  /// **'Unlock profile PDF, TBM/BM photos & coordinates, bulk export, no ads.'**
  String get projectProPromoMessage;

  /// date is yyyy-MM-dd.
  ///
  /// In en, this message translates to:
  /// **'Recent · {project} · {date}'**
  String projectRecentWorkSubtitle(String project, String date);

  /// No description provided for @projectSampleBenchmarkDescription.
  ///
  /// In en, this message translates to:
  /// **'Sample benchmark'**
  String get projectSampleBenchmarkDescription;

  /// No description provided for @projectSampleBenchmarkLocation.
  ///
  /// In en, this message translates to:
  /// **'Curb stone in front of the site office'**
  String get projectSampleBenchmarkLocation;

  /// Station name of the closing shot back on the BM.
  ///
  /// In en, this message translates to:
  /// **'{bm} (close)'**
  String projectSampleClosingStation(String bm);

  /// No description provided for @projectSampleCreateError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the sample project. Please try again.'**
  String get projectSampleCreateError;

  /// No description provided for @projectSampleCreatedMessage.
  ///
  /// In en, this message translates to:
  /// **'Sample project created. Open the level book to see the automatic calculation.'**
  String get projectSampleCreatedMessage;

  /// No description provided for @projectSampleDescription.
  ///
  /// In en, this message translates to:
  /// **'Sample for trying automatic calculation and the closure check. Delete it if you don\'t need it.'**
  String get projectSampleDescription;

  /// No description provided for @projectSampleInstrument.
  ///
  /// In en, this message translates to:
  /// **'Automatic level'**
  String get projectSampleInstrument;

  /// No description provided for @projectSampleLevelBookTitle.
  ///
  /// In en, this message translates to:
  /// **'Sample level book (BM-1 loop)'**
  String get projectSampleLevelBookTitle;

  /// No description provided for @projectSampleMemo.
  ///
  /// In en, this message translates to:
  /// **'Sample data. Change a value and HI/RL are recalculated automatically.'**
  String get projectSampleMemo;

  /// Name of the generated sample project (stored as data).
  ///
  /// In en, this message translates to:
  /// **'Sample site (deletable)'**
  String get projectSampleName;

  /// No description provided for @projectSampleSection.
  ///
  /// In en, this message translates to:
  /// **'Sample section'**
  String get projectSampleSection;

  /// Fictional surveyor name for the sample level book.
  ///
  /// In en, this message translates to:
  /// **'J. Smith'**
  String get projectSampleSurveyor;

  /// No description provided for @projectSampleWeather.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get projectSampleWeather;

  /// Required project (site) name field.
  ///
  /// In en, this message translates to:
  /// **'Site name *'**
  String get projectSiteNameLabel;

  /// Section header above the project cards.
  ///
  /// In en, this message translates to:
  /// **'Sites'**
  String get projectSitesHeader;

  /// No description provided for @projectSummaryLoading.
  ///
  /// In en, this message translates to:
  /// **'Organize level books and BMs by site.'**
  String get projectSummaryLoading;

  /// No description provided for @projectSummaryStatsAllReviewed.
  ///
  /// In en, this message translates to:
  /// **'{books, plural, =1{1 level book} other{{books} level books}} · All reviewed'**
  String projectSummaryStatsAllReviewed(int books);

  /// Home summary when some level books need checking.
  ///
  /// In en, this message translates to:
  /// **'{books, plural, =1{1 level book} other{{books} level books}} · {open} to review'**
  String projectSummaryStatsOpen(int books, int open);

  /// No description provided for @projectSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Managing 1 site} other{Managing {count} sites}}'**
  String projectSummaryTitle(int count);

  /// Buy Pro tapped, but Google Play billing cannot be used on this device or account (no Google account, Play Store missing or outdated). Also the hint under the Buy button.
  ///
  /// In en, this message translates to:
  /// **'Google Play purchases aren\'t available on this device. Check that you\'re signed in to the Play Store with a Google account and that the Play Store is up to date.'**
  String get purchaseBillingUnavailableMessage;

  /// No description provided for @purchaseCanceledMessage.
  ///
  /// In en, this message translates to:
  /// **'Payment canceled.'**
  String get purchaseCanceledMessage;

  /// No description provided for @purchaseFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Payment didn\'t go through.'**
  String get purchaseFailedMessage;

  /// No description provided for @purchaseNothingToRestore.
  ///
  /// In en, this message translates to:
  /// **'No purchases to restore.'**
  String get purchaseNothingToRestore;

  /// No description provided for @purchasePendingMessage.
  ///
  /// In en, this message translates to:
  /// **'Processing your payment.'**
  String get purchasePendingMessage;

  /// No description provided for @purchaseProActivatedMessage.
  ///
  /// In en, this message translates to:
  /// **'Lv Book Pro is now active.'**
  String get purchaseProActivatedMessage;

  /// No description provided for @purchaseProductLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load product info: {error}'**
  String purchaseProductLoadError(String error);

  /// No description provided for @purchaseProductNotFound.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find the {productId} product in Play Console.'**
  String purchaseProductNotFound(String productId);

  /// No description provided for @purchaseProductNotReady.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load Pro info. Check your connection and try again.'**
  String get purchaseProductNotReady;

  /// Buy Pro tapped, but Google Play does not offer the Pro product to this account (its Play country is not in the product's availability list). Also the hint under the Buy button.
  ///
  /// In en, this message translates to:
  /// **'Lv Book Pro isn\'t sold in your Google Play country yet.'**
  String get purchaseProductUnavailableInRegionMessage;

  /// No description provided for @purchaseRestoreError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restore purchase: {error}'**
  String purchaseRestoreError(String error);

  /// No description provided for @purchaseStartError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the purchase: {error}'**
  String purchaseStartError(String error);

  /// No description provided for @purchaseStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the purchase.'**
  String get purchaseStartFailed;

  /// No description provided for @purchaseStoreInitError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t initialize store purchases: {error}'**
  String purchaseStoreInitError(String error);

  /// No description provided for @purchaseStoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Store purchases are unavailable.'**
  String get purchaseStoreUnavailable;

  /// No description provided for @purchaseStoreUnsupportedPlatform.
  ///
  /// In en, this message translates to:
  /// **'Store purchases aren\'t available on this platform.'**
  String get purchaseStoreUnsupportedPlatform;

  /// No description provided for @purchaseUpdateError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t process the purchase update: {error}'**
  String purchaseUpdateError(String error);

  /// No description provided for @quickMemoAudioMissing.
  ///
  /// In en, this message translates to:
  /// **'Audio file not found.'**
  String get quickMemoAudioMissing;

  /// No description provided for @quickMemoComposerTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick field memo'**
  String get quickMemoComposerTitle;

  /// No description provided for @quickMemoDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this memo?'**
  String get quickMemoDeleteConfirm;

  /// No description provided for @quickMemoDeleteRecordingTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete recording'**
  String get quickMemoDeleteRecordingTooltip;

  /// No description provided for @quickMemoDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete memo'**
  String get quickMemoDeleteTitle;

  /// No description provided for @quickMemoEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Use the bolt button at the bottom left to leave a text or voice memo from any screen.'**
  String get quickMemoEmptyMessage;

  /// No description provided for @quickMemoEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No memos yet'**
  String get quickMemoEmptyTitle;

  /// No description provided for @quickMemoMicPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission is required.'**
  String get quickMemoMicPermissionRequired;

  /// No description provided for @quickMemoRecordHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the mic to record a voice memo'**
  String get quickMemoRecordHint;

  /// No description provided for @quickMemoRecorded.
  ///
  /// In en, this message translates to:
  /// **'Voice recorded · tap the mic to re-record'**
  String get quickMemoRecorded;

  /// No description provided for @quickMemoRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording · {time}'**
  String quickMemoRecording(String time);

  /// No description provided for @quickMemoSaveError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save: {error}'**
  String quickMemoSaveError(String error);

  /// No description provided for @quickMemoSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Memo saved.'**
  String get quickMemoSavedMessage;

  /// No description provided for @quickMemoTextHint.
  ///
  /// In en, this message translates to:
  /// **'Type a memo (optional)'**
  String get quickMemoTextHint;

  /// No description provided for @quickMemoTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick memo'**
  String get quickMemoTitle;

  /// Subtitle of the ad privacy settings entry: the UMP choices cover ads and, in the EEA / UK / CH, usage statistics (Google Analytics).
  ///
  /// In en, this message translates to:
  /// **'Review or change your consent choices for ads and usage statistics.'**
  String get settingsAdPrivacySubtitle;

  /// Settings entry that opens Google's ad consent (privacy options) form; shown only where consent is required (EEA, UK, Switzerland).
  ///
  /// In en, this message translates to:
  /// **'Ad privacy settings'**
  String get settingsAdPrivacyTitle;

  /// No description provided for @settingsAdsRemovedActiveSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your purchase is applied, so no ads are shown.'**
  String get settingsAdsRemovedActiveSubtitle;

  /// No description provided for @settingsAdsRemovedChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking ad removal status'**
  String get settingsAdsRemovedChecking;

  /// No description provided for @settingsAdsRemovedCheckingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Checking the store and local entitlement.'**
  String get settingsAdsRemovedCheckingSubtitle;

  /// Pro is a one-time purchase; never say subscription.
  ///
  /// In en, this message translates to:
  /// **'Remove all ads with a one-time purchase from the store.'**
  String get settingsAdsRemovedInactiveSubtitle;

  /// No description provided for @settingsAdsRemovedLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load ad removal status'**
  String get settingsAdsRemovedLoadError;

  /// Settings section header.
  ///
  /// In en, this message translates to:
  /// **'Leveling check'**
  String get settingsCheckSection;

  /// No description provided for @settingsDocumentSection.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get settingsDocumentSection;

  /// Settings section header for the store review link.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get settingsFeedbackSection;

  /// No description provided for @settingsPdfSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set company name, template, watermark and signature.'**
  String get settingsPdfSettingsSubtitle;

  /// No description provided for @settingsPdfSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Submission PDF settings'**
  String get settingsPdfSettingsTitle;

  /// Settings section header for the usage statistics switch.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get settingsPrivacySection;

  /// No description provided for @settingsPurchaseStatusSection.
  ///
  /// In en, this message translates to:
  /// **'Purchase status'**
  String get settingsPurchaseStatusSection;

  /// Subtitle of the rate-app tile.
  ///
  /// In en, this message translates to:
  /// **'Open the Google Play listing to leave a review.'**
  String get settingsRateAppSubtitle;

  /// Settings tile that opens the Play Store listing (passive, no prompt).
  ///
  /// In en, this message translates to:
  /// **'Rate Lv Book'**
  String get settingsRateAppTitle;

  /// No description provided for @settingsRemoveAdsTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove ads'**
  String get settingsRemoveAdsTitle;

  /// No description provided for @settingsRestorePurchasePendingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Checking your purchase history with the store.'**
  String get settingsRestorePurchasePendingSubtitle;

  /// No description provided for @settingsRestorePurchaseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Restore the Pro purchase you already made.'**
  String get settingsRestorePurchaseSubtitle;

  /// No description provided for @settingsRestorePurchaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore purchase'**
  String get settingsRestorePurchaseTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Input label, c·√n rule. unit: mm or ft.
  ///
  /// In en, this message translates to:
  /// **'c ({unit})'**
  String settingsToleranceCoefficientLabel(String unit);

  /// Helper for the K·√L rule.
  ///
  /// In en, this message translates to:
  /// **'Allowed = K × √L {unit}, L = route length in {routeUnit}, entered per level book in Review.'**
  String settingsToleranceDistanceHelper(String unit, String routeUnit);

  /// Input label, K·√L rule.
  ///
  /// In en, this message translates to:
  /// **'K ({unit}·√{routeUnit})'**
  String settingsToleranceDistanceLabel(String unit, String routeUnit);

  /// Caption above the K preset chips (m: survey orders 2.5–20 mm·√km; ft: typical US values).
  ///
  /// In en, this message translates to:
  /// **'Common K values'**
  String get settingsToleranceDistancePresets;

  /// Tile subtitle for the K·√L rule. unit: mm or ft; routeUnit: km or mi.
  ///
  /// In en, this message translates to:
  /// **'{value} {unit} × √L (L = route length, {routeUnit})'**
  String settingsToleranceDistanceSummary(
    String value,
    String unit,
    String routeUnit,
  );

  /// Helper for the fixed rule.
  ///
  /// In en, this message translates to:
  /// **'Allowed |misclosure| for every level book.'**
  String get settingsToleranceFixedHelper;

  /// Input label, fixed rule. unit: mm or ft.
  ///
  /// In en, this message translates to:
  /// **'Allowance ({unit})'**
  String settingsToleranceFixedLabel(String unit);

  /// Tile subtitle for the fixed rule. unit: mm (metres) or ft (feet).
  ///
  /// In en, this message translates to:
  /// **'Fixed ±{value} {unit}'**
  String settingsToleranceFixedSummary(String value, String unit);

  /// Validation error.
  ///
  /// In en, this message translates to:
  /// **'Enter {min}–{max} {unit}.'**
  String settingsToleranceInvalid(String min, String max, String unit);

  /// Segment: K times square root of the route length.
  ///
  /// In en, this message translates to:
  /// **'K·√L'**
  String get settingsToleranceModeDistance;

  /// Segment: fixed allowance.
  ///
  /// In en, this message translates to:
  /// **'Fixed'**
  String get settingsToleranceModeFixed;

  /// Segment: c times square root of setups.
  ///
  /// In en, this message translates to:
  /// **'c·√n'**
  String get settingsToleranceModeSqrt;

  /// Dialog note.
  ///
  /// In en, this message translates to:
  /// **'Exceeding it is a warning; export is still allowed.'**
  String get settingsToleranceNote;

  /// Helper for the c·√n rule.
  ///
  /// In en, this message translates to:
  /// **'Allowed = c × √n {unit}, n = instrument setups (BS rows).'**
  String settingsToleranceSqrtHelper(String unit);

  /// Tile subtitle for the c·√n rule.
  ///
  /// In en, this message translates to:
  /// **'{value} {unit} × √n (n = setups)'**
  String settingsToleranceSqrtSummary(String value, String unit);

  /// Settings tile and dialog title.
  ///
  /// In en, this message translates to:
  /// **'Misclosure tolerance'**
  String get settingsToleranceTitle;

  /// Settings section header for field tools (e.g. the two-peg test).
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get settingsToolsSection;

  /// Length unit option.
  ///
  /// In en, this message translates to:
  /// **'Feet (ft)'**
  String get settingsUnitFeet;

  /// Length unit option.
  ///
  /// In en, this message translates to:
  /// **'Metres (m)'**
  String get settingsUnitMetres;

  /// One-line note under the unit choice.
  ///
  /// In en, this message translates to:
  /// **'Only labels change; existing numbers are not converted.'**
  String get settingsUnitNote;

  /// Settings tile/dialog title: length unit of readings.
  ///
  /// In en, this message translates to:
  /// **'Units'**
  String get settingsUnitTitle;

  /// Subtitle of the usage statistics switch; must say that entered survey data is not sent.
  ///
  /// In en, this message translates to:
  /// **'Sends anonymous usage statistics to help improve the app. Your survey data is never sent.'**
  String get settingsUsageStatsSubtitle;

  /// Switch that turns anonymous Google Analytics usage statistics on or off (default on).
  ///
  /// In en, this message translates to:
  /// **'Share usage statistics'**
  String get settingsUsageStatsTitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'ko'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'ko':
      return AppLocalizationsKo();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
