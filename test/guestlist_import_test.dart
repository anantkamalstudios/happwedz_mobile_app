// Guest list — bulk import parsing, ceremony (wedding event) JSON, and the
// layouts of the two new screens at the 1.2x text-scale clamp.
//
// The parsing rules are the website's (`BulkImportModal.jsx`): header row
// found in the first ten rows, column names normalised, type/menu/status
// mapped through the server's value lists, nameless rows counted.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/core/core.dart';
import 'package:happy_wedz/guestlist/bulk_import_screen.dart';
import 'package:happy_wedz/guestlist/guest_import_parser.dart';
import 'package:happy_wedz/guestlist/guestlist.dart';
import 'package:happy_wedz/guestlist/wedding_events_api.dart';
import 'package:happy_wedz/guestlist/wedding_events_screen.dart';

/// A minimal but real .xlsx: workbook, rels, shared strings and one sheet.
Uint8List buildXlsx(String sheetXml, {List<String> shared = const []}) {
  final archive = Archive();
  void add(String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('[Content_Types].xml', '<?xml version="1.0"?><Types/>');
  add(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Guests" sheetId="1" r:id="rId7"/></sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId7" Type="worksheet" Target="worksheets/guests.xml"/>'
        '</Relationships>',
  );
  add(
    'xl/sharedStrings.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '${shared.map((s) => '<si><t>$s</t></si>').join()}</sst>',
  );
  add(
    'xl/worksheets/guests.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetData>$sheetXml</sheetData></worksheet>',
  );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('normalise + header detection', () {
    test('normalizeImportKey strips case, spaces and punctuation', () {
      expect(normalizeImportKey(' Guest Name '), 'guestname');
      expect(normalizeImportKey('Phone_Number'), 'phonenumber');
      expect(normalizeImportKey('E-mail'), 'email');
      expect(normalizeImportKey(null), '');
    });

    test('a title above the headers is skipped', () {
      final rows = importRowsFromGrid([
        ['Our Wedding Guest List', '', ''],
        ['', '', ''],
        ['Full Name', 'Mobile', 'Relation'],
        ['Rahul', '9876543210', 'Friends'],
      ]);
      expect(rows, hasLength(1));
      expect(rows.single['Full Name'], 'Rahul');
      expect(rows.single['Relation'], 'Friends');
    });

    test('importCellText drops the .0 a spreadsheet adds to phone numbers', () {
      expect(importCellText(9876543210.0), '9876543210');
      expect(importCellText(1.5), '1.5');
      expect(importCellText(42), '42');
      expect(importCellText(null), '');
    });

    test('companions read like parseInt and never go negative', () {
      expect(parseImportCompanions('2 people'), 2);
      expect(parseImportCompanions('1.5'), 1);
      expect(parseImportCompanions('-3'), 0);
      expect(parseImportCompanions('x'), 0);
      expect(parseImportCompanions(3.0), 3);
    });
  });

  group('row → guest (processImportRows)', () {
    test('maps type, menu and status exactly as the server does', () {
      final result = processImportRows([
        {
          'Name': 'Asha',
          'Type': 'kid',
          'Menu': 'Jain',
          'RSVP': 'no',
          'Plus Ones': '2',
          'Seat Number': 'T-4',
          'Email': 'asha@example.com',
          'Phone': '+91 98765 43210',
        },
        {'Name': 'Ravi', 'Menu': 'chicken', 'Status': 'yes'},
        {'Name': 'Meera'},
      ]);
      expect(result.error, isNull);
      final a = result.guests[0];
      expect(a.type, 'Child');
      expect(a.menu, 'Veg');
      expect(a.status, 'Not Attending');
      expect(a.companions, 2);
      expect(a.seatNumber, 'T-4');
      expect(a.email, 'asha@example.com');
      expect(a.phoneNumber, '+91 98765 43210');
      expect(result.guests[1].menu, 'NonVeg');
      expect(result.guests[1].status, 'Attending');
      // Blanks default as on the server: Adult / All / Pending.
      expect(result.guests[2].type, 'Adult');
      expect(result.guests[2].menu, 'All');
      expect(result.guests[2].status, 'Pending');
    });

    test('rows with no name are counted, not silently lost', () {
      final result = processImportRows([
        {'Name': 'Asha'},
        {'Name': '', 'Phone': '123'},
        {'Name': '  '},
      ]);
      expect(result.guests, hasLength(1));
      expect(result.droppedRows, 2);
    });

    test('no name column at all is an error with the website wording', () {
      final result = processImportRows([
        {'Person': 'Asha'},
      ]);
      expect(result.hasGuests, isFalse);
      expect(result.error, contains("'Name' column"));
    });

    test('group falls back to city and matches an existing group by name', () {
      final result = processImportRows(
        [
          {'Name': 'Asha', 'City': 'pune'},
          {'Name': 'Ravi', 'Group': 'Bride Family', 'City': 'Nashik'},
        ],
        groups: [(id: '7', name: 'Pune'), (id: '9', name: 'Bride Family')],
      );
      expect(result.guests[0].groupId, '7');
      expect(result.guests[0].groupName, 'Pune');
      expect(result.guests[0].city, 'pune');
      expect(result.guests[1].groupId, '9');
      expect(result.guests[1].city, 'Nashik');
    });

    test('rows from the photo endpoint go through the same reader', () {
      final result = processImportRows([
        {'name': 'Kavita Rao', 'phone_number': '9876543210', 'email': null},
      ]);
      expect(result.guests.single.name, 'Kavita Rao');
      expect(result.guests.single.phoneNumber, '9876543210');
      expect(result.guests.single.email, '');
    });
  });

  group('CSV and pasted text', () {
    test('CSV with BOM, CRLF and quoted commas keeps phone numbers as text', () {
      const csv = '﻿Name,Phone,City\r\n'
          '"Sharma, Rahul",+919876543210,Pune\r\n'
          'Pooja,09876543211,Nashik\r\n';
      final grid = parseDelimitedGrid(csv);
      expect(grid, hasLength(3));
      expect(grid[1][0], 'Sharma, Rahul');
      expect(grid[1][1], '+919876543210');
      expect(grid[2][1], '09876543211');
    });

    test('tab-separated text (what Excel copies) is detected', () {
      final result = parsePastedGuests('Name\tMobile\nAsha\t98765\nRavi\t12345');
      expect(result.guests.map((g) => g.name), ['Asha', 'Ravi']);
      expect(result.guests.first.phoneNumber, '98765');
    });

    test('pasted rows without a header are read positionally', () {
      final result = parsePastedGuests(
        'Rahul Sharma, rahul@example.com, 9876543210, Groom Family, Adult, NonVeg, 1\n'
        'Pooja Patel, pooja@example.com, 9876543211\n',
      );
      expect(result.guests, hasLength(2));
      final r = result.guests.first;
      expect(r.email, 'rahul@example.com');
      expect(r.phoneNumber, '9876543210');
      expect(r.groupName, 'Groom Family');
      expect(r.menu, 'NonVeg');
      expect(r.companions, 1);
    });

    test('empty paste asks for text', () {
      expect(parsePastedGuests('  ').error, isNotNull);
    });

    test('the sample CSV imports cleanly', () {
      final result = parseSpreadsheetGuests(
        Uint8List.fromList(utf8.encode(kGuestImportSampleCsv)),
        'happywedz_guest_template.csv',
      );
      expect(result.error, isNull);
      expect(result.guests, hasLength(3));
      expect(result.guests[2].type, 'Child');
      expect(result.guests[0].seatNumber, 'Table-1');
    });
  });

  group('xlsx', () {
    test('reads shared/inline strings, numbers and gaps from the first sheet', () {
      final bytes = buildXlsx(
        shared: ['Guest List 2026', 'Name', 'Phone', 'Menu', 'Asha', 'veg'],
        '<row r="1"><c r="A1" t="s"><v>0</v></c></row>'
        '<row r="3"><c r="A3" t="s"><v>1</v></c><c r="B3" t="s"><v>2</v></c>'
        '<c r="D3" t="s"><v>3</v></c></row>'
        '<row r="4"><c r="A4" t="s"><v>4</v></c><c r="B4"><v>9876543210</v></c>'
        '<c r="D4" t="s"><v>5</v></c></row>'
        '<row r="5"><c r="A5" t="inlineStr"><is><t>Ravi</t></is></c>'
        '<c r="B5"><v>9.87654321E9</v></c></row>',
      );
      final grid = readXlsxGrid(bytes);
      expect(grid[0], ['Guest List 2026']);
      expect(grid[1], isEmpty);
      expect(grid[2], ['Name', 'Phone', '', 'Menu']);

      final result = parseSpreadsheetGuests(bytes, 'guests.xlsx');
      expect(result.error, isNull);
      expect(result.guests.map((g) => g.name), ['Asha', 'Ravi']);
      expect(result.guests[0].phoneNumber, '9876543210');
      expect(result.guests[0].menu, 'Veg');
      expect(result.guests[1].phoneNumber, '9876543210');
    });

    test('legacy .xls is refused with a way forward', () {
      final ole = Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0, 0]);
      final result = parseSpreadsheetGuests(ole, 'guests.xls');
      expect(result.error, contains('.xlsx or .csv'));
    });

    test('a corrupt .xlsx gives the website error, not a crash', () {
      final result = parseSpreadsheetGuests(
        Uint8List.fromList([0x50, 0x4B, 1, 2, 3, 4]),
        'broken.xlsx',
      );
      expect(result.error, contains('Failed to read file'));
    });
  });

  group('bulk payload', () {
    List<ImportedGuest> rows() => processImportRows([
          {'Name': ' Asha ', 'City': 'Pune', 'Email': '', 'Seat': ''},
          {'Name': 'Ravi', 'Group': 'pune'},
          {'Name': 'Meera', 'Group': 'Nashik', 'Companions': '2'},
          {'Name': 'Kiran'},
        ]).guests;

    test('missing groups are listed once, case-insensitively', () {
      expect(missingImportGroups(rows(), {}), ['Pune', 'Nashik']);
      expect(missingImportGroups(rows(), {'pune': '1'}), ['Nashik']);
      expect(
        missingImportGroups(rows(), {}, assigningAllToOneGroup: true),
        isEmpty,
      );
    });

    test('payload matches the website field for field', () {
      final payload = buildBulkImportPayload(
        rows(),
        groupIdsByLowerName: {'pune': '12', 'nashik': 'abc'},
      );
      expect(payload[0], {
        'name': 'Asha',
        'email': null,
        'phone_number': null,
        'city': 'Pune',
        'group': 'Pune',
        'groupId': 12,
        'type': 'Adult',
        'menu': 'All',
        'companions': 0,
        'seat_number': null,
        'status': 'Pending',
      });
      expect(payload[2]['groupId'], 'abc');
      expect(payload[2]['companions'], 2);
      expect(payload[3]['groupId'], isNull);
      expect(payload[3]['city'], isNull);
    });

    test('"assign all to group" overrides every row', () {
      final payload = buildBulkImportPayload(
        rows(),
        groupIdsByLowerName: const {},
        assignAllTo: (id: '5', name: 'Family'),
      );
      for (final p in payload) {
        expect(p['groupId'], 5);
        expect(p['city'], 'Family');
        expect(p['group'], 'Family');
      }
    });
  });

  group('ceremony JSON', () {
    test('summary parses events, totals and unassigned', () {
      final summary = WeddingEventsSummary.fromJson({
        'success': true,
        'events': [
          {
            'id': 3,
            'name': 'Mehendi',
            'eventDate': '2026-12-20',
            'startTime': '7pm onwards',
            'venue': 'Nahata Lawns',
            'invited': 4,
            'invitedPeople': '9',
            'attendingPeople': 2,
          },
          {'id': '4', 'name': 'Reception', 'eventDate': null},
          {'name': 'no id — skipped'},
          'junk',
        ],
        'totals': {'guests': 10, 'people': 15},
        'unassigned': {'guests': 3, 'people': 4},
      });
      expect(summary.events.map((e) => e.id), [3, 4]);
      final m = summary.events.first;
      expect(m.invitedPeople, 9);
      expect(m.whenLine, '20 Dec 2026 · 7pm onwards · Nahata Lawns');
      expect(summary.events[1].eventDate, '');
      expect(summary.events[1].whenLine, '');
      expect(summary.totalGuests, 10);
      expect(summary.unassignedPeople, 4);
    });

    test('dates come back as YYYY-MM-DD whatever the server sends', () {
      expect(normalizeEventDate('2026-12-20T00:00:00.000Z'), '2026-12-20');
      expect(normalizeEventDate(''), '');
      expect(normalizeEventDate('tomorrow'), '');
    });

    test('event body sends all four keys, blanks as empty strings', () {
      expect(WeddingEventsApi.eventBody(name: ' Sangeet '), {
        'name': 'Sangeet',
        'eventDate': '',
        'startTime': '',
        'venue': '',
      });
    });

    test('guest eventIds are read from the guest row', () {
      expect(parseGuestEventIds([1, '2', null, 'x', 3.0]), [1, 2, 3]);
      expect(parseGuestEventIds(null), isEmpty);
      final guest = Guest.fromJson({
        'id': 1,
        'name': 'Asha',
        'eventIds': [3, 4],
      });
      expect(guest.eventIds, [3, 4]);
      expect(Guest.fromJson({'id': 2, 'name': 'Ravi'}).eventIds, isEmpty);
    });
  });

  group('layout at 1.2x', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'user_id': 1234,
        'auth_token': 'test-token',
      });
    });

    Future<void> pumpAt(
      WidgetTester tester,
      Widget child,
      double width, {
      double height = 800,
    }) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = Size(width, height);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, height),
            textScaler: const TextScaler.linear(1.2),
          ),
          child: child,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
    }

    for (final width in [320.0, 360.0, 414.0]) {
      testWidgets('import screen + pasted preview at ${width}px', (tester) async {
        await pumpAt(
          tester,
          const BulkImportScreen(
            initialSource: 'paste',
            availableGroups: [(id: '1', name: "Bride's Extended Family From Pune")],
          ),
          width,
          // Tall enough that the whole preview is built without scrolling.
          height: 2000,
        );
        expect(tester.takeException(), isNull);

        await tester.enterText(
          find.byType(TextField),
          'Name, Email, Phone, Group, Type, Menu, Companions\n'
          'Shri Venkataraman Subramanian Iyer, venkataraman.subramanian@example.com, '
          '+91 98765 43210, Groom Family Friends From College, Child, NonVeg, 3',
        );
        await tester.tap(find.text('Read pasted rows'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('1 Guests Ready'), findsOneWidget);
        expect(find.text('Import 1 Guest'), findsOneWidget);
      });

      testWidgets('import screen photo tab at ${width}px', (tester) async {
        await pumpAt(tester, const BulkImportScreen(initialSource: 'photo'), width);
        expect(tester.takeException(), isNull);
        expect(find.text('Take photo'), findsOneWidget);
      });

      testWidgets('ceremonies screen at ${width}px', (tester) async {
        final client = MockClient((request) async {
          expect(request.url.path, '/guestlist/events');
          expect(request.headers['Authorization'], 'Bearer test-token');
          return http.Response(
            jsonEncode({
              'success': true,
              'events': [
                {
                  'id': 1,
                  'name': 'Haldi and Mehendi Ceremony at the Farmhouse',
                  'eventDate': '2026-12-20',
                  'startTime': 'Seven in the evening onwards',
                  'venue': 'Nahata Lawns, Gangapur Road, Nashik',
                  'invited': 12,
                  'invitedPeople': 30,
                  'attendingPeople': 18,
                },
                {'id': 2, 'name': 'Reception', 'invited': 0},
              ],
              'totals': {'guests': 40, 'people': 70},
              'unassigned': {'guests': 5, 'people': 9},
            }),
            200,
          );
        });
        await pumpAt(
          tester,
          WeddingEventsScreen(api: WeddingEventsApi(client: client)),
          width,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Reception'), findsOneWidget);
        expect(find.text('Invite everyone'), findsOneWidget);
        expect(find.textContaining('(12 names)'), findsOneWidget);
      });
    }

    testWidgets('ceremonies screen shows the server message on failure', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({'success': false, 'message': 'Guest list is locked'}),
            403,
          ));
      await pumpAt(
        tester,
        WeddingEventsScreen(api: WeddingEventsApi(client: client)),
        360,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Guest list is locked'), findsWidgets);
    });

    testWidgets('edit form shows "Invited to" ceremonies', (tester) async {
      await pumpAt(
        tester,
        GuestFormScreen(
          existing: Guest(
            id: 1,
            name: 'Asha',
            group: '',
            status: 'Pending',
            companions: 0,
            type: 'Adult',
            menu: 'Veg',
            phoneNumber: '',
            email: '',
            eventIds: const [2],
          ),
          events: const [
            WeddingEvent(id: 1, name: 'Mehendi'),
            WeddingEvent(id: 2, name: 'A Very Long Reception Name At The Lawns'),
          ],
        ),
        320,
      );
      await tester.scrollUntilVisible(
        find.text('Invited to'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
      final chip = tester.widget<FilterChip>(find.ancestor(
        of: find.text('A Very Long Reception Name At The Lawns'),
        matching: find.byType(FilterChip),
      ));
      expect(chip.selected, isTrue);
    });
  });

  group('review fixes (2026-12-11)', () {
    Uint8List makeXlsx(String sheetXml) {
      final a = Archive();
      void add(String n, String s) {
        final b = utf8.encode(s);
        a.addFile(ArchiveFile(n, b.length, b));
      }

      add('[Content_Types].xml', '<Types/>');
      add(
        'xl/workbook.xml',
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="S" sheetId="1" r:id="rId1"/></sheets></workbook>',
      );
      add(
        'xl/_rels/workbook.xml.rels',
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="x" Target="worksheets/sheet1.xml"/></Relationships>',
      );
      add('xl/worksheets/sheet1.xml', sheetXml);
      return Uint8List.fromList(ZipEncoder().encode(a));
    }

    test('an .xlsx with prefixed XML (.NET OpenXML SDK) is read', () {
      const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
      final bytes = makeXlsx(
        '<x:worksheet xmlns:x="$ns"><x:sheetData>'
        '<x:row r="1"><x:c r="A1" t="inlineStr"><x:is><x:t>Name</x:t></x:is></x:c>'
        '<x:c r="B1" t="inlineStr"><x:is><x:t>Phone</x:t></x:is></x:c></x:row>'
        '<x:row r="2"><x:c r="A2" t="inlineStr"><x:is><x:t>Rahul</x:t></x:is></x:c>'
        '<x:c r="B2"><x:v>9876543210</x:v></x:c></x:row>'
        '</x:sheetData></x:worksheet>',
      );
      final r = parseSpreadsheetGuests(bytes, 'g.xlsx');
      expect(r.error, isNull);
      expect(r.guests, hasLength(1));
      expect(r.guests.single.name, 'Rahul');
    });

    test('UTF-16 text (Excel "Unicode Text") has no hidden NULs', () {
      const text = 'Name\tPhone\r\nAsha\t9876543210\r\n';
      final bytes = <int>[0xFF, 0xFE];
      for (final unit in text.codeUnits) {
        bytes..add(unit & 0xFF)..add(unit >> 8);
      }
      expect(decodeTextBytes(Uint8List.fromList(bytes)), text);
      final r = parseSpreadsheetGuests(Uint8List.fromList(bytes), 'guests.txt');
      expect(r.guests.single.name, 'Asha');
    });
  });
}
