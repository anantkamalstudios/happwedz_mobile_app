// Flight search — "Popular routes" (flightApi.js `getPopularRoutes`,
// `GET /Flight_booking/popular-routes`).
//
// Live check 2026-12-12: the endpoint answers 404 "Route not found" and no
// website page calls it, so the shape is unknown. These pin down that the
// form shows nothing (and does not break) while it 404s, and fills From/To
// from a chip once it returns routes in any of the plausible shapes.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/core/core.dart';
import 'package:happy_wedz/honeymoon/data/honeymoon_api.dart';
import 'package:happy_wedz/honeymoon/ui/flight_results_page.dart';

MockClient _client({required int status, Object? body, List<Uri>? sink}) =>
    MockClient((req) async {
      sink?.add(req.url);
      if (req.url.path.endsWith('/Flight_booking/popular-routes')) {
        return http.Response(
          jsonEncode(body ?? {'success': false, 'message': 'Route not found'}),
          status,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });

Future<void> _pumpForm(WidgetTester tester, HoneymoonApi api) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(360, 1400);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: FlightSearchForm(api: api),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlightSearchForm.debugResetPopularRoutes();
  });

  group('parsePopularRoutes', () {
    test('nested airport objects under data', () {
      final routes = HoneymoonApi.parsePopularRoutes({
        'success': true,
        'data': [
          {
            'from': {
              'code': 'DEL',
              'name': 'Indira Gandhi Intl',
              'city': 'Delhi',
            },
            'to': {'iata': 'GOI', 'city': 'Goa'},
          },
        ],
      });
      expect(routes, hasLength(1));
      expect(routes.single.from.code, 'DEL');
      expect(routes.single.from.city, 'Delhi');
      expect(routes.single.to.code, 'GOI');
      expect(routes.single.to.name, 'Goa'); // no name: falls back to city
    });

    test('flat fields, camelCase and snake_case', () {
      final routes = HoneymoonApi.parsePopularRoutes({
        'routes': [
          {
            'fromCode': 'bom',
            'fromCity': 'Mumbai',
            'toCode': 'MLE',
            'toCity': 'Male',
          },
          {'origin_code': 'BLR', 'destination_code': 'DPS'},
          {'from': 'DEL', 'to': 'SXR'},
        ],
      });
      expect(routes.map((r) => '${r.from.code}-${r.to.code}'), [
        'BOM-MLE',
        'BLR-DPS',
        'DEL-SXR',
      ]);
      expect(routes.first.from.name, 'Mumbai');
      expect(routes[1].from.name, 'BLR');
    });

    test('a "DEL-BOM" route string, a bare list, and junk', () {
      final routes = HoneymoonApi.parsePopularRoutes([
        {'route': 'DEL-BOM'},
        {'route': 'ccu to ixb'},
        {'route': 'DEL-BOM'}, // duplicate
        {'from': 'Delhi', 'to': 'Goa'}, // city names, not codes
        {'from': 'DEL', 'to': 'DEL'}, // same airport
        'nonsense',
      ]);
      expect(routes.map((r) => '${r.from.code}-${r.to.code}'), [
        'DEL-BOM',
        'CCU-IXB',
      ]);
    });

    test('the live 404 body parses to nothing', () {
      expect(
        HoneymoonApi.parsePopularRoutes({
          'success': false,
          'message': 'Route not found',
        }),
        isEmpty,
      );
    });
  });

  group('fetchPopularRoutes', () {
    test('GETs /Flight_booking/popular-routes', () async {
      final seen = <Uri>[];
      final api = HoneymoonApi(
        client: _client(
          status: 200,
          sink: seen,
          body: {
            'success': true,
            'data': [
              {'from': 'DEL', 'to': 'GOI'},
            ],
          },
        ),
      );
      final routes = await api.fetchPopularRoutes();
      expect(
        seen.single.toString(),
        'https://api.happywedz.com/Flight_booking/popular-routes',
      );
      expect(routes.single.to.code, 'GOI');
    });

    test('the live 404 is an exception the form swallows', () async {
      final api = HoneymoonApi(client: _client(status: 404));
      await expectLater(
        api.fetchPopularRoutes(),
        throwsA(isA<HoneymoonApiException>()),
      );
    });
  });

  group('FlightSearchForm', () {
    testWidgets('no chips while the endpoint 404s', (tester) async {
      await _pumpForm(tester, HoneymoonApi(client: _client(status: 404)));
      expect(find.byKey(const ValueKey('flight.popularRoutes')), findsNothing);
      expect(find.text('Search Flights'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a chip fills From and To', (tester) async {
      await _pumpForm(
        tester,
        HoneymoonApi(
          client: _client(
            status: 200,
            body: {
              'success': true,
              'data': [
                {
                  'from': {
                    'code': 'DEL',
                    'name': 'Delhi Indira Gandhi Intl',
                    'city': 'Delhi',
                  },
                  'to': {'code': 'GOI', 'name': 'Goa Dabolim', 'city': 'Goa'},
                },
                {'from': 'BOM', 'to': 'MLE'},
              ],
            },
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('flight.popularRoutes')),
        findsOneWidget,
      );
      expect(find.text('Popular routes'), findsOneWidget);
      expect(find.text('DEL → GOI'), findsOneWidget);
      expect(find.text('BOM → MLE'), findsOneWidget);

      await tester.tap(find.text('DEL → GOI'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('DEL · Delhi Indira Gandhi Intl'), findsOneWidget);
      expect(find.text('GOI · Goa Dabolim'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chips are hidden for multi-city', (tester) async {
      await _pumpForm(
        tester,
        HoneymoonApi(
          client: _client(
            status: 200,
            body: [
              {'from': 'BOM', 'to': 'MLE'},
            ],
          ),
        ),
      );
      expect(find.text('BOM → MLE'), findsOneWidget);
      await tester.tap(find.text('Multi-city'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('BOM → MLE'), findsNothing);
    });
  });
}
