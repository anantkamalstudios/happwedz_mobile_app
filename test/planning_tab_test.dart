// Planning bottom-bar tab (2026-12-14): the five planning tools in one place,
// with the account-only ones asking a guest to sign in first.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/authservice.dart';
import 'package:happy_wedz/main.dart';
import 'package:happy_wedz/planning/planning_tab_screen.dart';

void main() {
  Future<void> pumpPlanning(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await AuthSession.instance.refresh();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: const PlanningTabScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('tools are Checklist, Budget, Guestlist, E-Invites, Wedding Website',
      () {
    expect(
      PlanningTabScreen.tools.map((t) => t.title).toList(),
      ['Checklist', 'Budget', 'Guestlist', 'E-Invites', 'Wedding Website'],
    );
    // E-Invites works for guests; the rest need an account.
    expect(
      PlanningTabScreen.tools
          .where((t) => t.signInReason == null)
          .map((t) => t.title),
      ['E-Invites'],
    );
  });

  testWidgets('renders every tool with its subtitle', (tester) async {
    await pumpPlanning(tester);
    expect(find.text('Planning'), findsOneWidget);
    for (final tool in PlanningTabScreen.tools) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('planning.${tool.key}')),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(tool.title), findsOneWidget);
      expect(find.text(tool.subtitle), findsOneWidget);
    }
  });

  for (final key in ['checklist', 'budget', 'guestlist', 'website']) {
    testWidgets('guest: $key asks to sign in, cancelling stays on Planning',
        (tester) async {
      await pumpPlanning(tester);
      final tool = PlanningTabScreen.tools.firstWhere((t) => t.key == key);
      final tile = find.byKey(ValueKey('planning.$key'));
      await tester.scrollUntilVisible(
        tile,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      // scrollUntilVisible stops once an edge shows; bring the whole tile in.
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text(tool.signInReason!), findsOneWidget);

      Navigator.of(tester.element(find.byType(SignInScreen))).pop(false);
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsNothing);
      expect(find.byType(PlanningTabScreen), findsOneWidget);
    });
  }
}
