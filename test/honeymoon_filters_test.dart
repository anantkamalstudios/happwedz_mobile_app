/// Tests for the two filter engines ported from the web client
/// (`src/utils/flightFilters.js` and the hotel filtering in
/// `HotelbedsHotelsPage.jsx`).
///
/// These are the pieces most worth pinning down: they are pure translations of
/// JavaScript, they decide what a traveller is allowed to see, and a subtle
/// mistranslation (a per-adult fare read as a party total, an "any of" match
/// implemented as "all of") produces a plausible-looking but wrong list rather
/// than a crash.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:happy_wedz/honeymoon/data/flight_filters.dart';
import 'package:happy_wedz/honeymoon/data/hotel_filters.dart';
import 'package:happy_wedz/honeymoon/models/honeymoon_models.dart';

// ---------------------------------------------------------------------------
// Builders — shaped like real TripJack payloads, trimmed to what filters read.
// ---------------------------------------------------------------------------

Map<String, dynamic> _segment({
  required String airlineCode,
  required String airlineName,
  required String from,
  required String to,
  required String departAt,
  required String arriveAt,
  String flightNumber = '100',
  String fromTerminal = '',
  String toTerminal = '',
  int duration = 120,
  int connectionMinutes = 0,
}) => {
  'fD': {
    'aI': {'code': airlineCode, 'name': airlineName},
    'fN': flightNumber,
  },
  'da': {
    'code': from,
    'name': '$from Airport',
    'city': from,
    if (fromTerminal.isNotEmpty) 'terminal': fromTerminal,
  },
  'aa': {
    'code': to,
    'name': '$to Airport',
    'city': to,
    if (toTerminal.isNotEmpty) 'terminal': toTerminal,
  },
  'dt': departAt,
  'at': arriveAt,
  'duration': duration,
  'cT': connectionMinutes,
};

Map<String, dynamic> _fare({
  required String id,
  required double adultTotal,
  double? childTotal,
  double? infantTotal,
  String identifier = 'PUBLISHED',
  bool refundable = true,
  String baggage = '15 Kg',
}) => {
  'id': id,
  'fareIdentifier': identifier,
  'fd': {
    'ADULT': {
      'fC': {'TF': adultTotal},
      'rT': refundable ? 1 : 0,
      'bI': {'iB': baggage},
      'cc': 'ECONOMY',
    },
    if (childTotal != null)
      'CHILD': {
        'fC': {'TF': childTotal},
        'rT': refundable ? 1 : 0,
        'bI': {'iB': baggage},
      },
    if (infantTotal != null)
      'INFANT': {
        'fC': {'TF': infantTotal},
        'rT': refundable ? 1 : 0,
      },
  },
};

FlightResult _flight({
  required List<Map<String, dynamic>> segments,
  required List<Map<String, dynamic>> fares,
}) => FlightResult.fromTripJack({'sI': segments, 'totalPriceList': fares});

/// BOM→DEL non-stop on 6E, departs 08:00, ₹5,000/adult.
FlightResult get _nonStopMorning => _flight(
  segments: [
    _segment(
      airlineCode: '6E',
      airlineName: 'IndiGo',
      from: 'BOM',
      to: 'DEL',
      departAt: '2026-10-01T08:00',
      arriveAt: '2026-10-01T10:00',
      fromTerminal: 'Terminal 2',
      duration: 120,
    ),
  ],
  fares: [_fare(id: 'f1', adultTotal: 5000)],
);

/// BOM→BLR→DEL one stop on AI, departs 20:00, ₹3,000/adult, non-refundable,
/// no checked bag.
FlightResult get _oneStopEvening => _flight(
  segments: [
    _segment(
      airlineCode: 'AI',
      airlineName: 'Air India',
      from: 'BOM',
      to: 'BLR',
      departAt: '2026-10-01T20:00',
      arriveAt: '2026-10-01T21:30',
      duration: 90,
      connectionMinutes: 60,
    ),
    _segment(
      airlineCode: 'AI',
      airlineName: 'Air India',
      from: 'BLR',
      to: 'DEL',
      departAt: '2026-10-01T22:30',
      arriveAt: '2026-10-02T00:30',
      duration: 120,
    ),
  ],
  fares: [
    _fare(
      id: 'f2',
      adultTotal: 3000,
      refundable: false,
      baggage: '0 Kg',
    ),
  ],
);

