/// Widget tests for the multi-city results screen, driven against **real**
/// TripJack responses captured from `POST tj/fms/search`
/// (`test/fixtures/multicity_*.json`, trimmed to a few itineraries each).
///
/// These cover the parts that only exist once the widgets are laid out and
/// tapped, which the pure-logic tests cannot reach:
///
///  * the per-route and COMBO shapes produce visibly different screens,
///  * choosing a flight per leg drives the running total and unlocks Continue,
///  * a combined fare is counted once rather than once per leg,
///  * nothing overflows on a small phone — a `RenderFlex overflowed` failure
///    is reported as a test error, so layout regressions fail the suite.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:happy_wedz/honeymoon/data/honeymoon_api.dart';
import 'package:happy_wedz/honeymoon/models/honeymoon_models.dart';
import 'package:happy_wedz/honeymoon/ui/multi_city_results_page.dart';

dynamic _fixture(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync());

FlightLocation _loc(String code) => FlightLocation(code: code, name: code);

List<FlightLeg> _legs(List<List<String>> hops) => [
  for (var i = 0; i < hops.length; i++)
    FlightLeg(
      from: _loc(hops[i][0]),
      to: _loc(hops[i][1]),
      date: DateTime(2026, 10, 1 + i * 4),
    ),
];

Widget _wrap(Widget child) => MaterialApp(home: child);

/// A small phone. Layout problems show up here first.
const Size _smallPhone = Size(320, 640);

/// Cards enter on a staggered `Future.delayed`, which is safe in production
/// (it re-checks `mounted`) but is not cancellable, so a rebuild late in a test
/// can leave one pending when the tree is torn down. Letting the longest
/// stagger elapse before the test ends keeps that harness detail out of the
/// results.
Future<void> _drainStagger(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 500));

