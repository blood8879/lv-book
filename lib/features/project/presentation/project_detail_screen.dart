import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/l10n.dart';
import '../../analytics/analytics_events.dart';
import '../../analytics/analytics_providers.dart';
import '../domain/project.dart';
import '../../benchmark/presentation/benchmark_list_screen.dart';
import '../../fieldbook/presentation/fieldbook_list_screen.dart';

class ProjectDetailScreen extends ConsumerStatefulWidget {
  final Project project;

  /// Opens the "New level book" sheet once on arrival (right after the
  /// project was created), so the next step needs no searching.
  final bool openNewFieldBook;

  const ProjectDetailScreen({
    super.key,
    required this.project,
    this.openNewFieldBook = false,
  });

  @override
  ConsumerState<ProjectDetailScreen> createState() =>
      _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends ConsumerState<ProjectDetailScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.openNewFieldBook) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(analyticsServiceProvider).logEvent(
          AnalyticsEvents.onboardingStep,
          {AnalyticsParams.step: AnalyticsValues.stepFirstFieldbookPrompt},
        );
        showNewFieldBookSheet(
          context,
          ref,
          projectId: widget.project.id!,
          firstBookPrompt: true,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final project = widget.project;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(project.name),
          bottom: TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.description_outlined),
                text: context.l10n.projectDetailTabLevelBooks,
              ),
              Tab(
                icon: const Icon(Icons.pin_drop_outlined),
                text: context.l10n.projectDetailTabBenchmarks,
              ),
            ],
          ),
        ),
        body: Container(
          color: colors.paper,
          child: TabBarView(
            children: [
              FieldBookListScreen(projectId: project.id!),
              BenchmarkListScreen(projectId: project.id!),
            ],
          ),
        ),
      ),
    );
  }
}