/// PNQ→DEL non-stop — a nearby origin the search did not ask for.
FlightResult get _nearbyOrigin => _flight(
  segments: [
    _segment(
      airlineCode: '6E',
      airlineName: 'IndiGo',
      from: 'PNQ',
      to: 'DEL',
      departAt: '2026-10-01T09:00',
      arriveAt: '2026-10-01T11:00',
      duration: 120,
    ),
  ],
  fares: [_fare(id: 'f3', adultTotal: 4000)],
);

HotelResult _hotel({
  required String id,
  required String name,
  double star = 4,
  double price = 5000,
  String propertyType = 'Hotel',
  String mealBasis = 'Room Only',
  bool refundable = true,
  List<String> amenities = const ['Wifi', 'Pool'],
}) => HotelResult(
  id: id,
  name: name,
  starRating: star,
  price: price,
  propertyType: propertyType,
  mealBasis: mealBasis,
  isRefundable: refundable,
  facilities: amenities,
);

void main() {
  group('flight fare pricing', () {
    test('prices a fare for the whole party, not one adult', () {
      final fare = _fare(
        id: 'f',
        adultTotal: 5000,
        childTotal: 4000,
        infantTotal: 500,
      );

      expect(farePrice(fare, const PaxCounts()), 5000);
      expect(
        farePrice(fare, const PaxCounts(adults: 2)),
        10000,
        reason: 'a couple pays twice the adult fare',
      );
      expect(
        farePrice(fare, const PaxCounts(adults: 2, children: 1, infants: 1)),
        5000 * 2 + 4000 + 500,
      );
    });

    test('falls back to the adult fare for a missing passenger type', () {
      // Suppliers routinely omit the CHILD block and expect the adult amount.
      final fare = _fare(id: 'f', adultTotal: 5000);
      expect(farePrice(fare, const PaxCounts(adults: 1, children: 1)), 10000);
    });

    test('tripBestPrice picks the cheapest fare on the trip', () {
      final trip = {
        'sI': [
          _segment(
            airlineCode: '6E',
            airlineName: 'IndiGo',
            from: 'BOM',
            to: 'DEL',
            departAt: '2026-10-01T08:00',
            arriveAt: '2026-10-01T10:00',
          ),
        ],
        'totalPriceList': [
          _fare(id: 'a', adultTotal: 7000),
          _fare(id: 'b', adultTotal: 4500),
        ],
      };
      expect(tripBestPrice(trip, const PaxCounts(adults: 2)), 9000);
    });
  });

  group('flight facets', () {
    test('describes stops, airlines, times and price band', () {
      final facets = deriveFacets([_nonStopMorning, _oneStopEvening]);

      expect(facets, isNotNull);
      expect(facets!.priceMin, 3000);
      expect(facets.priceMax, 5000);

      expect(
        facets.stops.map((s) => s.value).toSet(),
        {'0', '1'},
        reason: 'one non-stop and one single-stop trip',
      );
      expect(
        facets.airlines.map((a) => a.value).toSet(),
        {'6E', 'AI'},
      );
      expect(
        facets.departureSlots.map((s) => s.value).toSet(),
        {'06-12', '18-24'},
      );
      expect(
        facets.baggageCount,
        1,
        reason: 'only the non-stop fare carries a checked bag',
      );
      expect(
        facets.cancellationTypes.map((c) => c.value).toSet(),
        {'REFUNDABLE', 'NON_REFUNDABLE'},
      );
    });

    test('returns null for an empty result set', () {
      expect(deriveFacets(const []), isNull);
    });
  });

  group('flight filtering', () {
    final all = [_nonStopMorning, _oneStopEvening, _nearbyOrigin];

    test('no filters keeps everything', () {
      expect(filterFlights(all, FlightFilters.empty).length, 3);
    });

    test('stops filter uses the bucketed stop count', () {
      final result = filterFlights(all, const FlightFilters(stops: {0}));
      expect(result.length, 2);
      expect(result.every((f) => f.stops == 0), isTrue);
    });

    test('airline filter matches the operating carrier', () {
      final result = filterFlights(all, const FlightFilters(airlines: {'AI'}));
      expect(result.length, 1);
      expect(result.single.airlineCode, 'AI');
    });

    test('departure slot filter reads local departure time', () {
      final morning = filterFlights(
        all,
        const FlightFilters(departureTime: {'06-12'}),
      );
      expect(morning.length, 2);

      final evening = filterFlights(
        all,
        const FlightFilters(departureTime: {'18-24'}),
      );
      expect(evening.single.airlineCode, 'AI');
    });

    test('hide nearby airports drops endpoints outside the search', () {
      final result = filterFlights(
        all,
        const FlightFilters(hideNearbyAirports: true),
        searchFrom: 'BOM',
        searchTo: 'DEL',
      );
      expect(result.length, 2);
      expect(
        result.every((f) => f.fromCode == 'BOM'),
        isTrue,
        reason: 'the PNQ departure is not one of the searched airports',
      );
    });

    test('baggage filter keeps only fares with a checked bag', () {
      final result = filterFlights(
        all,
        const FlightFilters(baggageOnly: true),
      );
      expect(result.map((f) => f.airlineCode), isNot(contains('AI')));
    });

    test('price bounds are evaluated per party, not per adult', () {
      // The cheapest trip is ₹3,000/adult — ₹6,000 for a couple. A ₹5,000 cap
      // must therefore exclude it once two adults are travelling.
      const pax = PaxCounts(adults: 2);

      final underFiveK = filterFlights(
        all,
        const FlightFilters(priceMax: 5000),
        pax: pax,
      );
      expect(underFiveK, isEmpty);

      final underSevenK = filterFlights(
        all,
        const FlightFilters(priceMax: 7000),
        pax: pax,
      );
      expect(underSevenK.length, 1);
      expect(underSevenK.single.airlineCode, 'AI');
    });

    test('terminal filter only constrains its own direction', () {
      // A departure-terminal selection must not be tested against arrivals.
      final result = filterFlights(
        all,
        const FlightFilters(terminals: {'DEP|BOM|Terminal 2'}),
      );
      expect(result.length, 1);
      expect(result.single.airlineCode, '6E');
    });

    test('flight number matches on a partial entry', () {
      final result = filterFlights(
        all,
        const FlightFilters(flightNumbers: ['6E-100']),
      );
      expect(result.length, 2);
      expect(result.every((f) => f.airlineCode == '6E'), isTrue);
    });

    test('duration cap counts connection time', () {
      // The one-stop trip is 90 + 60 + 120 = 270 minutes in total.
      final result = filterFlights(
        all,
        const FlightFilters(durationMax: 200),
      );
      expect(result.map((f) => f.airlineCode), isNot(contains('AI')));
    });

    test('a fare-level filter narrows fares rather than dropping the trip', () {
      final mixed = _flight(
        segments: [
          _segment(
            airlineCode: '6E',
            airlineName: 'IndiGo',
            from: 'BOM',
            to: 'DEL',
            departAt: '2026-10-01T08:00',
            arriveAt: '2026-10-01T10:00',
          ),
        ],
        fares: [
          _fare(id: 'cheap', adultTotal: 3000, baggage: '0 Kg'),
          _fare(id: 'bagged', adultTotal: 6000, baggage: '15 Kg'),
        ],
      );

      final result = filterFlights(
        [mixed],
        const FlightFilters(baggageOnly: true),
      );

      expect(result.length, 1);
      expect(
        result.single.id,
        'bagged',
        reason: 'the surviving fare becomes the bookable one on the card',
      );
      expect(result.single.price, 6000);
    });
  });

  group('flight sorting', () {
    test('orders by price for the whole party', () {
      final sorted = sortFlights(
        [_nonStopMorning, _oneStopEvening],
        FlightSort.price,
        const PaxCounts(adults: 2),
      );
      expect(sorted.first.airlineCode, 'AI');
    });

    test('orders by total duration including layovers', () {
      final sorted = sortFlights(
        [_oneStopEvening, _nonStopMorning],
        FlightSort.duration,
      );
      expect(sorted.first.airlineCode, '6E');
    });

    test('orders by departure time', () {
      final sorted = sortFlights(
        [_oneStopEvening, _nonStopMorning],
        FlightSort.departure,
      );
      expect(sorted.first.airlineCode, '6E');
    });
  });

  group('flight filter state', () {
    test('toggling adds then removes', () {
      var f = FlightFilters.empty;
      f = f.toggle('airlines', '6E');
      expect(f.airlines, {'6E'});
      f = f.toggle('airlines', '6E');
      expect(f.airlines, isEmpty);
    });

    test('activeCount counts every kind of selection once', () {
      const f = FlightFilters(
        stops: {0},
        airlines: {'6E', 'AI'},
        baggageOnly: true,
        priceMin: 1000,
        priceMax: 9000,
      );
      // 1 stop + 2 airlines + 1 baggage + 1 price range (not 2).
      expect(f.activeCount, 5);
    });

    test('reconcile drops selections the new results cannot satisfy', () {
      final facets = deriveFacets([_nonStopMorning])!;
      const stale = FlightFilters(airlines: {'AI'}, stops: {1});

      final reconciled = reconcileFilters(stale, facets);
      expect(reconciled.airlines, isEmpty);
      expect(reconciled.stops, isEmpty);
    });

    test('reconcile releases a price cap below the new floor', () {
      final facets = deriveFacets([_nonStopMorning])!; // floor ₹5,000
      const stale = FlightFilters(priceMax: 1000);
      expect(reconcileFilters(stale, facets).priceMax, isNull);
    });

    test('removing a chip leaves the other selections intact', () {
      const f = FlightFilters(airlines: {'6E', 'AI'}, stops: {0});
      final chips = describeFilters(f, deriveFacets([_nonStopMorning]));
      final airlineChip = chips.firstWhere((c) => c.group == 'airlines');

      final next = removeChip(f, airlineChip);
      expect(next.stops, {0});
      expect(next.airlines.length, 1);
    });
  });


  group('multi-city result bucketing', () {
    Map<String, dynamic> trip(String id, String from, String to) => {
      'sI': [
        _segment(
          airlineCode: '6E',
          airlineName: 'IndiGo',
          from: from,
          to: to,
          departAt: '2026-10-01T08:00',
          arriveAt: '2026-10-01T10:00',
        ),
      ],
      'totalPriceList': [_fare(id: id, adultTotal: 5000)],
    };

    test('numeric keys become one bucket per requested leg', () {
      final result = MultiCitySearchResult.fromJson({
        'searchResult': {
          'tripInfos': {
            '0': [trip('a', 'BOM', 'DEL')],
            '1': [trip('b', 'DEL', 'GOI'), trip('c', 'DEL', 'GOI')],
          },
        },
      }, 2);

      expect(result.isCombo, isFalse);
      expect(result.bookableRoutes, [0, 1]);
      expect(result.forRoute(0).single.id, 'a');
      expect(result.forRoute(1).length, 2);
    });

    test('a leg the supplier could not serve is not bookable', () {
      final result = MultiCitySearchResult.fromJson({
        'searchResult': {
          'tripInfos': {
            '0': [trip('a', 'BOM', 'DEL')],
            '1': <dynamic>[],
          },
        },
      }, 2);

      expect(
        result.bookableRoutes,
        [0],
        reason: 'an empty bucket must not block Continue forever',
      );
    });

    test('COMBO collapses to a single bucket flagged as combined', () {
      final result = MultiCitySearchResult.fromJson({
        'searchResult': {
          'tripInfos': {
            'COMBO': [trip('combo', 'BOM', 'GOI')],
          },
        },
      }, 3);

      expect(result.isCombo, isTrue);
      expect(result.bookableRoutes, [0]);
      expect(result.forRoute(0).single.id, 'combo');
    });

    test('ONWARD is combined only when several legs were asked for', () {
      final payload = {
        'searchResult': {
          'tripInfos': {
            'ONWARD': [trip('x', 'BOM', 'DEL')],
          },
        },
      };

      expect(MultiCitySearchResult.fromJson(payload, 3).isCombo, isTrue);
      expect(
        MultiCitySearchResult.fromJson(payload, 1).isCombo,
        isFalse,
        reason: 'a single-leg ONWARD reply is an ordinary one-way',
      );
    });

    test('an unrecognised payload yields an empty result, not a throw', () {
      expect(MultiCitySearchResult.fromJson({'nonsense': true}, 2).isEmpty,
          isTrue);
      expect(MultiCitySearchResult.fromJson(null, 2).isEmpty, isTrue);
    });

    test('a COMBO fare is priced once, not once per leg', () {
      // The screen sums the selected itinerary per route, de-duped by priceId.
      // Without the de-dupe a 3-leg combo would show three times its fare.
      final result = MultiCitySearchResult.fromJson({
        'searchResult': {
          'tripInfos': {
            'COMBO': [trip('combo', 'BOM', 'GOI')],
          },
        },
      }, 3);

      final flight = result.forRoute(0).single;
      final selected = {0: flight, 1: flight, 2: flight};

      final seen = <String, double>{};
      for (final f in selected.values) {
        seen.putIfAbsent(f.id, () => tripBestPrice(f.raw, const PaxCounts()));
      }
      expect(seen.values.fold<double>(0, (a, b) => a + b), 5000);
    });
  });

  group('hotel facets', () {
    final hotels = [
      _hotel(id: '1', name: 'Sea View Resort', star: 5, price: 12000,
          propertyType: 'Resort', mealBasis: 'Breakfast'),
      _hotel(id: '2', name: 'City Inn', star: 3, price: 2500,
          refundable: false, amenities: ['Wifi']),
      _hotel(id: '3', name: 'Garden Hotel', star: 4, price: 5000),
    ];

    test('builds a group per dimension with truthful counts', () {
      final facets = buildHotelFacets(hotels);
      final groups = {for (final g in facets) g.group: g};

      expect(groups.keys, containsAll(HotelFilterGroup.values));
      expect(
        groups[HotelFilterGroup.ratings]!.options.map((o) => o.value),
        ['5', '4', '3'],
        reason: 'star ratings read high to low, not by popularity',
      );
      expect(
        groups[HotelFilterGroup.priceRange]!.options.map((o) => o.value),
        [kPriceUnder3000, kPrice3000To6000, kPriceAbove10000],
        reason: 'price bands read cheapest first',
      );
      expect(
        groups[HotelFilterGroup.cancellationPolicy]!.options
            .firstWhere((o) => o.value == kRefundable)
            .count,
        2,
      );
    });

    test('is empty for no hotels', () {
      expect(buildHotelFacets(const []), isEmpty);
    });

    test('price buckets sit on the documented boundaries', () {
      expect(priceRangeBucket(2999), kPriceUnder3000);
      expect(priceRangeBucket(3000), kPrice3000To6000);
      expect(priceRangeBucket(5999), kPrice3000To6000);
      expect(priceRangeBucket(10000), kPriceAbove10000);
      expect(priceRangeBucket(0), isNull, reason: 'no price is not a band');
    });
  });

  group('hotel filtering', () {
    final hotels = [
      _hotel(id: '1', name: 'Sea View Resort', star: 5, price: 12000,
          propertyType: 'Resort', mealBasis: 'Breakfast',
          amenities: ['Pool', 'Spa']),
      _hotel(id: '2', name: 'City Inn', star: 3, price: 2500,
          refundable: false, amenities: ['Wifi']),
      _hotel(id: '3', name: 'Garden Hotel', star: 4, price: 5000,
          amenities: ['Wifi', 'Parking']),
    ];

    test('name search is a case-insensitive substring match', () {
      final result = filterHotels(
        hotels,
        const HotelFilters(nameQuery: 'inn'),
      );
      expect(result.single.id, '2');
    });

    test('star rating filter rounds the supplier value', () {
      final result = filterHotels(
        hotels,
        const HotelFilters(selections: {
          HotelFilterGroup.ratings: {'5'},
        }),
      );
      expect(result.single.id, '1');
    });

    test('multiple amenities widen the list rather than narrowing it', () {
      // The website treats amenities as "any of"; implementing it as "all of"
      // would return nothing here, since no hotel has both Spa and Parking.
      final result = filterHotels(
        hotels,
        const HotelFilters(selections: {
          HotelFilterGroup.amenities: {'Spa', 'Parking'},
        }),
      );
      expect(result.map((h) => h.id).toSet(), {'1', '3'});
    });

    test('groups combine as AND across dimensions', () {
      final result = filterHotels(
        hotels,
        const HotelFilters(selections: {
          HotelFilterGroup.amenities: {'Wifi'},
          HotelFilterGroup.ratings: {'4'},
        }),
      );
      expect(result.single.id, '3');
    });

    test('cancellation filter separates refundable from non-refundable', () {
      final refundable = filterHotels(
        hotels,
        const HotelFilters(selections: {
          HotelFilterGroup.cancellationPolicy: {kRefundable},
        }),
      );
      expect(refundable.map((h) => h.id).toSet(), {'1', '3'});
    });

    test('price band filter uses the bucket, not a raw comparison', () {
      final result = filterHotels(
        hotels,
        const HotelFilters(selections: {
          HotelFilterGroup.priceRange: {kPriceUnder3000},
        }),
      );
      expect(result.single.id, '2');
    });

    test('reconcile drops options the new result set no longer offers', () {
      const stale = HotelFilters(selections: {
        HotelFilterGroup.ratings: {'5', '3'},
      });
      // Only the 4-star hotel survives a re-search.
      final reconciled = stale.reconcile(buildHotelFacets([hotels[2]]));
      expect(reconciled.of(HotelFilterGroup.ratings), isEmpty);
    });

    test('chips describe and remove one selection at a time', () {
      const f = HotelFilters(
        selections: {
          HotelFilterGroup.ratings: {'5'},
        },
        nameQuery: 'resort',
      );
      final chips = describeHotelFilters(f, buildHotelFacets(hotels));
      expect(chips.length, 2);

      final nameChip = chips.firstWhere((c) => c.group == null);
      final next = removeHotelChip(f, nameChip);
      expect(next.nameQuery, isEmpty);
      expect(next.of(HotelFilterGroup.ratings), {'5'});
    });
  });
}
