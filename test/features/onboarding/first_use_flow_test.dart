import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/core/database/database_helper.dart';
import 'package:lv_book/features/ads/ad_providers.dart';
import 'package:lv_book/features/ads/ad_settings_repository.dart';
import 'package:lv_book/features/analytics/analytics_events.dart';
import 'package:lv_book/features/analytics/analytics_providers.dart';
import 'package:lv_book/features/benchmark/data/benchmark_providers.dart';
import 'package:lv_book/features/benchmark/domain/benchmark.dart';
import 'package:lv_book/features/fieldbook/data/fieldbook_providers.dart';
import 'package:lv_book/features/fieldbook/data/measurement_repository.dart';
import 'package:lv_book/features/fieldbook/data/onboarding_hint_repository.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/features/fieldbook/domain/measurement.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure.dart';
import 'package:lv_book/features/fieldbook/presentation/fieldbook_edit_screen.dart';
import 'package:lv_book/features/fieldbook/presentation/fieldbook_list_screen.dart';
import 'package:lv_book/features/project/data/project_providers.dart';
import 'package:lv_book/features/project/data/sample_project_service.dart';
import 'package:lv_book/features/project/domain/project.dart';
import 'package:lv_book/features/project/presentation/project_detail_screen.dart';
import 'package:lv_book/features/project/presentation/project_list_screen.dart';
import 'package:lv_book/features/purchase/purchase_controller.dart';
import 'package:lv_book/features/purchase/purchase_providers.dart';
import 'package:lv_book/features/settings/misclosure_tolerance_repository.dart';
import 'package:lv_book/l10n/l10n.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../analytics/fake_analytics_service.dart';

