// Layout test for the Wedding Album (Guest photos) dashboard: every section
// filled in, at narrow phone widths and the app's 1.2x text-scale clamp,
// without a RenderFlex overflow.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/core/core.dart';
import 'package:happy_wedz/wedding_album/data/wedding_album_api.dart';
import 'package:happy_wedz/wedding_album/ui/wedding_album_dashboard_page.dart';

WeddingAlbumApi _fakeApi({bool withLink = true, bool codeSet = true}) {
  return WeddingAlbumApi(
    client: MockClient((req) async {
      final path = req.url.path;
      Object body;
      if (path.endsWith('/space')) {
        body = {
          'packs': [
            {'id': 'a', 'storageGb': 10, 'price': 499},
            {'id': 'b', 'storageGb': 50, 'price': 1999},
            {'id': 'c', 'storageGb': 200, 'price': 124999},
          ],
        };
      } else if (path.endsWith('/media')) {
        body = {
          'media': [
            for (var i = 0; i < 5; i++)
              {
                'id': i,
                // No url: keeps the test off the network/image cache.
                'url': '',
                'uploaderName': 'A guest with a really very long name number $i',
                'uploaderKind': i == 0 ? 'photographer' : 'guest',
                'fileSizeMb': 12.34,
                'fileDeleted': i == 4,
                'moderationStatus': 'pending',
              },
          ],
          'counts': {'pending': 123, 'approved': 4567},
        };
      } else {
        body = {
          'album': {
            'settings': {
              'isOpen': true,
              'showOnWebsite': true,
              'allowDownload': false,
              'moderationMode': 'review',
            },
            'space': {
              'usedMb': 1900,
              'limitMb': 12288,
              'remainingMb': 10388,
              'percentUsed': 15,
              'freeGb': 2,
              'purchasedGb': 10,
            },
            'link': withLink
                ? {
                    'url': 'https://happywedz.com/album/0123456789abcdef0123456789abcdef',
                    'viewCount': 12,
                    'uploadCount': 1,
                  }
                : null,
            'photographerCodeSet': codeSet,
          },
        };
      }
      return http.Response(jsonEncode(body), 200);
    }),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'auth_token': 'jwt'}));

  for (final width in [320.0, 360.0]) {
    for (final withLink in [true, false]) {
      testWidgets('dashboard @ ${width}px, 1.2x text, link=$withLink: no overflow', (tester) async {
        const height = 5000.0;
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = Size(width, height);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, height),
                textScaler: const TextScaler.linear(1.2),
              ),
              child: WeddingAlbumDashboardPage(
                websiteId: '42',
                websiteName: 'Riya Sharma & Arjun Mehta-Kapoor',
                api: _fakeApi(withLink: withLink, codeSet: !withLink),
              ),
            ),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }

        final error = tester.takeException();
        expect(error, isNull, reason: 'Layout error: $error');
        expect(find.text('Space'), findsOneWidget);
        expect(find.text('+200 GB'), findsOneWidget);
        expect(find.text('₹1,24,999'), findsOneWidget);
        expect(find.text('Waiting (123)'), findsOneWidget);
        expect(find.text('Approve all 5 on this page'), findsOneWidget);
        expect(
          find.text(withLink ? 'Make a new code' : 'Create my QR code'),
          findsOneWidget,
        );

        // Dispose the page so its poll timer is cancelled.
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
