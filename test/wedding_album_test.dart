// Wedding Album (Moments+) — model parsing and API-layer tests.
//
// Shapes are the ones `WeddingAlbumDashboard.jsx` reads off the responses of
// `src/services/api/weddingAlbumApi.js`; paths and payloads are that file's.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/wedding_album/data/wedding_album_api.dart';
import 'package:happy_wedz/wedding_album/models/wedding_album_models.dart';

void main() {
  group('models', () {
    test('WeddingAlbum parses settings, space, link and code flag', () {
      final album = WeddingAlbum.fromJson({
        'album': {
          'settings': {
            'isOpen': true,
            'showOnWebsite': false,
            'allowDownload': true,
            'moderationMode': 'auto',
          },
          'space': {
            'usedMb': 1536,
            'limitMb': 2048,
            'remainingMb': 512,
            'percentUsed': 75,
            'freeGb': 2,
            'purchasedGb': 0,
          },
          'link': {
            'url': 'https://happywedz.com/album/tok123',
            'token': 'tok123',
            'viewCount': 1,
            'uploadCount': '4',
          },
          'photographerCodeSet': true,
        },
      });

      expect(album.settings.isOpen, isTrue);
      expect(album.settings.showOnWebsite, isFalse);
      expect(album.settings.allowDownload, isTrue);
      expect(album.settings.moderationMode, 'auto');
      expect(album.space!.usageLabel, '1.50 GB of 2 GB used');
      expect(album.space!.remainingLabel, '512 MB');
      expect(album.space!.fraction, 0.75);
      expect(album.link!.url, 'https://happywedz.com/album/tok123');
      expect(album.link!.uploadCount, 4);
      expect(album.photographerCodeSet, isTrue);
    });

    test('no link means null (the "Create my QR code" state)', () {
      final album = WeddingAlbum.fromJson({
        'album': {'settings': {}, 'link': null},
      });
      expect(album.link, isNull);
      expect(album.space, isNull);
      expect(album.settings.moderationMode, 'review');
    });

    test('link without url is rebuilt from token on the website origin', () {
      final link = AlbumLink.fromJsonOrNull(
        {'token': 'abc'},
        webOrigin: 'https://happywedz.com',
      );
      expect(link!.url, 'https://happywedz.com/album/abc');
    });

    test('space labels match the web rounding', () {
      const small = AlbumSpace(usedMb: 12.4, limitMb: 500, remainingMb: 1536);
      expect(small.usageLabel, '12 MB of 500 MB used');
      expect(small.remainingLabel, '1.5 GB');
      const full = AlbumSpace(usedMb: 2048, limitMb: 2048, remainingMb: 0, percentUsed: 100);
      expect(full.isFull, isTrue);
      expect(const AlbumSpace(remainingMb: 2048).remainingLabel, '2 GB');
    });

    test('packs and checkout', () {
      final packs = AlbumSpacePack.listFrom({
        'packs': [
          {'id': 'gb10', 'storageGb': 10, 'price': 499},
          {'id': 7, 'storageGb': '50', 'price': '1999'},
          {'id': '', 'storageGb': 5, 'price': 1},
        ],
      });
      expect(packs, hasLength(2));
      expect(packs[0].id, 'gb10');
      expect(packs[1].id, 7);
      expect(packs[1].storageGb, 50);
      expect(formatAlbumGb(packs[0].storageGb), '10');

      final checkout = AlbumCheckout.fromJson({
        'razorpay': {
          'keyId': 'rzp_test_x',
          'orderId': 'order_1',
          'amount': 49900,
          'currency': 'INR',
          'name': 'HappyWedz',
          'description': '10 GB',
          'prefill': {'name': 'Riya', 'email': 'r@x.com', 'contact': '99'},
        },
      });
      expect(checkout.isUsable, isTrue);
      expect(checkout.amount, 49900);
      expect(checkout.prefillContact, '99');
    });

    test('media page', () {
      final page = AlbumMediaPage.fromJson({
        'media': [
          {
            'id': 11,
            'url': 'https://cdn/x.jpg',
            'uploaderName': 'Aunt Meena',
            'uploaderKind': 'guest',
            'fileSizeMb': 2.345,
            'fileDeleted': false,
            'moderationStatus': 'pending',
          },
          {'id': 'p2', 'uploaderKind': 'photographer', 'fileDeleted': true},
        ],
        'counts': {'pending': 3, 'approved': 9},
      });
      expect(page.media, hasLength(2));
      expect(page.media[0].id, 11);
      expect(page.media[0].uploaderLabel, 'Aunt Meena');
      expect(page.media[0].isApproved, isFalse);
      expect(page.media[1].uploaderLabel, 'Photographer');
      expect(page.media[1].fileDeleted, isTrue);
      expect(page.pendingCount, 3);
      expect(page.approvedCount, 9);
    });
  });

  group('api', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'auth_token': 'jwt'});
    });

    test('paths, methods, auth header and bodies follow weddingAlbumApi.js', () async {
      final seen = <String>[];
      final bodies = <String, dynamic>{};
      final api = WeddingAlbumApi(
        client: MockClient((req) async {
          final key = '${req.method} ${req.url.path}';
          seen.add(req.url.query.isEmpty ? key : '$key?${req.url.query}');
          expect(req.headers['Authorization'], 'Bearer jwt');
          if (req.body.isNotEmpty) bodies[key] = jsonDecode(req.body);
          final body = switch (req.url.path) {
            final p when p.endsWith('/space/checkout') => {
                'razorpay': {'keyId': 'k', 'orderId': 'o', 'amount': 100},
              },
            final p when p.endsWith('/photographer-code') => {'code': 'ABC123'},
            final p when p.endsWith('/media/reject') => {'message': '1 photo removed.'},
            _ => {'album': {'settings': {}}},
          };
          return http.Response(jsonEncode(body), 200);
        }),
      );

      await api.fetchAlbum('42');
      await api.fetchSpacePacks('42');
      await api.checkoutSpacePack(
        '42',
        const AlbumSpacePack(id: 'gb10', storageGb: 10, price: 499),
      );
      await api.verifySpacePayment('42', orderId: 'o', paymentId: 'p', signature: 's');
      await api.updateSettings('42', {'isOpen': false});
      await api.createLink('42', replace: true);
      expect(await api.revealPhotographerCode('42'), 'ABC123');
      expect(await api.issuePhotographerCode('42'), 'ABC123');
      await api.clearPhotographerCode('42');
      await api.fetchMedia('42', status: AlbumMediaStatus.approved);
      final msg = await api.moderateMedia(
        '42',
        items: const [AlbumMedia(id: 11), AlbumMedia(id: 'x')],
        approve: false,
      );

      expect(seen, [
        'GET /wedding-albums/42',
        'GET /wedding-albums/42/space',
        'POST /wedding-albums/42/space/checkout',
        'POST /wedding-albums/42/space/verify',
        'PATCH /wedding-albums/42/settings',
        'POST /wedding-albums/42/link',
        'GET /wedding-albums/42/photographer-code',
        'POST /wedding-albums/42/photographer-code',
        'DELETE /wedding-albums/42/photographer-code',
        'GET /wedding-albums/42/media?status=approved&page=1&limit=48',
        'POST /wedding-albums/42/media/reject',
      ]);
      expect(bodies['POST /wedding-albums/42/space/checkout'], {'packId': 'gb10'});
      expect(bodies['POST /wedding-albums/42/space/verify'], {
        'razorpay_order_id': 'o',
        'razorpay_payment_id': 'p',
        'razorpay_signature': 's',
      });
      expect(bodies['PATCH /wedding-albums/42/settings'], {'isOpen': false});
      expect(bodies['POST /wedding-albums/42/link'], {'replace': true});
      expect(bodies['POST /wedding-albums/42/media/reject'], {
        'ids': [11, 'x'],
      });
      expect(msg, '1 photo removed.');
    });

    test('server message wins; otherwise fallback + status', () async {
      final withMessage = WeddingAlbumApi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'success': false, 'message': 'No token provided', 'code': 'NO_TOKEN'}),
            401,
          ),
        ),
      );
      await expectLater(
        withMessage.fetchAlbum('1'),
        throwsA(
          isA<WeddingAlbumApiException>()
              .having((e) => e.message, 'message', 'No token provided')
              .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue),
        ),
      );

      final noMessage = WeddingAlbumApi(
        client: MockClient((_) async => http.Response('<html>oops</html>', 502)),
      );
      await expectLater(
        noMessage.fetchAlbum('1'),
        throwsA(
          isA<WeddingAlbumApiException>().having(
            (e) => e.message,
            'message',
            'We could not load your guest photo album. The server answered 502.',
          ),
        ),
      );
    });
  });
}
