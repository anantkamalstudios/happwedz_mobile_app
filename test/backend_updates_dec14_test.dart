// App-side follow-ups to the backend team's 2026-12-14 reply:
// blog authors stored with "By", the 0000000000 phone placeholder, and the
// paged `GET /tripjack-cabs/invoices`.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/authservice.dart' show AuthSession;
import 'package:happy_wedz/blog/blog_api.dart';
import 'package:happy_wedz/core/config/api_config.dart';
import 'package:happy_wedz/honeymoon/data/honeymoon_api.dart';
import 'package:happy_wedz/vendor/vendor_listing_utils.dart';
import 'package:happy_wedz/vendor/vendor_row.dart' show vendorCardPhone;

void main() {
  group('blog author', () {
    test('a stored "By" is dropped so the byline reads once', () {
      expect(cleanBlogAuthor('By Nidhi'), 'Nidhi');
      expect(cleanBlogAuthor('by: Nidhi'), 'Nidhi');
      expect(cleanBlogAuthor('  BY  Nidhi '), 'Nidhi');
      expect(cleanBlogAuthor('Nidhi'), 'Nidhi'); // after the data cleanup
      expect(cleanBlogAuthor('Byron'), 'Byron'); // a name, not the word
      expect(cleanBlogAuthor(null), '');
      expect(
        BlogSummary.fromJson({'id': 1, 'author': 'By Nidhi'}).byline,
        'BY Nidhi',
      );
    });
  });

  group('vendor phone', () {
    test('the 0000000000 placeholder counts as no phone', () {
      expect(vendorContactPhone({'phone': '0000000000'}, {}), '');
      expect(vendorContactPhone({'phone': ''}, {}), '');
      expect(vendorContactPhone({}, {}), '');
    });

    test('attributes.Phone comes first, vendor.phone is the fallback', () {
      expect(
        vendorContactPhone({'phone': '0000000000'}, {'Phone': '9112106474'}),
        '9112106474',
      );
      // expect(
      //   vendorContactPhone({'phone': '9876543210'}, {'Phone': '9112106474'}),
      //   '9876543210',
      // );
      expect(
        vendorContactPhone({'phone': '9876543210'}, {'Phone': '9112106474'}),
        '9112106474',
      );
      expect(
        vendorContactPhone({'phone': '9876543210'}, {'Phone': ''}),
        '9876543210',
      );
      expect(
        vendorContactPhone({'phone': '9876543210'}, {'Phone': '0000000000'}),
        '9876543210',
      );
    });

    test('fewer than 7 digits is no phone; 7+ digits is a phone', () {
      expect(vendorContactPhone({'phone': '123456'}, {}), '');
      expect(vendorContactPhone({}, {'Phone': '12-34-56'}), '');
      expect(vendorContactPhone({}, {'Phone': '2345678'}), '2345678');
      expect(vendorContactPhone({}, {'Phone': '0253 2345678'}), '02532345678');
    });

    test('the listing card uses the same rule', () {
      expect(
        vendorCardPhone({
          'vendor': {'phone': '0000000000'},
          'attributes': {'Phone': '9422274124'},
        }),
        '9422274124',
      );
      expect(
        vendorCardPhone({
          'vendor': {'phone': '0000000000'},
          'attributes': {'Phone': ''},
        }),
        '',
      );
    });

    test('junk in the imported Phone field is cleaned or dropped', () {
      expect(
        vendorContactPhone({'phone': '0000000000'}, {'Phone': '[8605140626'}),
        '8605140626',
      );
      expect(
        vendorContactPhone({'phone': '0000000000'}, {'Phone': '34e2dbc5a9'}),
        '',
      );
      expect(vendorContactPhone({'phone': '+91 98765 43210'}, {}),
          '+919876543210');
    });
  });

  group('cab invoices', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'auth_token': 'tok'});
    });

    Map<String, dynamic> row(int i) => {'bookingId': 'TJC$i'};

    test('pages with limit=20 & offset until pagination.total', () async {
      final seen = <Uri>[];
      final api = HoneymoonApi(
        client: MockClient((req) async {
          seen.add(req.url);
          final offset = int.parse(req.url.queryParameters['offset']!);
          final count = (25 - offset).clamp(0, 20);
          return http.Response(
            jsonEncode({
              'status': true,
              'invoices': [for (var i = 0; i < count; i++) row(offset + i)],
              'pagination': {'limit': 20, 'offset': offset, 'total': 25},
            }),
            200,
          );
        }),
      );
      final rows = await api.fetchCabInvoices();
      expect(rows, hasLength(25));
      expect(seen, hasLength(2));
      expect(seen.first.queryParameters, {'limit': '20', 'offset': '0'});
      expect(seen.last.queryParameters, {'limit': '20', 'offset': '20'});
    });

    test('one call when everything fits on the first page', () async {
      var calls = 0;
      final api = HoneymoonApi(
        client: MockClient((req) async {
          calls++;
          return http.Response(
            jsonEncode({
              'status': true,
              'invoices': [row(1), row(2)],
              'pagination': {'limit': 20, 'offset': 0, 'total': 2},
            }),
            200,
          );
        }),
      );
      expect(await api.fetchCabInvoices(), hasLength(2));
      expect(calls, 1);
    });

    test('no pagination block: stops on a short page', () async {
      var calls = 0;
      final api = HoneymoonApi(
        client: MockClient((req) async {
          calls++;
          return http.Response(
            jsonEncode({
              'status': true,
              'invoices': [row(1)],
            }),
            200,
          );
        }),
      );
      expect(await api.fetchCabInvoices(), hasLength(1));
      expect(calls, 1);
    });
  });

  group('second backend reply', () {
    test('logins last 30 days', () {
      expect(AuthSession.tokenExpiryDays, 30);
    });

    test('makeup try-on uses the website host', () {
      expect(ApiConfig.makeupAiBaseUrl, 'https://www.happywedz.com/ai/api');
    });

    test('the live popular-routes body parses into routes', () {
      final routes = HoneymoonApi.parsePopularRoutes(jsonDecode('''
{"success":true,"data":[
 {"from":{"code":"DEL","name":"Indira Gandhi International Airport","city":"Delhi","country":"India"},
  "to":{"code":"GOI","name":"Dabolim Airport","city":"Goa","country":"India"}}
]}'''));
      expect(routes, hasLength(1));
      expect(routes.first.from.code, 'DEL');
      expect(routes.first.to.code, 'GOI');
      expect(routes.first.to.city, 'Goa');
    });
  });
}
