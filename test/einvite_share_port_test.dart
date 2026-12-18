// Tests for the 2026-12 e-invite port: paid designs, sharing + RSVPs,
// catalogue filters/paging, and the video editor + render upload.
//
// Every HTTP call goes to a MockClient; nothing reaches the live API.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/einvite1/data/einvite_api.dart';
import 'package:happy_wedz/einvite1/data/einvite_design.dart';
import 'package:happy_wedz/einvite1/data/einvite_share_models.dart';
import 'package:happy_wedz/einvite1/ui/catalog/einvite_catalog_screen.dart';
import 'package:happy_wedz/einvite1/ui/einvite_payment.dart';
import 'package:happy_wedz/einvite1/ui/share/einvite_share_screen.dart';
import 'package:happy_wedz/einvite1/ui/video/einvite_video_editor_screen.dart';
import 'package:happy_wedz/einvite1/ui/video/einvite_video_layers.dart';
import 'package:happy_wedz/honeymoon/models/booking_models.dart';
import 'package:happy_wedz/honeymoon/payment/razorpay_checkout.dart';

Map<String, dynamic> _clone(Map<String, dynamic> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

/// A two-card set the test account owns.
Map<String, dynamic> stillCopy() => _clone({
  'id': 'copy-1',
  'name': 'Asha & Ravi',
  'cardType': 'wedding_einvite',
  'isTemplate': false,
  'ownerUserId': 42,
  'isUnlocked': true,
  'pricing': {'isPaid': false, 'price': 0},
  'pages': [
    {
      'id': 'p_haldi',
      'name': 'Haldi',
      'backgroundUrl': '',
      'fields': [
        {
          'id': 'f1',
          'label': 'Names',
          'defaultText': 'Asha',
          'x': 0.1,
          'y': 0.1,
          'width': 0.8,
        },
      ],
    },
    {
      'id': 'p_wedding',
      'name': 'Wedding',
      'backgroundUrl': '',
      'fields': const [],
    },
  ],
});

/// A paid video design (template), shaped like the live `video` card.
Map<String, dynamic> paidVideoTemplate() => _clone({
  'id': 'vid-1',
  'slug': 'functions-card-vid1',
  'name': 'Functions card',
  'cardType': 'video',
  'isTemplate': true,
  'pricing': {
    'isPaid': true,
    'price': 1499,
    'mrp': 2999,
    'discountPercent': 50,
  },
  'video': {'videoUrl': '', 'duration': 10},
  'pages': [
    {
      'id': 's1',
      'name': 'Scene 1',
      'start': 0,
      'end': 5,
      'backgroundUrl': '',
      'fields': [
        {
          'id': 'names',
          'label': 'Couple names',
          'defaultText': '',
          'required': true,
          'characterLimit': 40,
          'x': 0.1,
          'y': 0.4,
          'width': 0.8,
        },
      ],
    },
  ],
});

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  // Captured before any test swaps it.
  final EinviteGatewayOpener realOpener = einviteGatewayOpener;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'tok',
      'user_id': 42,
    });
  });

  // ---------------------------------------------------------------------------
  // Helpers ported from shareUtils.js / einviteDesign.js
  // ---------------------------------------------------------------------------

  group('share helpers', () {
    test('whatsappNumber: ten digits are Indian, junk is rejected', () {
      expect(einviteWhatsappNumber('98765 43210'), '919876543210');
      expect(einviteWhatsappNumber('09876543210'), '919876543210');
      expect(einviteWhatsappNumber('+44 7700 900123'), '447700900123');
      expect(einviteWhatsappNumber('12345'), '');
      expect(einviteWhatsappNumber(null), '');
    });

    test('inviteMessage matches the web wording', () {
      expect(
        einviteInviteMessage(
          cardName: 'Our wedding',
          url: 'U',
          guestName: 'Priya',
        ),
        "Dear Priya,\n\nYou're invited! 💌\nPlease view Our wedding and let us "
        'know if you can come:\nU',
      );
      expect(
        einviteInviteMessage(cardName: '', url: 'U'),
        startsWith("You're invited! 💌\nPlease view our invitation"),
      );
    });

    test('links go through the API preview pages', () {
      expect(einviteCardViewUrl('abc'), 'https://api.happywedz.com/c/abc');
      expect(einviteShareLinkUrl('t0k'), 'https://api.happywedz.com/i/t0k');
      expect(
        einviteWhatsappUri('hi there', phone: '9876543210').toString(),
        'https://wa.me/919876543210?text=hi%20there',
      );
    });

    test('pickedPageIds: every card is null, a subset keeps card order', () {
      final pages = getCardPages(stillCopy());
      expect(einvitePickedPageIds(pages, ['p_wedding', 'p_haldi']), isNull);
      expect(einvitePickedPageIds(pages, ['p_wedding']), ['p_wedding']);
      expect(einviteCardNames(pages, null), 'All cards');
      expect(einviteCardNames(pages, ['p_wedding']), 'Wedding');
    });

    test('pageTitle names generic pages Card/Scene N', () {
      final still = getCardPages(stillCopy());
      expect(einvitePageTitle(still[0], 0), 'Haldi');
      final scene = getCardPages(paidVideoTemplate()).single;
      expect(einvitePageTitle(scene, 0), 'Scene 1');
    });

    test('rupees use Indian digit grouping', () {
      expect(einviteRupees(1499), '₹1,499');
      expect(einviteRupees(123456), '₹1,23,456');
      expect(einviteRupees(0), '₹0');
    });

    test(
      'unlock rule: paid template locked, saved copy unless isUnlocked false',
      () {
        expect(einviteIsUnlocked(paidVideoTemplate()), isFalse);
        expect(einviteIsUnlocked({'isTemplate': false}), isTrue);
        expect(
          einviteIsUnlocked({'isTemplate': false, 'isUnlocked': false}),
          isFalse,
        );
      },
    );
  });

  // ---------------------------------------------------------------------------
  // API
  // ---------------------------------------------------------------------------

  group('EinviteApi', () {
    test('getTemplates sends only the filters that are set', () async {
      late Uri seen;
      final api = EinviteApi(
        client: MockClient((req) async {
          seen = req.url;
          return _json({
            'success': true,
            'data': [paidVideoTemplate()],
            'pagination': {
              'total': 30,
              'page': 1,
              'limit': 24,
              'totalPages': 2,
            },
            'typeCounts': {'wedding_einvite': 3, 'video': 1},
          });
        }),
      );
      final page = await api.getTemplates(
        cardType: 'video',
        culture: 'Hindu',
        theme: '',
        price: 'free',
        sort: 'price_asc',
        search: '  ',
      );
      expect(seen.path, '/einvites/cards');
      expect(seen.queryParameters, {
        'page': '1',
        'limit': '24',
        'cardType': 'video',
        'culture': 'Hindu',
        'price': 'free',
        'sort': 'price_asc',
      });
      expect(page.total, 30);
      expect(page.cards, hasLength(1));
      expect(page.typeCounts['video'], 1);
    });

    test(
      'share links: create body, update merge keeps the reply count',
      () async {
        final calls = <http.Request>[];
        final api = EinviteApi(
          client: MockClient((req) async {
            calls.add(req);
            if (req.method == 'POST') {
              return _json({
                'data': {
                  'id': 'L1',
                  'label': 'Family',
                  'token': 'tk',
                  'pageIds': null,
                  'isActive': true,
                },
              });
            }
            return _json({
              'data': {'id': 'L1', 'isActive': false},
            });
          }),
        );
        final link = await api.createShareLink(
          'copy-1',
          label: 'Family',
          pageIds: null,
        );
        expect(calls.single.url.path, '/einvites/cards/copy-1/share-links');
        expect(jsonDecode(calls.single.body), {
          'label': 'Family',
          'pageIds': null,
        });
        expect(calls.single.headers['Authorization'], 'Bearer tok');
        expect(link.url, 'https://api.happywedz.com/i/tk');

        final withReplies = EinviteShareLink.fromJson({
          'id': 'L1',
          'label': 'Family',
          'token': 'tk',
          'rsvpCount': 5,
          'viewCount': 9,
        });
        final updated = await api.updateShareLink('L1', {'isActive': false});
        expect(calls.last.method, 'PUT');
        expect(calls.last.url.path, '/einvites/share-links/L1');
        final merged = withReplies.mergedWith(updated);
        expect(merged.isActive, isFalse);
        expect(merged.rsvpCount, 5);
        expect(merged.viewCount, 9);
      },
    );

    test('guests come from the guest list endpoint', () async {
      late Uri seen;
      final api = EinviteApi(
        client: MockClient((req) async {
          seen = req.url;
          return _json({
            'success': true,
            'guests': [
              {
                'id': 229,
                'name': 'Ravi',
                'phone_number': '9876500001',
                'group': 'Friends',
                'status': 'Pending',
                'eventIds': [5],
              },
            ],
          });
        }),
      );
      final guests = await api.getGuests();
      expect(seen.toString(), 'https://api.happywedz.com/guestlist/user/42');
      expect(guests.single.id, 229);
      expect(guests.single.hasWhatsapp, isTrue);
      expect(guests.single.eventIds, [5]);
    });

    test('whatsapp batch and personal link parse the web shapes', () async {
      final api = EinviteApi(
        client: MockClient((req) async {
          if (req.url.path.endsWith('/guest-links')) {
            expect(jsonDecode(req.body), {
              'guestIds': [7],
              'pageIds': ['p_haldi'],
            });
            return _json({
              'data': [
                {
                  'guestId': 7,
                  'link': {'token': 'pers'},
                },
              ],
            });
          }
          expect(jsonDecode(req.body)['eventId'], 5);
          return _json({
            'data': {
              'event': {'id': 5, 'name': 'Mehendi'},
              'queue': [
                {
                  'guestId': 7,
                  'name': 'Ravi',
                  'waNumber': '919876500001',
                  'waUrl': 'https://wa.me/x',
                  'text': 'Hi',
                  'lastSentAt': '2026-12-01',
                  'sendCount': 1,
                },
              ],
              'skipped': [
                {'guestId': 8, 'name': 'Asha', 'reason': 'No phone number'},
              ],
            },
          });
        }),
      );
      final url = await api.personalLink(
        'copy-1',
        guestId: 7,
        pageIds: ['p_haldi'],
      );
      expect(url, 'https://api.happywedz.com/i/pers');

      final batch = await api.prepareWhatsappSends(
        'copy-1',
        guestIds: const [],
        eventId: 5,
      );
      expect(batch.event?.name, 'Mehendi');
      expect(batch.queue.single.alreadySent, isTrue);
      expect(batch.skipped.single.reason, 'No phone number');
    });

    test(
      'render upload is multipart: layers JSON + one PNG per frame',
      () async {
        late http.Request seen;
        final api = EinviteApi(
          client: MockClient((req) async {
            seen = req;
            return _json({
              'data': {'status': 'queued', 'position': 2},
            });
          }),
        );
        final state = await api.startVideoRender(
          'copy-1',
          layers: [
            const EinviteVideoLayer(
              scene: 0,
              field: 'f',
              frames: 2,
              fps: 15,
              x: 10,
              y: 20,
            ).toJson(),
          ],
          frames: [
            Uint8List.fromList([1, 2]),
            Uint8List.fromList([3]),
          ],
        );
        expect(seen.url.path, '/einvites/cards/copy-1/render');
        expect(seen.headers['content-type'], startsWith('multipart/form-data'));
        expect(seen.headers['Authorization'], 'Bearer tok');
        final body = latin1.decode(seen.bodyBytes);
        expect(body, contains('name="layers"'));
        expect(
          body,
          contains('"scene":0,"field":"f","frames":2,"fps":15,"x":10,"y":20'),
        );
        expect('name="frames"'.allMatches(body).length, 2);
        expect(body, contains('filename="frame-1.png"'));
        expect(body, contains('content-type: image/png'));
        expect(state.status, 'queued');
        expect(state.isWorking, isTrue);
      },
    );
  });

  // ---------------------------------------------------------------------------
  // Payment
  // ---------------------------------------------------------------------------

  group('payForInvitation', () {
    late List<http.Request> calls;
    late EinviteApi api;

    setUp(() {
      calls = [];
      api = EinviteApi(
        client: MockClient((req) async {
          calls.add(req);
          if (req.url.path.endsWith('/checkout')) {
            return _json({
              'data': {
                'order': {'orderNumber': 'EIV-1001'},
                'razorpay': {
                  'keyId': 'rzp_test_x',
                  'orderId': 'order_abc',
                  'amount': 149900,
                  'currency': 'INR',
                  'name': 'HappyWedz',
                  'description': 'Video invitation',
                  'prefill': {
                    'name': 'Asha',
                    'email': 'a@x.in',
                    'contact': '9999999999',
                  },
                },
              },
            });
          }
          return _json({
            'data': {'orderNumber': 'EIV-1001', 'status': 'paid'},
          });
        }),
      );
    });

    tearDown(() => einviteGatewayOpener = realOpener);

    Future<Map<String, dynamic>?> pay(
      WidgetTester tester,
      RazorpayOutcome outcome, {
      List<PaymentOrder>? opened,
    }) async {
      einviteGatewayOpener =
          (
            context, {
            required order,
            required title,
            required description,
            required prefill,
          }) async {
            opened?.add(order);
            expect(prefill.email, 'a@x.in');
            return outcome;
          };
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      return payForInvitation(ctx, api: api, cardId: 'copy-1');
    }

    testWidgets('success verifies the gateway reply and returns the order', (
      tester,
    ) async {
      final opened = <PaymentOrder>[];
      final order = await pay(
        tester,
        const RazorpaySuccess(
          PaymentResult(
            orderId: 'order_abc',
            paymentId: 'pay_1',
            signature: 'sig',
          ),
        ),
        opened: opened,
      );
      expect(opened.single.orderId, 'order_abc');
      expect(opened.single.keyId, 'rzp_test_x');
      expect(opened.single.amountInPaise, 149900);
      expect(calls.first.url.path, '/einvites/cards/copy-1/checkout');
      expect(calls.last.url.path, '/einvites/orders/verify');
      expect(jsonDecode(calls.last.body), {
        'razorpay_order_id': 'order_abc',
        'razorpay_payment_id': 'pay_1',
        'razorpay_signature': 'sig',
      });
      expect(order?['orderNumber'], 'EIV-1001');
    });

    testWidgets('closing checkout resolves null and verifies nothing', (
      tester,
    ) async {
      final order = await pay(tester, const RazorpayDismissed());
      expect(order, isNull);
      expect(calls.where((c) => c.url.path.endsWith('/verify')), isEmpty);
    });

    testWidgets('a gateway failure is reported', (tester) async {
      Object? error;
      try {
        await pay(tester, const RazorpayFailure('Card declined'));
      } catch (e) {
        error = e;
      }
      expect(
        error,
        isA<EinviteApiException>().having(
          (e) => e.message,
          'message',
          'Card declined',
        ),
      );
      expect(calls.where((c) => c.url.path.endsWith('/verify')), isEmpty);
    });
  });

  // ---------------------------------------------------------------------------
  // Video layer maths (einviteDesign.js / exportCard.js)
  // ---------------------------------------------------------------------------

  group('video layers', () {
    test('entrance states match the web curves', () {
      final start = einviteEntranceState('slide-up', 0);
      expect(start.opacity, 0);
      expect(start.dy, kEinviteSlideDistance);
      final end = einviteEntranceState('slide-up', 0.8);
      expect(end.opacity, 1);
      expect(end.dy, 0);
      expect(einviteEntranceState('zoom-in', 0).scale, 0.8);
      expect(einviteEntranceState('reveal', 0.4).reveal, closeTo(0.875, 1e-9));
      expect(einviteEntranceState('none', 0).opacity, 1);
    });

    test('frame counts: 13 for an animation at 15 fps, 1 for none', () {
      expect(einviteAnimationFrameCount('fade', 15), 13);
      expect(einviteAnimationFrameCount('none', 15), 1);
    });

    testWidgets('renderVideoLayers crops each text box and draws its frames', (
      tester,
    ) async {
      final pages = getCardPages({
        'cardType': 'video',
        'video': {'duration': 10},
        'pages': [
          {
            'id': 's1',
            'start': 0,
            'end': 5,
            'fields': [
              {
                'id': 'a',
                'defaultText': 'Asha',
                'animation': 'slide-up',
                'x': 0.1,
                'y': 0.4,
                'width': 0.8,
                'fontSize': 80,
                'color': '#ffffff',
              },
              {
                'id': 'b',
                'defaultText': 'Ravi',
                'animation': 'none',
                'x': 0.2,
                'y': 0.7,
                'width': null,
                'fontSize': 60,
              },
              {'id': 'c', 'defaultText': '   ', 'x': 0.2, 'y': 0.8},
            ],
          },
        ],
      });
      // A plain style: tests cannot download the Google font.
      final result = (await tester.runAsync(
        () => renderVideoLayers(
          pages,
          styleFor: (field, scale) => TextStyle(
            fontSize: field.fontSize * scale,
            height: field.lineHeight,
            color: const Color(0xFF000000),
          ),
        ),
      ))!;
      expect(result.layers.map((l) => l.field), ['a', 'b']);
      expect(result.layers.first.frames, 13);
      expect(result.layers.last.frames, 1);
      expect(result.frames, hasLength(14));
      // PNG signature.
      expect(result.frames.first.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      // Placed near where the box sits on a 720 × 1280 frame.
      final a = result.layers.first;
      expect(a.y, inInclusiveRange(1280 * 0.4 - 40, 1280 * 0.4 + 10));
      expect(a.x, greaterThanOrEqualTo(0));
      expect(result.layers.first.toJson().keys, [
        'scene',
        'field',
        'frames',
        'fps',
        'x',
        'y',
      ]);
    });

    test('ink bounds find the visible pixels', () {
      const w = 4, h = 3;
      final rgba = Uint8List(w * h * 4);
      rgba[(1 * w + 2) * 4 + 3] = 255; // (2,1)
      rgba[(2 * w + 1) * 4 + 3] = 10; // (1,2)
      final ink = einviteInkBounds(rgba, w, h)!;
      expect([ink.x0, ink.y0, ink.x1, ink.y1], [1, 1, 2, 2]);
      expect(einviteInkBounds(Uint8List(w * h * 4), w, h), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // Screens
  // ---------------------------------------------------------------------------

  void phone(WidgetTester tester, [Size size = const Size(400, 900)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('catalogue: filters go to the server, Load more pages', (
    tester,
  ) async {
    phone(tester);
    final urls = <Uri>[];
    final api = EinviteApi(
      client: MockClient((req) async {
        urls.add(req.url);
        final page = int.parse(req.url.queryParameters['page'] ?? '1');
        return _json({
          'success': true,
          'data': [
            {
              ...stillCopy(),
              'id': 'tpl-$page',
              'name': 'Design $page',
              'isTemplate': true,
            },
          ],
          'pagination': {'total': 2},
          'typeCounts': {'wedding_einvite': 2, 'save_the_date': 0, 'video': 1},
        });
      }),
    );
    await tester.pumpWidget(MaterialApp(home: EinviteCatalogScreen(api: api)));
    await tester.pumpAndSettle();

    expect(urls.single.queryParameters['cardType'], 'wedding_einvite');
    expect(urls.single.queryParameters['sort'], 'popular');
    expect(find.text('2 Items'), findsOneWidget);
    expect(find.text('Video Cards (1)'), findsOneWidget);
    expect(find.text('Design 1'), findsOneWidget);

    await tester.tap(find.text('Load more designs'));
    await tester.pumpAndSettle();
    expect(urls.last.queryParameters['page'], '2');
    expect(find.text('Design 2'), findsOneWidget);
    expect(find.text('Load more designs'), findsNothing);

    await tester.tap(find.text('Culture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marathi'));
    await tester.pumpAndSettle();
    expect(urls.last.queryParameters['culture'], 'Marathi');
    expect(urls.last.queryParameters['page'], '1');
    expect(find.text('Culture: Marathi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('share screen: links, guests with Sent tick, RSVPs', (
    tester,
  ) async {
    phone(tester);
    final api = EinviteApi(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/einvites/cards/copy-1')
          return _json({'data': stillCopy()});
        if (path.endsWith('/share-links')) {
          return _json({
            'data': [
              {
                'id': 'L1',
                'label': 'Office',
                'token': 'tk',
                'pageIds': ['p_wedding'],
                'isActive': false,
                'viewCount': 3,
                'rsvpCount': 1,
              },
            ],
          });
        }
        if (path == '/guestlist/user/42') {
          return _json({
            'success': true,
            'guests': [
              {
                'id': 1,
                'name': 'Ravi',
                'phone_number': '9876500001',
                'group': 'Friends',
                'status': 'Attending',
              },
              {'id': 2, 'name': 'Meera', 'email': 'm@x.in', 'group': 'Family'},
            ],
          });
        }
        if (path == '/guestlist/events')
          return _json({'success': true, 'events': const []});
        if (path.endsWith('/sends')) {
          return _json({
            'data': [
              {'guestId': 1, 'channel': 'whatsapp'},
            ],
          });
        }
        if (path.endsWith('/rsvps')) {
          return _json({
            'data': [
              {
                'id': 'r1',
                'guestName': 'Kiran',
                'attending': 'yes',
                'guestCount': 2,
                'events': ['p_haldi'],
                'linkLabel': 'Office',
              },
            ],
            'summary': {
              'responses': 1,
              'yes': 1,
              'no': 0,
              'maybe': 0,
              'headcount': 2,
              'events': const [],
            },
          });
        }
        return _json({'message': 'unexpected $path'}, 404);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: EinviteShareScreen(cardId: 'copy-1', api: api),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Everyone'), findsOneWidget);
    expect(find.text('Office'), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('3 views · 1 reply'), findsOneWidget);
    expect(find.text('Wedding'), findsWidgets);

    await tester.tap(find.text('Send to guests'));
    await tester.pumpAndSettle();
    expect(find.text('Ravi'), findsOneWidget);
    expect(find.text('✓ Sent'), findsOneWidget);
    expect(find.text('Meera'), findsOneWidget);

    await tester.tap(find.textContaining('RSVPs'));
    await tester.pumpAndSettle();
    expect(find.text('Kiran'), findsOneWidget);
    expect(find.textContaining('2 people · Haldi'), findsOneWidget);
    expect(find.text('RSVPs (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('video editor: required text, then pay, then the share screen', (
    tester,
  ) async {
    phone(tester);
    final calls = <http.Request>[];
    final api = EinviteApi(
      client: MockClient((req) async {
        calls.add(req);
        final path = req.url.path;
        if (path == '/einvites/cards/instances') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return _json({
            'data': {
              ...paidVideoTemplate(),
              ...body,
              'id': 'vcopy',
              'isTemplate': false,
              'ownerUserId': 42,
              'isUnlocked': false,
            },
          });
        }
        if (path.endsWith('/checkout')) {
          return _json({
            'data': {
              'order': {'orderNumber': 'EIV-7'},
              'razorpay': {
                'keyId': 'rzp_test_x',
                'orderId': 'order_v',
                'amount': 149900,
              },
            },
          });
        }
        if (path == '/einvites/orders/verify')
          return _json({
            'data': {'orderNumber': 'EIV-7'},
          });
        if (path == '/einvites/cards/vcopy') {
          return _json({
            'data': {
              ...paidVideoTemplate(),
              'id': 'vcopy',
              'isTemplate': false,
              'ownerUserId': 42,
              'isUnlocked': true,
            },
          });
        }
        // An up-to-date video already exists, so nothing renders in the test.
        if (path.endsWith('/render')) {
          return _json({
            'data': {
              'status': 'done',
              'isCurrent': true,
              'url': 'https://x/v.mp4',
            },
          });
        }
        return _json({'data': const []});
      }),
    );
    einviteGatewayOpener =
        (
          context, {
          required order,
          required title,
          required description,
          required prefill,
        }) async => const RazorpaySuccess(
          PaymentResult(orderId: 'order_v', paymentId: 'pay_v', signature: 's'),
        );
    addTearDown(() => einviteGatewayOpener = realOpener);

    await tester.pumpWidget(
      MaterialApp(
        home: EinviteVideoEditorScreen(
          cardId: 'vid-1',
          initialCard: paidVideoTemplate(),
          api: api,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Complete\nPayment'), findsOneWidget);
    expect(find.text('40 characters left'), findsOneWidget);

    // Required box empty: Review is refused.
    await tester.ensureVisible(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('This is required'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Asha & Ravi');
    await tester.pump();
    expect(find.text('29 characters left'), findsOneWidget);
    await tester.ensureVisible(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();

    // The first save copied the design into Your Cards.
    final create = calls.firstWhere(
      (r) => r.url.path == '/einvites/cards/instances',
    );
    final saved = jsonDecode(create.body) as Map<String, dynamic>;
    expect(saved['originalTemplateId'], 'vid-1');
    expect(
      (saved['pages'] as List).single['fields'][0]['defaultText'],
      'Asha & Ravi',
    );

    expect(find.text('Your entered details'), findsOneWidget);
    expect(find.text('Proceed to Pay ₹1,499'), findsOneWidget);
    expect(find.text('Discount (50% off)'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.ensureVisible(find.text('Proceed to Pay ₹1,499'));
    await tester.tap(find.text('Proceed to Pay ₹1,499'));
    await tester.pumpAndSettle();

    expect(
      calls.any((r) => r.url.path == '/einvites/cards/vcopy/checkout'),
      isTrue,
    );
    expect(calls.any((r) => r.url.path == '/einvites/orders/verify'), isTrue);
    // Landed on the sharing hub with the finished video offered.
    expect(find.byType(EinviteShareScreen), findsOneWidget);
    expect(find.text('Your video is ready.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalogue, detail and share screens fit a 320-wide phone', (
    tester,
  ) async {
    phone(tester, const Size(320, 640));
    final api = EinviteApi(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path == '/einvites/cards') {
          return _json({
            'success': true,
            'data': [
              paidVideoTemplate(),
              paidVideoTemplate()..['id'] = 'vid-2',
            ],
            'pagination': {'total': 2},
            'typeCounts': {'video': 2},
          });
        }
        if (path.startsWith('/einvites/cards/functions')) {
          return _json({'data': paidVideoTemplate()});
        }
        if (path == '/einvites/cards/copy-1')
          return _json({'data': stillCopy()});
        if (path == '/guestlist/user/42') {
          return _json({'success': true, 'guests': const []});
        }
        return _json({'data': const []});
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EinviteCatalogScreen(initialCardType: 'video', api: api),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Price'), findsOneWidget);
    expect(find.text('₹1,499'), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Functions card').first);
    await tester.pumpAndSettle();
    expect(find.text('Customise the video'), findsOneWidget);
    expect(find.text('50% OFF'), findsOneWidget);
    expect(find.textContaining('non-refundable'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // A fresh app: the old navigator would keep the catalogue stack.
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: EinviteShareScreen(cardId: 'copy-1', api: api),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Send to guests'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Send to guests'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Your guest list is empty'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Your guest list is empty'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
