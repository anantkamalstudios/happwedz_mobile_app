// Quotation price negotiation + paying the vendor, in My Bookings — parity
// with the web's PriceNegotiationBox.jsx / DealPaymentBox.jsx: parsing,
// which buttons show when, the amount checks, and what goes over the wire.
// All HTTP here is a MockClient; nothing reaches the live API.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/core/config/api_config.dart';
import 'package:happy_wedz/core/core.dart';
import 'package:happy_wedz/my_bookings/booking_status.dart';
import 'package:happy_wedz/my_bookings/deal_payment_box.dart';
import 'package:happy_wedz/my_bookings/price_negotiation_box.dart';
import 'package:happy_wedz/my_bookings/quotation_deal.dart';

Map<String, dynamic> _round(
  int id, {
  required String by,
  required String status,
  Object amount = 40000,
  String? message,
  String? responseMessage,
}) => {
  'id': id,
  'proposedBy': by,
  'status': status,
  'amount': amount,
  if (message != null) 'message': message,
  if (responseMessage != null) 'responseMessage': responseMessage,
};

/// The live answer for an accepted quotation whose vendor has no payout
/// details (request 13 on the test account, 2026-12-12).
const _liveNoPayout = {
  'success': true,
  'vendorName': 'Nikhil Banquet Hall',
  'amountDue': 666,
  'hasPayoutDetails': false,
  'payoutDetails': {
    'upiId': '',
    'qrImage': '',
    'bankName': '',
    'accountName': '',
    'accountNumber': '',
    'ifsc': '',
    'instructions': '',
  },
  'claims': [],
};

Map<String, dynamic> _withPayout({
  List<Map<String, dynamic>> claims = const [],
}) => {
  'success': true,
  'vendorName': 'Lens Studio',
  'amountDue': 50000,
  'hasPayoutDetails': true,
  'payoutDetails': {
    'upiId': 'lens@ybl',
    'qrImage': '',
    'bankName': 'HDFC Bank',
    'accountName': 'Lens Studio LLP',
    'accountNumber': '50100123',
    'ifsc': 'HDFC0001',
    'instructions': 'Half now, half a week before.',
  },
  'claims': claims,
};

