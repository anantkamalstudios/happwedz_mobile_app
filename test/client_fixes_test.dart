// Client corrections list (2026-12-11): hotels outside India and cabs that
// the supplier used to filter away.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/honeymoon/data/honeymoon_api.dart';
import 'package:happy_wedz/honeymoon/models/cab_models.dart';
import 'package:happy_wedz/honeymoon/models/honeymoon_models.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('hotel suggestions', () {
    test('no country filter by default, so Dubai can be found', () async {
      final sent = <http.Request>[];
      final api = HoneymoonApi(
        client: MockClient((req) async {
          sent.add(req);
          return http.Response(jsonEncode({'suggestions': []}), 200);
        }),
      );
      await api.suggestHotels('Dubai');
      expect(sent.single.url.path, endsWith('/hotels/suggestions'));
      expect(sent.single.url.queryParameters.containsKey('selectedCountry'), isFalse);
      expect(sent.single.url.queryParameters['keyword'], 'Dubai');
    });

    test('an explicit country is still passed through', () async {
      final sent = <http.Request>[];
      final api = HoneymoonApi(
        client: MockClient((req) async {
          sent.add(req);
          return http.Response(jsonEncode({'suggestions': []}), 200);
        }),
      );
      await api.suggestHotels('Goa', country: 'INDIA');
      expect(sent.single.url.queryParameters['selectedCountry'], 'INDIA');
    });
  });

  group('cab capacity', () {
    List<CabQuote> quotes(List<Map<String, dynamic>> groups) => CabQuote.flatten(groups);

    test("the quote's own counts win over the class catalogue", () {
      final q = quotes([
        {
          'vehicleType': 'MINIVAN',
          'label': 'Standard Minivan',
          'paxCapacity': 4,
          'luggageCapacity': 3,
          'quotes': [
            {
              'quotationId': 'Q1',
              'fareBreakup': {'totalFare': 1000, 'totalTax': 50},
              'paxCount': 5,
              'luggageCount': 2,
            },
          ],
        },
      ]).single;
      expect(q.seats, 5);
      expect(q.luggage, 2);
    });

    test('unknown luggage never hides a car', () {
      final q = quotes([
        {
          'vehicleType': 'SEDAN',
          'label': 'Sedan',
          'quotes': [
            {
              'quotationId': 'Q1',
              'fareBreakup': {'totalFare': 1000, 'totalTax': 50},
              'paxCount': 4,
            },
          ],
        },
      ]).single;
      expect(q.luggage, -1);
      expect(cabFits(q, passengers: 4, bags: 3), isTrue);
      expect(cabFits(q, passengers: 5, bags: 0), isFalse);
    });

    test('a car with room for exactly the group fits', () {
      final q = quotes([
        {
          'vehicleType': 'MINIVAN',
          'label': 'Minivan',
          'quotes': [
            {
              'quotationId': 'Q1',
              'fareBreakup': {'totalFare': 1000, 'totalTax': 50},
              'paxCount': 5,
              'luggageCount': 2,
            },
          ],
        },
      ]).single;
      expect(cabFits(q, passengers: 5, bags: 2), isTrue);
      expect(cabFits(q, passengers: 5, bags: 3), isFalse);
    });
  });
}
