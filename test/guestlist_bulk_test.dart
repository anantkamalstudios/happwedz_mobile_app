// Guest list — selection, bulk WhatsApp, guest-list email and Excel export,
// ported from the website's Guests.jsx / EmailModal.jsx.
//
// No live requests: the HTTP tests use a MockClient, and the dashboard
// widget tests never send anything.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/core/core.dart';
import 'package:happy_wedz/guestlist/guest_bulk_actions.dart';
import 'package:happy_wedz/guestlist/guest_bulk_screens.dart';
import 'package:happy_wedz/guestlist/guestlist.dart';

Guest _guest(int id, String name, {String phone = '', String email = ''}) =>
    Guest(
      id: id,
      name: name,
      group: 'Family',
      status: 'Pending',
      companions: 0,
      type: 'Adult',
      menu: 'Veg',
      phoneNumber: phone,
      email: email,
    );

Future<void> _pumpPhone(
  WidgetTester tester,
  Widget child, {
  double width = 320,
  double height = 800,
}) async {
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
        child: child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
}

final _xlsxBytes = <int>[0x50, 0x4B, 0x03, 0x04, 1, 2, 3, 4];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'user_id': 1234,
      'auth_token': 'test-token',
      'user_name': 'Priya',
      'user_email': 'priya@example.com',
    });
  });

  group('WhatsApp helpers (web sanitizePhone)', () {
    test('strips what the website strips, and one leading 0', () {
      expect(sanitizeWhatsAppPhone('+91 98765-43210'), '919876543210');
      expect(sanitizeWhatsAppPhone('(098) 765.43210'), '9876543210');
      expect(sanitizeWhatsAppPhone(null), '');
      expect(isValidWhatsAppPhone(sanitizeWhatsAppPhone('98x65')), isFalse);
      expect(isValidWhatsAppPhone(''), isFalse);
    });

    test('a bare 10-digit number gets India\'s country code', () {
      expect(whatsAppDialNumber('9876543210'), '919876543210');
      expect(whatsAppDialNumber('919876543210'), '919876543210');
      final uri = whatsAppUri('9876543210', 'Hi there\nLine 2');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/919876543210');
      expect(uri.queryParameters['text'], 'Hi there\nLine 2');
    });

    test('the template is the website\'s, verbatim', () {
      expect(
        kGuestWhatsAppTemplate,
        startsWith('We, the family of [Family Name],'),
      );
      expect(
        kGuestWhatsAppTemplate,
        endsWith('Your presence means a lot to us.'),
      );
    });

    test(
      'recipients: invalid / missing numbers skipped, duplicates merged',
      () {
        final r = resolveWhatsAppRecipients([
          (name: 'Asha', phone: '98765 43210'),
          (name: 'Rohit', phone: ''),
          (name: 'Meera', phone: 'call me'),
          (name: 'Asha +1', phone: '+91 9876543210'),
          (name: 'Kiran', phone: '0044 7700 900123'),
        ]);
        expect(r.valid.map((e) => e.name), ['Asha', 'Kiran']);
        expect(r.skipped, ['Rohit', 'Meera']);
      },
    );
  });

  group('email composer logic (EmailModal)', () {
    test('splits on commas, semicolons and spaces; reports like the web', () {
      final r = parseEmailInput('a@x.com, b@y.org;bad  c@z.in', ['c@z.in']);
      expect(r.added, ['a@x.com', 'b@y.org']);
      expect(r.error, 'Invalid email: bad');

      final dup = parseEmailInput('c@z.in d@z.in', ['c@z.in', 'd@z.in']);
      expect(dup.added, isEmpty);
      expect(dup.error, 'Emails already added: c@z.in, d@z.in');

      expect(
        parseEmailInput('nope', []).error,
        'Please enter a valid email address',
      );
      expect(
        parseEmailInput('a@x.com', ['a@x.com']).error,
        'This email is already added',
      );
      expect(parseEmailInput('  ', []).error, 'Please enter an email address');
    });

    test('payload matches handleSendGuestListEmail', () {
      const draft = GuestListEmailDraft(
        to: ['a@x.com'],
        subject: '  ',
        message: ' Hello ',
      );
      expect(draft.toPayload(7), {
        'userId': 7,
        'toEmail': ['a@x.com'],
        'subject': 'Guest List',
        'message': 'Hello',
      });
      const withCc = GuestListEmailDraft(
        to: ['a@x.com'],
        cc: ['c@x.com'],
        bcc: ['b@x.com'],
        subject: 'List',
        message: '',
      );
      expect(withCc.toPayload(7)['ccEmail'], ['c@x.com']);
      expect(withCc.toPayload(7)['bccEmail'], ['b@x.com']);
    });
  });

  group('GuestListBulkApi', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('guest_export'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('Excel: authorised GET, saved under the server\'s filename', () async {
      http.Request? seen;
      final api = GuestListBulkApi(
        client: MockClient((req) async {
          seen = req;
          return http.Response.bytes(
            _xlsxBytes,
            200,
            headers: {
              'content-type':
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              'content-disposition':
                  'attachment; filename="guest-list-2026-12-12.xlsx"',
            },
          );
        }),
        saveDirectory: () async => dir,
      );
      final file = await api.downloadExcel();
      expect(seen!.method, 'GET');
      expect(
        seen!.url.toString(),
        'https://api.happywedz.com/guestlist/export/excel',
      );
      expect(seen!.headers['Authorization'], 'Bearer test-token');
      expect(file.path, endsWith('guest-list-2026-12-12.xlsx'));
      expect(file.readAsBytesSync(), _xlsxBytes);
    });

    test('Excel: dated fallback name without Content-Disposition', () async {
      final api = GuestListBulkApi(
        client: MockClient(
          (_) async => http.Response.bytes(
            _xlsxBytes,
            200,
            headers: {'content-type': 'application/octet-stream'},
          ),
        ),
        saveDirectory: () async => dir,
        clock: () => DateTime(2027, 3, 4),
      );
      final file = await api.downloadExcel();
      expect(file.path, endsWith('guest-list-2027-03-04.xlsx'));
    });

    test('Excel: a JSON error is never saved as a spreadsheet', () async {
      final api = GuestListBulkApi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'success': false, 'message': 'No token provided'}),
            401,
            headers: {'content-type': 'application/json'},
          ),
        ),
        saveDirectory: () async => dir,
      );
      await expectLater(
        api.downloadExcel(),
        throwsA(
          isA<GuestBulkException>().having(
            (e) => e.message,
            'message',
            'Please sign in again.',
          ),
        ),
      );
      expect(dir.listSync(), isEmpty);
    });

    test('Excel: a 200 that is not an .xlsx is rejected', () async {
      final api = GuestListBulkApi(
        client: MockClient(
          (_) async => http.Response(
            '<html>oops</html>',
            200,
            headers: {'content-type': 'text/html'},
          ),
        ),
        saveDirectory: () async => dir,
      );
      await expectLater(
        api.downloadExcel(),
        throwsA(isA<GuestBulkException>()),
      );
      expect(dir.listSync(), isEmpty);
    });

    test('Content-Disposition names are made path-safe', () {
      // "../x.xlsx" -> ".._x.xlsx", which starts with a dot: refused.
      expect(
        filenameFromContentDisposition('attachment; filename="../x.xlsx"'),
        isNull,
      );
      expect(
        filenameFromContentDisposition(
          'attachment; filename="guest list.xlsx"',
        ),
        'guest_list.xlsx',
      );
      expect(
        filenameFromContentDisposition('attachment; filename="a.pdf"'),
        isNull,
      );
      expect(filenameFromContentDisposition(null), isNull);
    });

    test('email: posts the web payload and accepts {success: true}', () async {
      http.Request? seen;
      final api = GuestListBulkApi(
        client: MockClient((req) async {
          seen = req;
          return http.Response(jsonEncode({'success': true}), 200);
        }),
      );
      await api.sendGuestListEmail(
        const GuestListEmailDraft(
          to: ['a@x.com', 'b@x.com'],
          subject: 'Guest List',
          message: 'Here it is',
        ),
      );
      expect(seen!.method, 'POST');
      expect(seen!.url.path, '/guestlist/send-guestlist-email');
      expect(seen!.headers['Authorization'], 'Bearer test-token');
      expect(jsonDecode(seen!.body), {
        'userId': 1234,
        'toEmail': ['a@x.com', 'b@x.com'],
        'subject': 'Guest List',
        'message': 'Here it is',
      });
    });

    test('email: reads sent and failed from the reply', () async {
      final api = GuestListBulkApi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'success': true,
              'sent': 1,
              'failed': ['b@x.com'],
            }),
            200,
          ),
        ),
      );
      final result = await api.sendGuestListEmail(
        const GuestListEmailDraft(
          to: ['a@x.com', 'b@x.com'],
          subject: 'Hi',
          message: 'm',
        ),
      );
      expect(result.sent, 1);
      expect(result.failed, ['b@x.com']);
    });

    test('email: more than 200 addresses is refused before sending', () async {
      var called = false;
      final api = GuestListBulkApi(
        client: MockClient((_) async {
          called = true;
          return http.Response(jsonEncode({'success': true}), 200);
        }),
      );
      await expectLater(
        api.sendGuestListEmail(
          GuestListEmailDraft(
            to: [for (var i = 0; i < 201; i++) 'g$i@x.com'],
            subject: 's',
            message: 'm',
          ),
        ),
        throwsA(isA<GuestBulkException>()),
      );
      expect(called, isFalse);
    });

    test('email: the 429 hourly limit message is shown as sent', () async {
      final api = GuestListBulkApi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'success': false,
              'message': 'Too many emails. Try again in 42 minutes.',
            }),
            429,
          ),
        ),
      );
      await expectLater(
        api.sendGuestListEmail(
          const GuestListEmailDraft(to: ['a@x.com'], subject: 's', message: 'm'),
        ),
        throwsA(
          isA<GuestBulkException>().having(
            (e) => e.message,
            'message',
            'Too many emails. Try again in 42 minutes.',
          ),
        ),
      );
    });

    test('email: the server\'s message is surfaced on failure', () async {
      final api = GuestListBulkApi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'success': false, 'message': 'SMTP down'}),
            500,
          ),
        ),
      );
      await expectLater(
        api.sendGuestListEmail(
          const GuestListEmailDraft(
            to: ['a@x.com'],
            subject: 's',
            message: 'm',
          ),
        ),
        throwsA(
          isA<GuestBulkException>().having(
            (e) => e.message,
            'message',
            'SMTP down',
          ),
        ),
      );
    });
  });

  group('dashboard selection', () {
    final seeded = [
      _guest(1, 'Asha Menon', phone: '9876543210', email: 'asha@example.com'),
      _guest(2, 'Rohit Deshpande', phone: '9123456780'),
      _guest(3, 'Kiran', email: 'kiran@example.com'),
    ];

    for (final width in [320.0, 414.0]) {
      testWidgets('long-press selects; header + bulk bar fit at ${width}px', (
        tester,
      ) async {
        await _pumpPhone(
          tester,
          GuestListDashboard(debugInitialGuests: seeded),
          width: width,
          height: 1800,
        );
        expect(
          find.byKey(const ValueKey('guestlist.selectionHeader')),
          findsNothing,
        );

        await tester.longPress(find.text('Asha Menon'));
        await tester.pump(const Duration(seconds: 1));

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('guestlist.selectionHeader')),
          findsOneWidget,
        );
        expect(find.text('1 selected'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('guestlist.bulkWhatsApp')),
          findsOneWidget,
        );
        // // The guest-list email is not offered for selected guests.
        // expect(
        //   find.byKey(const ValueKey('guestlist.bulkEmail')),
        //   findsNothing,
        // );
        // Back since backend confirmed the email carries no guest list.
        expect(
          find.byKey(const ValueKey('guestlist.bulkEmail')),
          findsOneWidget,
        );
        // The Add Guest FAB steps aside for the bar.
        expect(find.text('Add Guest'), findsNothing);

        // Select all shown guests, then clear them.
        await tester.tap(find.byKey(const ValueKey('guestlist.selectAll')));
        await tester.pump();
        expect(find.text('3 selected'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('guestlist.selectAll')));
        await tester.pump();
        expect(find.text('Tap guests to select them'), findsOneWidget);
        final bulk = tester.widget<ButtonStyleButton>(
          find.byKey(const ValueKey('guestlist.bulkWhatsApp')),
        );
        expect(bulk.onPressed, isNull);

        await tester.tap(find.text('Done'));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('guestlist.selectionHeader')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the menu offers Excel, email, WhatsApp, e-invites, select', (
      tester,
    ) async {
      await _pumpPhone(
        tester,
        GuestListDashboard(debugInitialGuests: seeded),
        height: 1800,
      );
      await tester.tap(find.byKey(const ValueKey('guestlist.moreMenu')));
      await tester.pumpAndSettle();
      expect(find.text('Download Excel'), findsOneWidget);
      expect(find.text('Send by email'), findsOneWidget);
      expect(find.text('WhatsApp message'), findsOneWidget);
      expect(find.text('E-invite cards'), findsOneWidget);
      expect(find.text('Select guests'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bulk email prefills To with the selected guests\' emails', (
      tester,
    ) async {
      await _pumpPhone(
        tester,
        GuestListDashboard(debugInitialGuests: seeded),
        height: 1800,
      );
      await tester.longPress(find.text('Asha Menon'));
      await tester.pump();
      await tester.tap(find.text('Rohit Deshpande')); // no email
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('guestlist.bulkEmail')));
      await tester.pumpAndSettle();
      expect(find.text('New mail'), findsOneWidget);
      expect(
        find.widgetWithText(InputChip, 'asha@example.com'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('email from the menu opens with an empty To', (
      tester,
    ) async {
      await _pumpPhone(
        tester,
        GuestListDashboard(debugInitialGuests: seeded),
        height: 1800,
      );
      // Nobody selected, so nobody is prefilled.
      // await tester.longPress(find.text('Asha Menon'));
      // await tester.pump();
      // Replaced: the guest-list email must never be prefilled with guests.
      // await tester.tap(find.text('Rohit Deshpande')); // no email
      // await tester.pump();
      // expect(find.text('2 selected'), findsOneWidget);
      //
      // await tester.tap(find.byKey(const ValueKey('guestlist.bulkEmail')));
      // await tester.pumpAndSettle();
      // expect(find.text('New mail'), findsOneWidget);
      // expect(
      //   find.widgetWithText(InputChip, 'asha@example.com'),
      //   findsOneWidget,
      // );
      // expect(find.text('Priya (priya@example.com)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guestlist.moreMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send by email'));
      await tester.pumpAndSettle();
      expect(find.text('New mail'), findsOneWidget);
      expect(
        find.widgetWithText(InputChip, 'asha@example.com'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('bulk WhatsApp opens the web\'s message modal', (tester) async {
      await _pumpPhone(
        tester,
        GuestListDashboard(debugInitialGuests: seeded),
        height: 1800,
      );
      await tester.longPress(find.text('Asha Menon'));
      await tester.pump();
      await tester.tap(find.text('Rohit Deshpande'));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('guestlist.bulkWhatsApp')));
      await tester.pumpAndSettle();
      expect(find.text('Customize WhatsApp Message'), findsOneWidget);
      expect(find.text('To: 2 guests'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('guestlist.whatsappMessage')),
      );
      expect(field.controller!.text, kGuestWhatsAppTemplate);

      // An empty message is refused, as on the website.
      await tester.enterText(
        find.byKey(const ValueKey('guestlist.whatsappMessage')),
        '   ',
      );
      await tester.tap(find.text('Send on WhatsApp'));
      await tester.pump();
      expect(find.text('Please enter a message'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Customize WhatsApp Message'), findsNothing);
    });
  });

  group('composer + sender widgets', () {
    testWidgets('composer: commits typed addresses and validates', (
      tester,
    ) async {
      GuestListEmailDraft? sent;
      await _pumpPhone(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GuestListEmailScreen(
                      onSend: (d) async {
                        sent = d;
                        return null;
                      },
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('guestlist.email.send')));
      await tester.pump();
      expect(
        find.text('Please add at least one recipient email'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('guestlist.email.to')),
        'not-an-email',
      );
      await tester.tap(find.byKey(const ValueKey('guestlist.email.send')));
      await tester.pump();
      expect(find.text('Please enter a valid email address'), findsOneWidget);
      expect(sent, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('guestlist.email.to')),
        'caterer@x.com',
      );
      await tester.tap(find.byKey(const ValueKey('guestlist.email.send')));
      await tester.pumpAndSettle();
      expect(sent, isNotNull);
      expect(sent!.to, ['caterer@x.com']);
      expect(sent!.subject, 'Guest List');
      expect(find.text('New mail'), findsNothing); // closed on success
      expect(tester.takeException(), isNull);
    });

    testWidgets('sender walks the recipients one by one', (tester) async {
      final opened = <Uri>[];
      await _pumpPhone(
        tester,
        Scaffold(
          body: BulkWhatsAppSender(
            recipients: const [
              WhatsAppRecipient(name: 'Asha', phone: '9876543210'),
              WhatsAppRecipient(name: 'Kiran', phone: '447700900123'),
            ],
            message: 'Hello',
            launcher: (uri) async {
              opened.add(uri);
              return true;
            },
          ),
        ),
      );
      expect(find.text('Open WhatsApp for Asha (1/2)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guestlist.whatsappNext')));
      await tester.pump();
      expect(opened.single.path, '/919876543210');
      expect(find.text('Open WhatsApp for Kiran (2/2)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guestlist.whatsappNext')));
      await tester.pump();
      expect(opened.last.path, '/447700900123');
      expect(find.text('Done'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
