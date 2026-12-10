import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/benchmark/data/benchmark_providers.dart';
import 'package:lv_book/features/benchmark/domain/benchmark.dart';
import 'package:lv_book/features/fieldbook/data/fieldbook_providers.dart';
import 'package:lv_book/features/fieldbook/data/fieldbook_repository.dart';
import 'package:lv_book/features/fieldbook/data/measurement_repository.dart';
import 'package:lv_book/features/fieldbook/domain/fieldbook.dart';
import 'package:lv_book/features/fieldbook/domain/measurement.dart';
import 'package:lv_book/features/fieldbook/domain/misclosure.dart';
import 'package:lv_book/features/fieldbook/presentation/fieldbook_edit_screen.dart';
import 'package:lv_book/features/project/data/sample_project_service.dart';
import 'package:lv_book/features/settings/misclosure_tolerance_repository.dart';
import 'package:lv_book/l10n/l10n.dart';

void main() {
  late _FakeFieldBookRepository fieldBookRepo;

  setUp(() => fieldBookRepo = _FakeFieldBookRepository());

  // Sample loop: final RL 100.001 on 100.000, E = +1 mm over 3 setups.
  Widget editor({
    required Locale locale,
    bool distribute = false,
    bool showDesign = false,
    ClosingReferenceMode closing = ClosingReferenceMode.loop,
    MisclosureTolerance tolerance = MisclosureTolerance.defaults,
  }) {
    return ProviderScope(
      overrides: [
        measurementRepositoryProvider.overrideWithValue(
          _FakeMeasurementRepository(
            SampleProjectService.buildMeasurements(fieldBookId: 1),
          ),
        ),
        fieldBookRepositoryProvider.overrideWithValue(fieldBookRepo),
        fieldBookListProvider.overrideWith(_StubFieldBookNotifier.new),
        benchmarkListProvider.overrideWith(_StubBenchmarkNotifier.new),
        misclosureToleranceProvider.overrideWith((ref) async => tolerance),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: FieldBookEditScreen(
          fieldBook: FieldBook(
            id: 1,
            projectId: 1,
            title: 'Loop',
            date: DateTime(2026, 11, 27),
            startElevation: 100,
            closingMode: closing,
            showDesignLevel: showDesign,
            distributeMisclosure: distribute,
          ),
          projectId: 1,
        ),
      ),
    );
  }

  void useNarrowPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(ValueKey(key))).data!;

  testWidgets('off by default: no columns, no note', (tester) async {
    useNarrowPhone(tester);
    await tester.pumpWidget(editor(locale: const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('Corr.'), findsNothing);
    expect(find.text('Adj. RL'), findsNothing);
    expect(
      find.byKey(const ValueKey('misclosure-adjustment-note')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('adjusted-table-scroll')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toggle next to the tolerance shows the columns (en, 360 px)', (
    tester,
  ) async {
    useNarrowPhone(tester);
    await tester.pumpWidget(editor(locale: const Locale('en')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('misclosure-adjustment-switch'));
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Distribute misclosure'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(fieldBookRepo.savedFlags.single.distributeMisclosure, isTrue);
    await tester.tap(find.text('Review')); // collapse the panel
    await tester.pumpAndSettle();

    expect(find.text('Corr.'), findsOneWidget);
    expect(find.text('Adj. RL'), findsOneWidget);
    // 360 px is narrower than the widened table: it scrolls horizontally.
    expect(find.byKey(const ValueKey('adjusted-table-scroll')), findsOneWidget);
    expect(textOf(tester, 'cell-0-correction'), '0.000');
    expect(textOf(tester, 'cell-2-correction'), '−0.001');
    expect(textOf(tester, 'cell-2-adjusted'), '100.223');
    expect(textOf(tester, 'cell-5-correction'), '−0.001');
    expect(textOf(tester, 'cell-5-adjusted'), '100.000');
    // Empty rows below the run stay blank.
    expect(textOf(tester, 'cell-6-correction'), '');
    expect(
      textOf(tester, 'misclosure-adjustment-note'),
      'Misclosure +1 mm distributed equally over 3 setups',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Korean labels and note; design columns still fit', (
    tester,
  ) async {
    useNarrowPhone(tester);
    await tester.pumpWidget(
      editor(locale: const Locale('ko'), distribute: true, showDesign: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('보정량'), findsOneWidget);
    expect(find.text('조정표고'), findsOneWidget);
    expect(find.text('계획고'), findsOneWidget);
    expect(find.byKey(const ValueKey('design-table-scroll')), findsOneWidget);
    expect(
      textOf(tester, 'misclosure-adjustment-note'),
      '폐합오차 +1 mm를 설치 횟수(3회)에 비례 배분',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('outside the tolerance: blank cells and the reason', (
    tester,
  ) async {
    useNarrowPhone(tester);
    await tester.pumpWidget(
      editor(
        locale: const Locale('ko'),
        distribute: true,
        tolerance: const MisclosureTolerance.fixed(0.5),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('보정량'), findsOneWidget);
    expect(textOf(tester, 'cell-5-correction'), '');
    expect(textOf(tester, 'cell-5-adjusted'), '');
    expect(textOf(tester, 'misclosure-adjustment-note'), '허용오차 초과 — 배분하지 않음');
    expect(tester.takeException(), isNull);
  });

  testWidgets('no closing reference: no adjustment UI', (tester) async {
    useNarrowPhone(tester);
    await tester.pumpWidget(
      editor(
        locale: const Locale('en'),
        distribute: true,
        closing: ClosingReferenceMode.none,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Corr.'), findsNothing);
    expect(
      find.byKey(const ValueKey('misclosure-adjustment-note')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}

class _FakeMeasurementRepository extends MeasurementRepository {
  final List<Measurement> initial;

  _FakeMeasurementRepository(this.initial);

  @override
  Future<List<Measurement>> getByFieldBookId(int fieldBookId) async => initial;

  @override
  Future<void> replaceForFieldBook(
    int fieldBookId,
    List<Measurement> measurements, {
    double? startElevation,
  }) async {}
}

class _FakeFieldBookRepository extends FieldBookRepository {
  final savedFlags = <FieldBook>[];

  @override
  Future<int> updateDistributeMisclosure(FieldBook fieldBook) async {
    savedFlags.add(fieldBook);
    return 1;
  }
}

class _StubFieldBookNotifier extends FieldBookListNotifier {
  @override
  Future<List<FieldBook>> build(int projectId) async => const [];
}

class _StubBenchmarkNotifier extends BenchmarkListNotifier {
  @override
  Future<List<BenchMark>> build(int projectId) async => const [];
}
