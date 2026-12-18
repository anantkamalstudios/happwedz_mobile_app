import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_wedz/core/core.dart';

/// Device test 2026-12-12: closing a date picker / dialog focused the text
/// field from before it opened again, so the keyboard popped back up.
void main() {
  Future<FocusNode> pumpForm(WidgetTester tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [UnfocusOnPushObserver()],
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextField(focusNode: node),
                ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (c) => AlertDialog(
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return node;
  }

  testWidgets('a field focused when a dialog opens stays unfocused after it '
      'closes', (tester) async {
    final node = await pumpForm(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(node.hasFocus, isTrue);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(node.hasFocus, isFalse);
  });

  testWidgets('primaryFocus.unfocus() also keeps the field from coming back',
      (tester) async {
    final node = await pumpForm(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(node.hasFocus, isFalse);
  });
}
