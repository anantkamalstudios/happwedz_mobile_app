import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_wedz/notifications/notification_api.dart';
import 'package:happy_wedz/notifications/notification_settings_screen.dart';
import 'package:happy_wedz/notifications/notifications_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Couple-app push contract (backend/src/USER_APP_PUSH.md, 2026-12-15).
void main() {
  late List<http.Request> calls;

  NotificationApi apiWith(
    Map<String, Object> Function(http.Request) respond, {
    int status = 200,
  }) {
    calls = [];
    return NotificationApi(
      client: MockClient((req) async {
        calls.add(req);
        return http.Response(json.encode(respond(req)), status);
      }),
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'auth_token': 'tok123'});
  });

  group('device token', () {
    test('register posts token, platform and version with the login token',
        () async {
      final api = apiWith((_) => {'success': true});
      await api.registerDevice(
        token: 'fcm-abc',
        platform: 'android',
        appVersion: '1.0.25',
      );
      final r = calls.single;
      expect(r.method, 'POST');
      expect(r.url.path, '/devices');
      expect(r.headers['Authorization'], 'Bearer tok123');
      expect(json.decode(r.body), {
        'token': 'fcm-abc',
        'platform': 'android',
        'appVersion': '1.0.25',
      });
    });

    test('remove sends DELETE /devices with the token', () async {
      final api = apiWith((_) => {'success': true, 'removed': 1});
      await api.removeDevice('fcm-abc');
      expect(calls.single.method, 'DELETE');
      expect(calls.single.url.path, '/devices');
      expect(json.decode(calls.single.body), {'token': 'fcm-abc'});
    });

    test('a 403 (vendor token) is an error', () async {
      final api = apiWith((_) => {'success': false}, status: 403);
      expect(
        () => api.registerDevice(
            token: 't', platform: 'ios', appVersion: '1'),
        throwsA(isA<NotificationApiException>()),
      );
    });
  });

  group('bell list', () {
    Map<String, Object> page(http.Request _) => {
          'success': true,
          'items': [
            {
              'id': 981,
              'type': 'chat_message',
              'category': 'chat',
              'title': 'Studio Lumière (2)',
              'body': 'Yes, we are free on 12 Feb!',
              'data': {
                'type': 'chat_message',
                'id': '42',
                'conversationId': 42,
                'count': 2,
              },
              'createdAt': '2026-12-15T06:30:00.000Z',
              'isRead': false,
            },
            {
              'id': 980,
              'type': 'booking_confirmed',
              'category': 'bookings',
              'title': 'Hotel booking confirmed',
              'body': 'See you in Goa!',
              'data': {'type': 'booking_confirmed', 'id': 'TJ1'},
              'createdAt': '2026-12-14T06:30:00.000Z',
              'isRead': true,
            },
          ],
          'unreadCount': 4,
          'page': 1,
          'limit': 20,
          'hasMore': false,
        };

    test('parses items and asks for the right page', () async {
      final api = apiWith(page);
      final result = await api.fetchNotifications(page: 2, limit: 20);
      expect(calls.single.url.path, '/notifications');
      expect(calls.single.url.queryParameters, {'page': '2', 'limit': '20'});
      expect(result.unreadCount, 4);
      expect(result.hasMore, isFalse);
      expect(result.items, hasLength(2));
      final chat = result.items.first;
      expect(chat.id, '981');
      expect(chat.isRead, isFalse);
      expect(chat.category, 'chat');
    });

    test('pushData turns list data into the string map a push carries',
        () async {
      final api = apiWith(page);
      final chat = (await api.fetchNotifications()).items.first;
      expect(chat.pushData, {
        'type': 'chat_message',
        'id': '42',
        'conversationId': '42',
        'count': '2',
        'notificationId': '981',
        'category': 'chat',
      });
    });

    test('mark read / read-all return the new unread count', () async {
      final api = apiWith((r) => {
            'success': true,
            'unreadCount': r.url.path.endsWith('read-all') ? 0 : 3,
          });
      expect(await api.markRead('981'), 3);
      expect(calls.last.method, 'PATCH');
      expect(calls.last.url.path, '/notifications/981/read');
      expect(await api.markAllRead(), 0);
      expect(calls.last.url.path, '/notifications/read-all');
    });

    testWidgets('screen shows rows, unread first state, and an empty state',
        (tester) async {
      final api = apiWith(page);
      await tester.pumpWidget(
        MaterialApp(home: NotificationsScreen(api: api)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Studio Lumière (2)'), findsOneWidget);
      expect(find.text('Hotel booking confirmed'), findsOneWidget);
      expect(find.byTooltip('Mark all as read'), findsOneWidget);

      final empty = apiWith((_) => {
            'success': true,
            'items': <Object>[],
            'unreadCount': 0,
            'hasMore': false,
          });
      await tester.pumpWidget(
        MaterialApp(home: NotificationsScreen(key: UniqueKey(), api: empty)),
      );
      await tester.pumpAndSettle();
      expect(find.text('No notifications yet'), findsOneWidget);
    });
  });

  group('settings', () {
    Map<String, Object> settings(http.Request r) => {
          'success': true,
          'categories': {'chat': true, 'offers': false, 'account': true},
          'available': [
            {'key': 'chat', 'label': 'Chat with vendors', 'enabled': true, 'locked': false},
            {'key': 'offers', 'label': 'Offers & tips', 'enabled': r.method == 'PUT', 'locked': false},
            {'key': 'account', 'label': 'Account & security', 'enabled': true, 'locked': true},
          ],
          'quietHours': {
            'start': '22:00',
            'end': '08:00',
            'timezone': 'Asia/Kolkata',
            'note': 'Only urgent notifications are pushed in these hours.',
          },
        };

    test('parses categories with the locked account toggle', () async {
      final s = await apiWith(settings).fetchSettings();
      expect(s.categories.map((c) => c.key), ['chat', 'offers', 'account']);
      expect(s.categories.last.locked, isTrue);
      expect(s.categories[1].enabled, isFalse);
      expect(s.quietStart, '22:00');
    });

    testWidgets('turning Offers on sends only that category', (tester) async {
      final api = apiWith(settings);
      await tester.pumpWidget(
        MaterialApp(home: NotificationSettingsScreen(api: api)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Always on'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('notifSetting.offers')));
      await tester.pumpAndSettle();
      final put = calls.last;
      expect(put.method, 'PUT');
      expect(json.decode(put.body), {
        'categories': {'offers': true},
      });
    });
  });

  test('timeAgo', () {
    final now = DateTime(2026, 12, 15, 12);
    expect(timeAgo(now.subtract(const Duration(seconds: 20)), now: now),
        'Just now');
    expect(timeAgo(now.subtract(const Duration(minutes: 5)), now: now),
        '5 min ago');
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now: now),
        '3 h ago');
    expect(timeAgo(now.subtract(const Duration(days: 1)), now: now),
        '1 day ago');
    expect(timeAgo(DateTime(2026, 11, 2), now: now), '2 Nov 2026');
    expect(timeAgo(null), '');
  });
}