void main() {
  group('amounts', () {
    test('rupees rounds and groups the Indian way', () {
      expect(dealRupees(124600), '₹1,24,600');
      expect(dealRupees('666.40'), '₹666');
      expect(dealRupees(null), '₹0');
    });

    test('typed amount: commas stripped, blank/zero/negative refused', () {
      expect(parseDealAmount('1,20,000').value, 120000);
      expect(parseDealAmount('1,20,000').check, DealAmountCheck.ok);
      for (final bad in ['', '  ', '0', '-5', 'abc']) {
        expect(
          parseDealAmount(bad).check,
          DealAmountCheck.missing,
          reason: bad,
        );
      }
      expect(parseDealAmount('100000001').check, DealAmountCheck.tooLarge);
      expect(parseDealAmount('100000000').check, DealAmountCheck.ok);
    });

    test('whole amounts go out as ints', () {
      expect(dealWireAmount(5000.0), isA<int>());
      expect(dealWireAmount(5000.5), 5000.5);
      expect(dealPlainAmount(666), '666');
      expect(dealPlainAmount('666.00'), '666');
      expect(dealPlainAmount(null), '');
    });
  });

  group('negotiation rounds', () {
    test('parse defensively', () {
      final rounds = NegotiationRound.listFrom([
        _round(1, by: 'couple', status: 'Proposed', amount: '35000.00'),
        'junk',
        {
          'id': 2,
          'proposedBy': 'vendor',
          'status': 'proposed',
          'amount': 38000,
        },
      ]);
      expect(rounds, hasLength(2));
      expect(rounds.first.amount, 35000);
      expect(rounds.first.status, 'proposed');
      expect(rounds.first.fromVendor, isFalse);
      expect(rounds.last.fromVendor, isTrue);
      expect(NegotiationRound.listFrom(null), isEmpty);
    });

    test('badges read from the right side', () {
      NegotiationRound r(String by, String status) =>
          NegotiationRound.fromJson(_round(1, by: by, status: status));
      expect(r('couple', 'proposed').badge.text, 'Waiting for the vendor');
      expect(r('vendor', 'proposed').badge.text, 'Waiting for you');
      expect(r('couple', 'countered').badge.text, 'Answered with a new price');
      expect(r('vendor', 'countered').badge.text, 'You offered another price');
      expect(r('vendor', 'accepted').badge.tone, StatusTone.ok);
      // web: VENDOR_ROUND_LABEL has no "withdrawn", so it falls back to
      // STATUS_LABEL.proposed.
      expect(r('vendor', 'withdrawn').badge.text, 'Waiting for the vendor');
      expect(r('couple', 'mystery').badge.text, 'Waiting for the vendor');
    });

    test('response line hidden once countered', () {
      final countered = NegotiationRound.fromJson(
        _round(1, by: 'couple', status: 'countered', responseMessage: 'x'),
      );
      final declined = NegotiationRound.fromJson(
        _round(1, by: 'couple', status: 'declined', responseMessage: 'x'),
      );
      expect(countered.showsResponse, isFalse);
      expect(declined.showsResponse, isTrue);
    });
  });

  group('negotiation conditions', () {
    NegotiationView view(
      List<Map<String, dynamic>> rounds, {
      Object? quote = 50000,
      Object? status = 'replied',
    }) => NegotiationView(
      rounds: NegotiationRound.listFrom(rounds),
      quotePrice: quote,
      status: status,
    );

    test('no quote yet: nothing to offer against', () {
      for (final quote in [null, 0, '']) {
        final v = view([], quote: quote);
        expect(v.canOffer, isFalse);
        expect(v.showOfferButton(formOpen: false), isFalse);
      }
    });

    test('quote on record, no rounds: offer button', () {
      final v = view([]);
      expect(v.canOffer, isTrue);
      expect(v.showOfferButton(formOpen: false), isTrue);
      expect(v.showOfferButton(formOpen: true), isFalse);
      expect(v.showForm(formOpen: true), isTrue);
    });

    test('closed statuses stop new rounds (case-insensitive)', () {
      for (final status in [
        'cancelled',
        'declined',
        'paid',
        'booked',
        'accepted',
        'plan_selected',
        'BOOKED',
      ]) {
        final v = view([
          _round(1, by: 'vendor', status: 'proposed'),
        ], status: status);
        expect(v.canOffer, isFalse, reason: status);
        expect(v.showVendorActions(v.rounds.single), isFalse, reason: status);
      }
      expect(view([], status: 'pending').canOffer, isTrue);
    });

    test("the couple's open offer blocks another and offers Withdraw", () {
      final v = view([_round(1, by: 'couple', status: 'proposed')]);
      expect(v.openOffer?.id, 1);
      expect(v.canOffer, isFalse);
      expect(v.showWithdraw(v.rounds.single), isTrue);
      expect(v.showWithdrawHint, isTrue);
      // Withdraw stays even on a closed quotation, as on the web; the hint
      // does not.
      final closed = view([
        _round(1, by: 'couple', status: 'proposed'),
      ], status: 'booked');
      expect(closed.showWithdraw(closed.rounds.single), isTrue);
      expect(closed.showWithdrawHint, isFalse);
    });

    test("a vendor price does not block; its own button opens the form", () {
      final v = view([
        _round(1, by: 'couple', status: 'countered'),
        _round(2, by: 'vendor', status: 'proposed'),
      ]);
      expect(v.vendorPrice?.id, 2);
      expect(v.canOffer, isTrue);
      expect(v.showOfferButton(formOpen: false), isFalse);
      expect(v.showForm(formOpen: true), isTrue);
      expect(v.showVendorActions(v.rounds[1]), isTrue);
      expect(v.showVendorActions(v.rounds[0]), isFalse);
      expect(v.showWithdraw(v.rounds[1]), isFalse);
    });

    test('offer hint is 80% of the quote', () {
      expect(NegotiationView.offerHint(50000), '40000');
      expect(NegotiationView.offerHint('666'), '533');
      expect(NegotiationView.offerHint(null), '');
    });
  });

  group('deal payment details', () {
    test('live shape with no payout details', () {
      final d = DealPaymentDetails.fromJson(_liveNoPayout);
      expect(d.vendorName, 'Nikhil Banquet Hall');
      expect(d.amountDue, 666);
      expect(d.hasPayoutDetails, isFalse);
      expect(d.claims, isEmpty);
      expect(d.outstanding, 666);
      expect(d.settled, isFalse);
      expect(d.payNow, 666);
      expect(d.summary, 'Agreed price ₹666');
      expect(d.showClaimButton(formOpen: false), isFalse);
    });

    test('confirmed claims reduce what is left; settled hides Pay', () {
      final partial = DealPaymentDetails.fromJson(
        _withPayout(
          claims: [
            {
              'id': 1,
              'amount': '20000.00',
              'method': 'upi',
              'status': 'confirmed',
            },
            {
              'id': 2,
              'amount': 5000,
              'method': 'bank_transfer',
              'status': 'rejected',
            },
          ],
        ),
      );
      expect(partial.confirmedTotal, 20000);
      expect(partial.outstanding, 30000);
      expect(partial.payNow, 30000);
      expect(partial.settled, isFalse);
      expect(
        partial.summary,
        'Agreed price ₹50,000 · ₹20,000 confirmed · ₹30,000 still to pay',
      );
      expect(partial.claims.first.title, 'You paid ₹20,000 by UPI');
      expect(partial.claims.last.title, 'You paid ₹5,000 by bank transfer');
      expect(partial.claims.last.badge.text, 'Vendor could not find it');

      final paid = DealPaymentDetails.fromJson(
        _withPayout(
          claims: [
            {'id': 1, 'amount': 60000, 'method': 'upi', 'status': 'confirmed'},
          ],
        ),
      );
      expect(paid.outstanding, 0);
      expect(paid.settled, isTrue);
      // Never falls back to the full price once paid.
      expect(paid.payNow, 0);
      expect(paid.summary, endsWith('· fully paid'));
    });

    test('no agreed price: outstanding is null, Pay uses amountDue', () {
      final d = DealPaymentDetails.fromJson({
        ..._withPayout(),
        'amountDue': null,
      });
      expect(d.outstanding, isNull);
      expect(d.settled, isFalse);
      expect(d.summary, isNull);
    });

    test('a pending claim blocks recording another', () {
      final d = DealPaymentDetails.fromJson(
        _withPayout(
          claims: [
            {'id': 1, 'amount': 10000, 'method': 'upi', 'status': 'claimed'},
          ],
        ),
      );
      expect(d.pending?.id, 1);
      expect(d.showClaimButton(formOpen: false), isFalse);
      expect(d.showClaimForm(formOpen: true), isFalse);
      expect(d.claims.single.badge.text, 'Waiting for the vendor to confirm');
    });

    test('bank text and UPI link', () {
      final d = DealPaymentDetails.fromJson(_withPayout());
      expect(d.payoutDetails.hasBank, isTrue);
      expect(
        d.payoutDetails.bankText,
        'Lens Studio LLP\nHDFC Bank\nA/c 50100123\nIFSC HDFC0001',
      );
      final link = dealUpiLink('lens@ybl', 'Lens Studio', 50000);
      expect(link.scheme, 'upi');
      expect(link.host, 'pay');
      expect(link.queryParameters, {
        'pa': 'lens@ybl',
        'cu': 'INR',
        'pn': 'Lens Studio',
        'am': '50000',
      });
      expect(dealUpiLink('a@b', '', 0).queryParameters.keys, ['pa', 'cu']);
    });
  });

  group('widgets', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        ApiConfig.authTokenKey: 'jwt-token',
      });
    });

    Future<List<http.Request>> pumpBox(
      WidgetTester tester,
      Widget box,
      http.Response Function(http.Request) handler, {
      Future<void> Function()? then,
    }) async {
      tester.view.physicalSize = const Size(414, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final requests = <http.Request>[];
      final client = MockClient((req) async {
        requests.add(req);
        return handler(req);
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: box,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (then != null) await then();
      }, () => client);
      return requests;
    }

    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    testWidgets('vendor price: accept / offer another / decline', (
      tester,
    ) async {
      final requests = await pumpBox(
        tester,
        const PriceNegotiationBox(
          requestId: 13,
          quotePrice: 50000,
          status: 'replied',
        ),
        (_) => json({
          'success': true,
          'rounds': [
            _round(
              1,
              by: 'couple',
              status: 'countered',
              amount: 35000,
              message: 'Our budget',
            ),
            _round(
              2,
              by: 'vendor',
              status: 'proposed',
              amount: 42000,
              message: 'Best I can do',
            ),
          ],
        }),
        then: () async {
          expect(find.text('Offer your price'), findsNothing);
          await tester.tap(find.text('Offer another price'));
          await tester.pumpAndSettle();
          expect(find.text('Send price'), findsOneWidget);
        },
      );
      expect(requests.single.method, 'GET');
      expect(
        requests.single.url.toString(),
        '${ApiConfig.apiBase}/request-pricing/negotiation/13/rounds',
      );
      expect(requests.single.headers['Authorization'], 'Bearer jwt-token');
      expect(find.text('Price Conversation'), findsOneWidget);
      expect(find.text('You offered ₹35,000'), findsOneWidget);
      expect(find.text('Answered with a new price'), findsOneWidget);
      expect(find.text('Vendor offered ₹42,000'), findsOneWidget);
      expect(find.text('Waiting for you'), findsOneWidget);
      expect(find.text('Accept ₹42,000'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);
      expect(find.text('Best I can do'), findsOneWidget);
    });

    testWidgets('own open offer: Withdraw and the hint, no new offer', (
      tester,
    ) async {
      await pumpBox(
        tester,
        const PriceNegotiationBox(
          requestId: 13,
          quotePrice: 50000,
          status: 'replied',
        ),
        (_) => json({
          'success': true,
          'rounds': [_round(1, by: 'couple', status: 'proposed')],
        }),
      );
      expect(find.text('Waiting for the vendor'), findsOneWidget);
      expect(find.text('Withdraw'), findsOneWidget);
      expect(
        find.text(
          'Withdraw the price above if you want to offer a different '
          'figure.',
        ),
        findsOneWidget,
      );
      expect(find.text('Offer your price'), findsNothing);
    });

    testWidgets('no rounds: quote note, then sending an offer posts it', (
      tester,
    ) async {
      var rounds = <Map<String, dynamic>>[];
      final requests = await pumpBox(
        tester,
        const PriceNegotiationBox(
          requestId: 13,
          quotePrice: 50000,
          status: 'pending',
        ),
        (req) {
          if (req.method == 'POST') {
            rounds = [
              _round(9, by: 'couple', status: 'proposed', amount: 45000),
            ];
            return json({'success': true, 'message': 'Sent'}, 201);
          }
          return json({'success': true, 'rounds': rounds});
        },
        then: () async {
          expect(
            find.textContaining('The vendor has quoted ₹50,000.'),
            findsOneWidget,
          );
          await tester.tap(find.text('Offer your price'));
          await tester.pumpAndSettle();
          // Blank amount is refused locally.
          await tester.tap(find.text('Send price'));
          await tester.pump();
          await tester.enterText(find.byType(TextField).first, '45,000');
          await tester.enterText(find.byType(TextField).last, ' Our budget ');
          await tester.tap(find.text('Send price'));
          await tester.pumpAndSettle();
        },
      );
      final posts = requests.where((r) => r.method == 'POST').toList();
      expect(posts, hasLength(1));
      expect(
        posts.single.url.toString(),
        '${ApiConfig.apiBase}/request-pricing/negotiation/13/offer',
      );
      expect(jsonDecode(posts.single.body), {
        'amount': 45000,
        'message': 'Our budget',
      });
      expect(
        posts.single.headers['Content-Type'],
        startsWith('application/json'),
      );
      // Reloaded after sending (no card listening in this test).
      expect(find.text('You offered ₹45,000'), findsOneWidget);
      expect(find.text('Send price'), findsNothing);
    });

    testWidgets('closed quotation: no offer button', (tester) async {
      await pumpBox(
        tester,
        const PriceNegotiationBox(
          requestId: 13,
          quotePrice: 666,
          status: 'booked',
        ),
        (_) => json({'success': true, 'rounds': []}),
      );
      expect(find.text('Offer your price'), findsNothing);
    });

    testWidgets('payment before acceptance shows the server note', (
      tester,
    ) async {
      await pumpBox(
        tester,
        const DealPaymentBox(requestId: 44),
        (_) => json({
          'success': false,
          'message':
              "Confirm the vendor's quotation first. Their payment "
              'details are shown once the booking is agreed.',
          'needsAcceptance': true,
        }, 409),
      );
      expect(find.text('Paying the vendor'), findsOneWidget);
      expect(
        find.textContaining("Confirm the vendor's quotation first."),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('payment, live shape without payout details', (tester) async {
      final requests = await pumpBox(
        tester,
        const DealPaymentBox(requestId: 13),
        (_) => json(_liveNoPayout),
      );
      expect(
        requests.single.url.toString(),
        '${ApiConfig.apiBase}/request-pricing/payment/13/details',
      );
      expect(find.text('Agreed price ₹666'), findsOneWidget);
      expect(
        find.textContaining('Nikhil Banquet Hall has not added'),
        findsOneWidget,
      );
      expect(find.text('I have paid — tell the vendor'), findsNothing);
    });

    testWidgets('payment with UPI + bank, then recording a payment', (
      tester,
    ) async {
      var claims = <Map<String, dynamic>>[];
      final requests = await pumpBox(
        tester,
        const DealPaymentBox(requestId: 13),
        (req) {
          if (req.method == 'POST') {
            claims = [
              {
                'id': 5,
                'amount': 50000,
                'method': 'upi',
                'status': 'claimed',
                'reference': 'UTR123',
              },
            ];
            return json({'success': true, 'message': 'Vendor asked'}, 201);
          }
          return json(_withPayout(claims: claims));
        },
        then: () async {
          expect(find.text('Pay ₹50,000 by UPI'), findsOneWidget);
          expect(find.text('Copy UPI ID'), findsOneWidget);
          expect(find.text('Copy bank details'), findsOneWidget);
          expect(find.text('Half now, half a week before.'), findsOneWidget);
          await tester.tap(find.text('I have paid — tell the vendor'));
          await tester.pumpAndSettle();
          // Prefilled with the agreed price.
          expect(find.widgetWithText(TextField, '50000'), findsOneWidget);
          await tester.tap(find.widgetWithText(ChoiceChip, 'UPI'));
          await tester.pump();
          await tester.enterText(find.byType(TextField).at(1), 'UTR123');
          await tester.ensureVisible(find.text('Tell the vendor'));
          await tester.tap(find.text('Tell the vendor'));
          await tester.pumpAndSettle();
        },
      );
      final post = requests.singleWhere((r) => r.method == 'POST');
      expect(
        post.url.toString(),
        '${ApiConfig.apiBase}/request-pricing/payment/13/claim',
      );
      expect(jsonDecode(post.body), {
        'amount': 50000,
        'method': 'upi',
        'reference': 'UTR123',
        'note': '',
      });
      expect(find.text('You paid ₹50,000 by UPI'), findsOneWidget);
      expect(find.text('Waiting for the vendor to confirm'), findsOneWidget);
      expect(find.text('Reference: UTR123'), findsOneWidget);
      expect(find.text('I have paid — tell the vendor'), findsNothing);
    });

    testWidgets('fully paid: no Pay button, Copy UPI is the primary', (
      tester,
    ) async {
      await pumpBox(
        tester,
        const DealPaymentBox(requestId: 13),
        (_) => json(
          _withPayout(
            claims: [
              {
                'id': 1,
                'amount': 50000,
                'method': 'upi',
                'status': 'confirmed',
              },
            ],
          ),
        ),
      );
      expect(find.textContaining('by UPI', findRichText: true), findsWidgets);
      expect(find.text('Pay ₹50,000 by UPI'), findsNothing);
      expect(find.text('Pay ₹0 by UPI'), findsNothing);
      expect(find.text('Copy UPI ID'), findsOneWidget);
      expect(find.textContaining('fully paid'), findsOneWidget);
      expect(find.text('Confirmed by the vendor'), findsOneWidget);
    });
  });
}