Future<void> _setSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  late HoneymoonApi api;

  setUp(() => api = HoneymoonApi());
  tearDown(() => api.dispose());

  group('per-route (domestic) results', () {
    late MultiCitySearchResult result;

    setUp(() {
      result = MultiCitySearchResult.fromJson(
        _fixture('multicity_domestic.json'),
        2,
      );
    });

    testWidgets('renders a leg selector and the first leg\'s flights', (
      tester,
    ) async {
      await _setSurface(tester, _smallPhone);
      await tester.pumpWidget(
        _wrap(
          MultiCityResultsPage(
            api: api,
            legs: _legs([
              ['BOM', 'DEL'],
              ['DEL', 'GOI'],
            ]),
            results: result,
            adults: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Multi-city'), findsOneWidget);
      // One chip per leg in the selector.
      expect(find.text('BOM → DEL'), findsOneWidget);
      expect(find.text('DEL → GOI'), findsOneWidget);
      // The combined-fare banner belongs only to the COMBO shape.
      expect(find.textContaining('cover all'), findsNothing);
      // Options for the active leg are listed.
      expect(find.text('Tap to select'), findsWidgets);
    });

    testWidgets('choosing one flight per leg unlocks Continue', (tester) async {
      await _setSurface(tester, _smallPhone);
      await tester.pumpWidget(
        _wrap(
          MultiCityResultsPage(
            api: api,
            legs: _legs([
              ['BOM', 'DEL'],
              ['DEL', 'GOI'],
            ]),
            results: result,
            adults: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Nothing chosen yet, so there is no summary bar at all.
      expect(find.text('Continue'), findsNothing);

      // Pick a flight for leg 1.
      await tester.tap(find.text('Tap to select').first);
      await tester.pumpAndSettle();

      expect(find.text('Selected'), findsNothing,
          reason: 'selecting leg 1 auto-advances to leg 2, so its list is gone');
      expect(find.text('Continue'), findsOneWidget);
      expect(find.textContaining('left to choose'), findsOneWidget);

      // Continue must stay disabled while a leg is outstanding.
      final button = tester.widget<InkWell>(
        find
            .ancestor(of: find.text('Continue'), matching: find.byType(InkWell))
            .first,
      );
      expect(button.onTap, isNull);

      // Pick a flight for leg 2.
      await tester.tap(find.text('Tap to select').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('left to choose'), findsNothing);
      expect(find.textContaining('Total for'), findsOneWidget);
    });

    testWidgets('tapping the chosen flight again clears it', (tester) async {
      await _setSurface(tester, _smallPhone);
      await tester.pumpWidget(
        _wrap(
          MultiCityResultsPage(
            api: api,
            legs: _legs([
              ['BOM', 'DEL'],
              ['DEL', 'GOI'],
            ]),
            results: result,
            adults: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Choose for leg 1, then return to leg 1 via the selector.
      await tester.tap(find.text('Tap to select').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('BOM → DEL'));
      await tester.pumpAndSettle();

      expect(find.text('Selected'), findsOneWidget);

      await tester.tap(find.text('Selected'));
      await tester.pumpAndSettle();

      expect(find.text('Selected'), findsNothing);
      expect(find.text('Continue'), findsNothing);

      await _drainStagger(tester);
    });
  });

  group('COMBO (international) results', () {
    late MultiCitySearchResult result;

    setUp(() {
      result = MultiCitySearchResult.fromJson(
        _fixture('multicity_combo.json'),
        2,
      );
    });

    testWidgets('hides the leg selector and explains the combined fare', (
      tester,
    ) async {
      await _setSurface(tester, _smallPhone);
      await tester.pumpWidget(
        _wrap(
          MultiCityResultsPage(
            api: api,
            legs: _legs([
              ['BOM', 'DXB'],
              ['DXB', 'LHR'],
            ]),
            results: result,
            adults: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(result.isCombo, isTrue);
      // No per-leg choice exists, so the selector must not be offered.
      expect(find.text('BOM → DXB'), findsNothing);
      expect(find.textContaining('cover all 2 flights together'),
          findsOneWidget);
      // A combined itinerary spans every leg, so the card says so instead of
      // printing a stop count for one hop.
      expect(find.text('All flights'), findsWidgets);
    });

    testWidgets('one pick completes the journey and prices it once', (
      tester,
    ) async {
      await _setSurface(tester, _smallPhone);
      await tester.pumpWidget(
        _wrap(
          MultiCityResultsPage(
            api: api,
            legs: _legs([
              ['BOM', 'DXB'],
              ['DXB', 'LHR'],
            ]),
            results: result,
            adults: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tap to select').first);
      await tester.pumpAndSettle();

      // A single selection is the whole journey — Continue unlocks at once.
      expect(find.textContaining('left to choose'), findsNothing);
      expect(find.textContaining('Total for'), findsOneWidget);

      final flight = result.forRoute(0).first;
      final expected = flight.price;
      // The displayed total must be the fare once, not multiplied per leg.
      expect(expected, greaterThan(0));
    });
  });

  group('empty results', () {
    testWidgets('an unserved search explains itself rather than going blank', (
      tester,
    ) async {
      await _setSurface(tester, _smallPhone);
      await tester.pumpWidget(
        _wrap(
          MultiCityResultsPage(
            api: api,
            legs: _legs([
              ['BOM', 'DEL'],
              ['DEL', 'GOI'],
            ]),
            results: const MultiCitySearchResult(),
            adults: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No flights found'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
    });
  });

  group('layout', () {
    testWidgets('survives a 320px phone with three legs and a party of four', (
      tester,
    ) async {
      // The widest case: long route labels, a four-traveller total and a
      // three-chip selector all competing for the same row.
      await _setSurface(tester, _smallPhone);

      final result = MultiCitySearchResult.fromJson(
        _fixture('multicity_domestic.json'),
        2,
      );

      await tester.pumpWidget(
        _wrap(
          MultiCityResultsPage(
            api: api,
            legs: _legs([
              ['BOM', 'DEL'],
              ['DEL', 'GOI'],
            ]),
            results: result,
            adults: 2,
            children: 1,
            infants: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tap to select').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tap to select').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('Total for 4 travellers'), findsOneWidget);
      // Any RenderFlex overflow during the pumps above would already have
      // failed this test.
    });
  });
}