void main() {
  late FakeAnalyticsService analytics;
  late _MemoryMeasurementRepository measurements;
  late _MemoryHintRepository hints;
  late List<FieldBook> createdBooks;
  late bool hintPending;

  setUp(() {
    analytics = FakeAnalyticsService();
    measurements = _MemoryMeasurementRepository([]);
    hints = _MemoryHintRepository();
    createdBooks = [];
    hintPending = true;
  });

  List<String?> steps() => [
    for (final e in analytics.named(AnalyticsEvents.onboardingStep))
      e.params[AnalyticsParams.step] as String?,
  ];

  Widget app(Widget home, {List<Override> extra = const []}) => ProviderScope(
    overrides: [
      analyticsServiceProvider.overrideWithValue(analytics),
      measurementRepositoryProvider.overrideWithValue(measurements),
      fieldBookListProvider.overrideWith(
        () => _RecordingFieldBookNotifier(createdBooks),
      ),
      benchmarkListProvider.overrideWith(_EmptyBenchmarkNotifier.new),
      misclosureToleranceProvider.overrideWith(
        (ref) async => MisclosureTolerance.defaults,
      ),
      adsRemovedProvider.overrideWith((ref) async => true),
      onboardingHintRepositoryProvider.overrideWithValue(hints),
      editorNextStepHintPendingProvider.overrideWith(
        (ref) async => hintPending,
      ),
      ...extra,
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Finder sheetCreateButton() => find.widgetWithText(FilledButton, 'Create');

  group('empty level book list', () {
    testWidgets('offers New level book and import as buttons', (tester) async {
      tallView(tester);
      await tester.pumpWidget(
        app(const Scaffold(body: FieldBookListScreen(projectId: 1))),
      );
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(FilledButton, 'New level book'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(OutlinedButton, 'Import CSV / Excel'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'New level book'));
      await tester.pumpAndSettle();

      // The create sheet opens directly (no intermediate action sheet).
      expect(sheetCreateButton(), findsOneWidget);
      expect(steps(), [AnalyticsValues.stepEmptyCreate]);
    });

    testWidgets('import button opens the import dialog', (tester) async {
      tallView(tester);
      await tester.pumpWidget(
        app(const Scaffold(body: FieldBookListScreen(projectId: 1))),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Import CSV / Excel'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(steps(), [AnalyticsValues.stepEmptyImport]);
    });
  });

  group('new level book sheet', () {
    testWidgets('blank title gets a default; missing start RL shows an error', (
      tester,
    ) async {
      tallView(tester);
      await tester.pumpWidget(
        app(const Scaffold(body: FieldBookListScreen(projectId: 1))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'New level book'));
      await tester.pumpAndSettle();

      // Default title is shown as the hint.
      expect(find.text('Level book 1'), findsOneWidget);

      await tester.tap(sheetCreateButton());
      await tester.pumpAndSettle();
      expect(find.text('Enter the start RL'), findsOneWidget);
      expect(createdBooks, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextField, 'Start RL (m) *'),
        '50.000',
      );
      await tester.pump();
      expect(find.text('Enter the start RL'), findsNothing);

      await tester.tap(sheetCreateButton());
      await tester.pumpAndSettle();

      expect(createdBooks, hasLength(1));
      expect(createdBooks.single.title, 'Level book 1');
      expect(createdBooks.single.startElevation, 50.0);
      // Lands in the editor of the new book.
      expect(find.byType(FieldBookEditScreen), findsOneWidget);
      expect(analytics.named(AnalyticsEvents.fieldbookCreated), hasLength(1));
      // Not opened by the first-book prompt: no onboarding step for it.
      expect(steps(), [AnalyticsValues.stepEmptyCreate]);
    });
  });

  group('new project → first level book', () {
    testWidgets('project detail opens the new level book sheet once', (
      tester,
    ) async {
      tallView(tester);
      await tester.pumpWidget(
        app(
          ProjectDetailScreen(
            project: Project(id: 1, name: 'Site A'),
            openNewFieldBook: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(sheetCreateButton(), findsOneWidget);
      expect(steps(), [AnalyticsValues.stepFirstFieldbookPrompt]);

      await tester.enterText(
        find.widgetWithText(TextField, 'Start RL (m) *'),
        '100',
      );
      await tester.tap(sheetCreateButton());
      await tester.pumpAndSettle();

      expect(createdBooks.single.title, 'Level book 1');
      expect(find.byType(FieldBookEditScreen), findsOneWidget);
      expect(steps(), [
        AnalyticsValues.stepFirstFieldbookPrompt,
        AnalyticsValues.stepFirstFieldbookCreated,
      ]);

      // Back in the project: the sheet does not reopen.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(sheetCreateButton(), findsNothing);
      expect(analytics.named(AnalyticsEvents.onboardingStep), hasLength(2));
    });

    testWidgets('project detail without the flag opens no sheet', (
      tester,
    ) async {
      tallView(tester);
      await tester.pumpWidget(
        app(ProjectDetailScreen(project: Project(id: 1, name: 'Site A'))),
      );
      await tester.pumpAndSettle();

      expect(sheetCreateButton(), findsNothing);
      expect(steps(), isEmpty);
    });

    testWidgets('creating a project goes straight into it', (tester) async {
      tallView(tester);
      await tester.pumpWidget(
        app(
          const ProjectListScreen(),
          extra: [
            projectListProvider.overrideWith(_AddingProjectListNotifier.new),
            purchaseControllerProvider.overrideWith(
              (ref) => PurchaseController(
                adSettingsRepository: _MemoryAdSettingsRepository(),
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create project'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Site name *'),
        'Bridge 3',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.byType(ProjectDetailScreen), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Bridge 3'), findsOneWidget);
      expect(sheetCreateButton(), findsOneWidget);
      expect(steps(), [AnalyticsValues.stepFirstFieldbookPrompt]);
    });
  });

  group('sample level book', () {
    testWidgets('home sample button opens the sample book in the editor', (
      tester,
    ) async {
      tallView(tester);
      measurements = _MemoryMeasurementRepository(
        SampleProjectService.buildMeasurements(fieldBookId: 5),
      );
      await tester.pumpWidget(
        app(
          const ProjectListScreen(),
          extra: [
            projectListProvider.overrideWith(_AddingProjectListNotifier.new),
            sampleProjectServiceProvider.overrideWithValue(
              _FakeSampleProjectService(),
            ),
            purchaseControllerProvider.overrideWith(
              (ref) => PurchaseController(
                adSettingsRepository: _MemoryAdSettingsRepository(),
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Try sample project'));
      await tester.pumpAndSettle();

      expect(find.byType(FieldBookEditScreen), findsOneWidget);
      expect(find.text('This is a sample level book'), findsOneWidget);
      expect(
        analytics.named(AnalyticsEvents.sampleFieldbookOpened),
        hasLength(1),
      );

      // Back goes to the sample project, where it can be found / deleted.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProjectDetailScreen), findsOneWidget);
    });

    testWidgets('sample guide is dismissible and replaces the hint', (
      tester,
    ) async {
      tallView(tester);
      measurements = _MemoryMeasurementRepository(
        SampleProjectService.buildMeasurements(fieldBookId: 1),
      );
      await tester.pumpWidget(app(_editor(showSampleGuide: true)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sample-guide')), findsOneWidget);
      expect(find.byKey(const ValueKey('next-step-hint')), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('sample-guide')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sample-guide')), findsNothing);
      expect(steps(), [AnalyticsValues.stepSampleGuideDismissed]);
      expect(hints.marked, isEmpty);
    });
  });

  group('editor next-step hint', () {
    Future<void> enterReading(
      WidgetTester tester,
      int row,
      String col,
      String value,
    ) async {
      await tester.enterText(find.byKey(ValueKey('cell-$row-$col')), value);
      await tester.pump();
    }

    testWidgets('appears once after three readings and can be closed', (
      tester,
    ) async {
      tallView(tester);
      await tester.pumpWidget(app(_editor()));
      await tester.pumpAndSettle();

      await enterReading(tester, 0, 'bs', '1.425');
      await enterReading(tester, 1, 'fs', '0.873');
      expect(find.byKey(const ValueKey('next-step-hint')), findsNothing);

      await enterReading(tester, 1, 'bs', '1.612');
      expect(find.byKey(const ValueKey('next-step-hint')), findsNothing);
      await enterReading(tester, 2, 'fs', '1.940');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('next-step-hint')), findsOneWidget);
      expect(find.text('Next: close the run'), findsOneWidget);
      // Marked seen as soon as it is shown: never repeated.
      expect(hints.marked, [OnboardingHintRepository.editorNextStepKey]);
      expect(steps(), [AnalyticsValues.stepEditorHintShown]);

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('next-step-hint')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('next-step-hint')), findsNothing);
      expect(steps(), [
        AnalyticsValues.stepEditorHintShown,
        AnalyticsValues.stepEditorHintDismissed,
      ]);

      // More readings do not bring it back.
      await enterReading(tester, 3, 'fs', '2.000');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('next-step-hint')), findsNothing);
      expect(hints.marked, hasLength(1));
    });

    testWidgets('not shown once seen', (tester) async {
      tallView(tester);
      hintPending = false;
      await tester.pumpWidget(app(_editor()));
      await tester.pumpAndSettle();

      await enterReading(tester, 0, 'bs', '1.425');
      await enterReading(tester, 1, 'fs', '0.873');
      await enterReading(tester, 1, 'bs', '1.612');
      await enterReading(tester, 2, 'fs', '1.940');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('next-step-hint')), findsNothing);
      expect(hints.marked, isEmpty);
    });

    testWidgets('not shown in a book that already had readings', (
      tester,
    ) async {
      tallView(tester);
      measurements = _MemoryMeasurementRepository(
        SampleProjectService.buildMeasurements(fieldBookId: 1),
      );
      await tester.pumpWidget(app(_editor()));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('next-step-hint')), findsNothing);
      expect(steps(), isEmpty);
    });

    testWidgets('Korean and Spanish text', (tester) async {
      tallView(tester);
      for (final (locale, title) in [
        (const Locale('ko'), '다음 단계: 폐합하기'),
        (const Locale('es'), 'Siguiente: cerrar el itinerario'),
      ]) {
        measurements = _MemoryMeasurementRepository([]);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              analyticsServiceProvider.overrideWithValue(analytics),
              measurementRepositoryProvider.overrideWithValue(measurements),
              fieldBookListProvider.overrideWith(
                () => _RecordingFieldBookNotifier(createdBooks),
              ),
              benchmarkListProvider.overrideWith(_EmptyBenchmarkNotifier.new),
              misclosureToleranceProvider.overrideWith(
                (ref) async => MisclosureTolerance.defaults,
              ),
              onboardingHintRepositoryProvider.overrideWithValue(hints),
              editorNextStepHintPendingProvider.overrideWith(
                (ref) async => true,
              ),
            ],
            child: MaterialApp(
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: _editor(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await enterReading(tester, 0, 'bs', '1.425');
        await enterReading(tester, 1, 'fs', '0.873');
        await enterReading(tester, 2, 'fs', '1.940');
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });
  });

  group('OnboardingHintRepository', () {
    test('a hint is unseen until marked', () async {
      sqfliteFfiInit();
      final helper = DatabaseHelper.instance;
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: helper.openDatabaseOptions(),
      );
      helper.setDatabaseForTesting(db);
      addTearDown(() async {
        helper.setDatabaseForTesting(null);
        await db.close();
      });

      final repo = OnboardingHintRepository();
      const key = OnboardingHintRepository.editorNextStepKey;
      expect(await repo.isSeen(key), isFalse);
      await repo.markSeen(key);
      expect(await repo.isSeen(key), isTrue);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        await container.read(editorNextStepHintPendingProvider.future),
        isFalse,
      );
    });

    test('a storage error counts as seen', () async {
      final container = ProviderContainer(
        overrides: [
          onboardingHintRepositoryProvider.overrideWithValue(
            _ThrowingHintRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(editorNextStepHintPendingProvider.future),
        isFalse,
      );
    });
  });
}

Widget _editor({bool showSampleGuide = false}) => FieldBookEditScreen(
  fieldBook: FieldBook(
    id: 1,
    projectId: 1,
    title: 'First book',
    date: DateTime(2026, 11, 29),
    startElevation: 100,
  ),
  projectId: 1,
  showSampleGuide: showSampleGuide,
);

class _MemoryMeasurementRepository extends MeasurementRepository {
  List<Measurement> stored;

  _MemoryMeasurementRepository(this.stored);

  @override
  Future<List<Measurement>> getByFieldBookId(int fieldBookId) async => stored;

  @override
  Future<void> replaceForFieldBook(
    int fieldBookId,
    List<Measurement> measurements, {
    double? startElevation,
  }) async {
    stored = measurements;
  }
}

class _MemoryHintRepository extends OnboardingHintRepository {
  final marked = <String>[];

  @override
  Future<bool> isSeen(String key) async => marked.contains(key);

  @override
  Future<void> markSeen(String key) async => marked.add(key);
}

class _ThrowingHintRepository extends OnboardingHintRepository {
  @override
  Future<bool> isSeen(String key) async => throw StateError('no db');
}

class _RecordingFieldBookNotifier extends FieldBookListNotifier {
  final List<FieldBook> created;

  _RecordingFieldBookNotifier(this.created);

  @override
  Future<List<FieldBook>> build(int projectId) async => const [];

  @override
  Future<int> addFieldBook(FieldBook fieldBook) async {
    created.add(fieldBook);
    return created.length;
  }
}

class _EmptyBenchmarkNotifier extends BenchmarkListNotifier {
  @override
  Future<List<BenchMark>> build(int projectId) async => const [];
}

class _AddingProjectListNotifier extends ProjectListNotifier {
  @override
  Future<List<Project>> build() async => const [];

  @override
  Future<Project> addProject(String name, String? description) async =>
      Project(id: 7, name: name, description: description);
}

class _FakeSampleProjectService extends SampleProjectService {
  @override
  Future<Project> createSampleProject({required AppLocalizations l10n}) async =>
      Project(id: 9, name: l10n.projectSampleName);

  @override
  Future<FieldBook?> sampleFieldBookOf(int projectId) async => FieldBook(
    id: 5,
    projectId: projectId,
    title: 'Sample level book (BM-1 loop)',
    date: DateTime(2026, 11, 29),
    startElevation: SampleProjectService.benchmarkElevation,
    closingMode: ClosingReferenceMode.loop,
  );
}

class _MemoryAdSettingsRepository extends AdSettingsRepository {
  @override
  Future<bool> areAdsRemoved() async => true;

  @override
  Future<void> setAdsRemoved(bool removed) async {}
}
