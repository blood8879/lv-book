import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_book/features/quickmemo/presentation/quick_memo_fab.dart';

void main() {
  testWidgets('a modal bottom sheet hides the quick memo FAB', (tester) async {
    final controller = QuickMemoFabController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [controller],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => const SizedBox(height: 200, child: Text('sheet')),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    expect(controller.visible, isTrue);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(controller.visible, isFalse);
    Navigator.of(tester.element(find.text('sheet'))).pop();
    await tester.pumpAndSettle();
    expect(controller.visible, isTrue);
  });
}
