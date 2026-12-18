/// Bulk guest import — turning a spreadsheet, pasted text or the rows the
/// server read off a photo into guests the couple can review and save.
///
/// A line-by-line port of the website's `BulkImportModal.jsx`
/// (`normalizeKey`, `NAME_KEYS`, `GUEST_TYPES` / `GUEST_MENUS` /
/// `GUEST_STATUSES`, `rowsFromSheet`, `processRawData` and the payload
/// builder in `handleSubmitBulk`). The website reads the file in the browser
/// with SheetJS and posts JSON to `/guestlist/bulk`; the server never sees the
/// file. The app does the same, so this file also carries a small .xlsx
/// reader (the `excel` package cannot be used — see pubspec.yaml).
///
/// Pure Dart, no Flutter: everything here is unit-tested in
/// `test/guestlist_import_test.dart`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:xml/xml.dart';

/// The website's `normalizeKey`: lower-case, trimmed, letters and digits only.
String normalizeImportKey(Object? key) => (key?.toString() ?? '')
    .toLowerCase()
    .trim()
    .replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Column names that can hold the guest's name (`NAME_KEYS`).
const List<String> kImportNameKeys = [
  'name',
  'guestname',
  'fullname',
  'firstname',
  'guest',
  'attendee',
];

const List<String> _emailKeys = [
  'email',
  'emailaddress',
  'mail',
  'gmail',
  'e-mail',
];
const List<String> _phoneKeys = [
  'phone',
  'phonenumber',
  'mobile',
  'mobilenumber',
  'contact',
  'cell',
];
const List<String> _cityKeys = [
  'city',
  'location',
  'town',
  'place',
  'native',
  'nativeplace',
];
const List<String> _groupKeys = [
  'group',
  'groupname',
  'category',
  'relation',
  'relationgroup',
];
const List<String> _typeKeys = ['type', 'guesttype', 'categorytype'];
const List<String> _menuKeys = [
  'menu',
  'food',
  'diet',
  'dietary',
  'menupreference',
];
const List<String> _companionKeys = [
  'companions',
  'plusones',
  'extra',
  'additionalguests',
  'count',
];
const List<String> _seatKeys = [
  'seat',
  'seatnumber',
  'table',
  'tablenumber',
  'seat_number',
];
const List<String> _statusKeys = ['status', 'rsvp', 'attendance'];

/// Mirrors of the server's own value lists (`GUEST_TYPES` etc. in the web
/// modal, which in turn mirror `src/services/guestImport.js` on the server),
/// so the preview shows exactly what will be stored.
const Map<String, String> kImportGuestTypes = {
  'adult': 'Adult',
  'adults': 'Adult',
  'a': 'Adult',
  'grownup': 'Adult',
  'child': 'Child',
  'children': 'Child',
  'kid': 'Child',
  'kids': 'Child',
  'c': 'Child',
  'infant': 'Child',
};

const Map<String, String> kImportGuestMenus = {
  'veg': 'Veg',
  'vegetarian': 'Veg',
  'v': 'Veg',
  'pureveg': 'Veg',
  'jain': 'Veg',
  'vegan': 'Veg',
  'pure': 'Veg',
  'satvik': 'Veg',
  'sattvik': 'Veg',
  'eggetarian': 'Veg',
  'egg': 'Veg',
  'eggitarian': 'Veg',
  'nonveg': 'NonVeg',
  'nonvegetarian': 'NonVeg',
  'nv': 'NonVeg',
  'n': 'NonVeg',
  'non': 'NonVeg',
  'chicken': 'NonVeg',
  'meat': 'NonVeg',
  'all': 'All',
  'both': 'All',
  'any': 'All',
  'either': 'All',
  'nopreference': 'All',
};

const Map<String, String> kImportGuestStatuses = {
  'attending': 'Attending',
  'yes': 'Attending',
  'y': 'Attending',
  'confirmed': 'Attending',
  'coming': 'Attending',
  'notattending': 'Not Attending',
  'no': 'Not Attending',
  'n': 'Not Attending',
  'declined': 'Not Attending',
  'notcoming': 'Not Attending',
  'pending': 'Pending',
  'maybe': 'Pending',
  'invited': 'Pending',
  'awaiting': 'Pending',
};

/// The sample the website offers as "Download Sample CSV". Its column names
/// are the ones the reader looks for, so a filled-in copy imports cleanly.
const String kGuestImportSampleCsv =
    'Name,City,Email,Phone,Type,Menu,Companions,Seat Number,Status\n'
    'Rahul Sharma,Nashik,rahul.sharma@example.com,+919876543210,Adult,Veg,1,Table-1,Attending\n'
    'Pooja Patel,Pune,pooja.patel@example.com,+919876543211,Adult,NonVeg,0,Table-2,Pending\n'
    'Aarav Verma,Mumbai,aarav.verma@example.com,+919876543212,Child,Veg,0,Table-1,Attending\n';

/// A group the couple already has (`GET /groups`), as the parser needs it.
typedef ImportGroupRef = ({String id, String name});

/// One row of the preview — the web's normalised guest object.
class ImportedGuest {
  ImportedGuest({
    required this.tempId,
    required this.name,
    this.email = '',
    this.phoneNumber = '',
    this.city = '',
    this.groupId,
    this.groupName = '',
    this.type = 'Adult',
    this.menu = 'All',
    this.companions = 0,
    this.seatNumber = '',
    this.status = 'Pending',
  });

  final String tempId;
  String name;
  String email;
  String phoneNumber;

  /// `city || group` — the web stores the group name in both.
  String city;

  /// Id of an existing group whose name matched, else null.
  String? groupId;
  String groupName;
  String type;
  String menu;
  int companions;
  String seatNumber;
  String status;
}

class ImportParseResult {
  const ImportParseResult({
    this.guests = const [],
    this.droppedRows = 0,
    this.error,
  });

  final List<ImportedGuest> guests;

  /// Rows that had no name and were left out — counted so the couple is told.
  final int droppedRows;

  /// Set when nothing usable was found; the same wording the website uses.
  final String? error;

  bool get hasGuests => guests.isNotEmpty;
}

/// A cell as text. Whole-number doubles lose their ".0" (a phone number
/// typed into Excel comes back as 9876543210.0 otherwise), the way
/// JavaScript's `String(9876543210)` prints it.
String importCellText(Object? value) {
  if (value == null) return '';
  if (value is double) {
    if (value.isFinite && value == value.truncateToDouble() && value.abs() < 1e15) {
      return value.toInt().toString();
    }
    return value.toString();
  }
  return value.toString().trim();
}

/// JavaScript's `parseInt(x, 10) || 0`, clamped at zero — a guest cannot
/// bring minus two people (the website clamps the same way everywhere else).
int parseImportCompanions(Object? raw) {
  final match = RegExp(r'^\s*([+-]?\d+)').firstMatch(importCellText(raw));
  final value = match == null ? 0 : int.tryParse(match.group(1)!) ?? 0;
  return value < 0 ? 0 : value;
}

/// The website's `rowsFromSheet`: finds the header row (the first of the
/// first ten rows that names a column we know) and turns everything below
/// it into header → value maps. A title above the headers is ignored.
List<Map<String, Object?>> importRowsFromGrid(List<List<Object?>> grid) {
  if (grid.isEmpty) return const [];

  final headerAt = _findHeaderRow(grid) ?? 0;
  final headers = grid[headerAt].map((c) => importCellText(c)).toList();

  return [
    for (final row in grid.skip(headerAt + 1))
      {
        for (var i = 0; i < headers.length; i++)
          if (headers[i].isNotEmpty) headers[i]: i < row.length ? row[i] : '',
      },
  ];
}

int? _findHeaderRow(List<List<Object?>> grid) {
  final limit = grid.length < 10 ? grid.length : 10;
  for (var r = 0; r < limit; r++) {
    if (grid[r].any((c) => kImportNameKeys.contains(normalizeImportKey(c)))) {
      return r;
    }
  }
  return null;
}

/// The website's `processRawData`: normalises raw rows into preview guests.
///
/// [groups] are the couple's existing groups; a row whose group (or city)
/// matches one by name, case-insensitively, is linked to it.
ImportParseResult processImportRows(
  List<Map<String, Object?>> rows, {
  List<ImportGroupRef> groups = const [],
}) {
  if (rows.isEmpty) {
    return const ImportParseResult(
      error: 'No data found in the selected file or text.',
    );
  }

  final processed = <ImportedGuest>[];
  var dropped = 0;
  final stamp = DateTime.now().microsecondsSinceEpoch;

  for (var index = 0; index < rows.length; index++) {
    final row = rows[index];

    String getVal(List<String> possibleKeys) {
      for (final pk in possibleKeys) {
        final wanted = normalizeImportKey(pk);
        for (final key in row.keys) {
          if (normalizeImportKey(key) != wanted) continue;
          final value = importCellText(row[key]);
          if (value.isNotEmpty) return value;
          break; // JS `find` takes the first matching key only.
        }
      }
      return '';
    }

    final name = getVal(kImportNameKeys);
    if (name.isEmpty) {
      dropped++;
      continue;
    }

    final email = getVal(_emailKeys);
    final phone = getVal(_phoneKeys);
    final city = getVal(_cityKeys);
    final groupName = getVal(_groupKeys).isNotEmpty ? getVal(_groupKeys) : city;
    final type = kImportGuestTypes[normalizeImportKey(getVal(_typeKeys))] ?? 'Adult';
    final menu = kImportGuestMenus[normalizeImportKey(getVal(_menuKeys))] ?? 'All';
    final status =
        kImportGuestStatuses[normalizeImportKey(getVal(_statusKeys))] ?? 'Pending';

    String? groupId;
    var matchedGroupName = groupName.isNotEmpty ? groupName : city;
    if (groupName.isNotEmpty) {
      final wanted = groupName.toLowerCase().trim();
      for (final g in groups) {
        if (g.name.toLowerCase().trim() == wanted) {
          groupId = g.id;
          matchedGroupName = g.name;
          break;
        }
      }
    }

    processed.add(ImportedGuest(
      tempId: 'guest_${index}_$stamp',
      name: name,
      email: email,
      phoneNumber: phone,
      city: city.isNotEmpty ? city : groupName,
      groupId: groupId,
      groupName: matchedGroupName,
      type: type,
      menu: menu,
      companions: parseImportCompanions(getVal(_companionKeys)),
      seatNumber: getVal(_seatKeys),
      status: status,
    ));
  }

  if (processed.isEmpty) {
    return ImportParseResult(
      droppedRows: dropped,
      error: "Could not detect any valid guest names in the uploaded data. "
          "Please ensure the file has a 'Name' column.",
    );
  }
  return ImportParseResult(guests: processed, droppedRows: dropped);
}

// ---------------------------------------------------------------------------
// CSV / pasted text
// ---------------------------------------------------------------------------

/// Splits CSV, TSV (what Excel and Google Sheets put on the clipboard) or
/// semicolon-separated text into a grid. Every cell stays a string, so a
/// phone number keeps its leading `+` or `0`.
List<List<Object?>> parseDelimitedGrid(String text) {
  var body = text;
  if (body.startsWith('﻿')) body = body.substring(1);
  body = body.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (body.trim().isEmpty) return const [];

  final firstLine =
      body.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
  final String delimiter;
  if (firstLine.contains('\t')) {
    delimiter = '\t';
  } else if (';'.allMatches(firstLine).length > ','.allMatches(firstLine).length) {
    delimiter = ';';
  } else {
    delimiter = ',';
  }

  final grid = CsvToListConverter(
    fieldDelimiter: delimiter,
    eol: '\n',
    shouldParseNumbers: false,
  ).convert<dynamic>(body);

  return _trimTrailingBlankRows(
    grid.map((r) => r.map((c) => c as Object?).toList()).toList(),
  );
}

/// Pasted rows. The website's hint says the header row is optional, and its
/// fallback reads header-less lines positionally as
/// Name, Email, Phone, Group, Type, Menu, Companions — done the same here.
ImportParseResult parsePastedGuests(
  String text, {
  List<ImportGroupRef> groups = const [],
}) {
  if (text.trim().isEmpty) {
    return const ImportParseResult(
      error: 'Please paste some text or tabular rows to import.',
    );
  }
  final grid = parseDelimitedGrid(text);
  if (_findHeaderRow(grid) != null) {
    return processImportRows(importRowsFromGrid(grid), groups: groups);
  }

  const positional = ['name', 'email', 'phone', 'group', 'type', 'menu', 'companions'];
  final rows = <Map<String, Object?>>[
    for (final row in grid)
      if (row.any((c) => importCellText(c).isNotEmpty))
        {
          for (var i = 0; i < positional.length; i++)
            positional[i]: i < row.length ? row[i] : '',
        },
  ];
  return processImportRows(rows, groups: groups);
}

// ---------------------------------------------------------------------------
// Files (.csv / .xlsx)
// ---------------------------------------------------------------------------

/// Raised when a file cannot be read at all; [message] is user-facing.
class GuestImportFileException implements Exception {
  const GuestImportFileException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Reads a picked file into a grid, by content first and name second.
///
/// .xlsx is a zip ("PK"); legacy .xls is an OLE2 compound file, which the
/// website reads with SheetJS but which is not supported on the phone.
List<List<Object?>> readSpreadsheetGrid(Uint8List bytes, String fileName) {
  final lower = fileName.toLowerCase();
  final isZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B;
  final isOle = bytes.length > 7 &&
      bytes[0] == 0xD0 &&
      bytes[1] == 0xCF &&
      bytes[2] == 0x11 &&
      bytes[3] == 0xE0;

  if (isOle || (lower.endsWith('.xls') && !isZip)) {
    throw const GuestImportFileException(
      'Older .xls files cannot be read on the phone. Open it in Excel or '
      'Google Sheets, save it as .xlsx or .csv, and choose it again.',
    );
  }
  if (isZip || lower.endsWith('.xlsx')) return readXlsxGrid(bytes);
  // return parseDelimitedGrid(utf8.decode(bytes, allowMalformed: true));
  return parseDelimitedGrid(decodeTextBytes(bytes));
}

/// UTF-8 by default; UTF-16 when the file starts with its byte-order mark
/// (Excel's "Unicode Text (.txt)" export), which decoded as UTF-8 put a
/// hidden NUL between every letter of every name (review fix, 2026-12-11).
String decodeTextBytes(Uint8List bytes) {
  if (bytes.length >= 2) {
    final le = bytes[0] == 0xFF && bytes[1] == 0xFE;
    final be = bytes[0] == 0xFE && bytes[1] == 0xFF;
    if (le || be) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add(le ? bytes[i] | (bytes[i + 1] << 8) : (bytes[i] << 8) | bytes[i + 1]);
      }
      return String.fromCharCodes(units);
    }
  }
  return utf8.decode(bytes, allowMalformed: true);
}

/// Parses a picked file all the way to preview guests.
ImportParseResult parseSpreadsheetGuests(
  Uint8List bytes,
  String fileName, {
  List<ImportGroupRef> groups = const [],
}) {
  try {
    final grid = readSpreadsheetGrid(bytes, fileName);
    return processImportRows(importRowsFromGrid(grid), groups: groups);
  } on GuestImportFileException catch (e) {
    return ImportParseResult(error: e.message);
  } catch (_) {
    return const ImportParseResult(
      error: 'Failed to read file. Please ensure it is a valid .xlsx or .csv file.',
    );
  }
}

/// The first worksheet of an .xlsx workbook as a grid of cell values.
///
/// Reads only what a guest list needs: shared strings, inline strings,
/// numbers and booleans. Formulas give their cached value. Gaps between
/// cells (an empty column B) are kept as '' so columns stay aligned.
List<List<Object?>> readXlsxGrid(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const GuestImportFileException(
      'Failed to read file. Please ensure it is a valid .xlsx or .csv file.',
    );
  }

  XmlDocument? docAt(String path) {
    final file = zip.findFile(path);
    if (file == null) return null;
    return XmlDocument.parse(utf8.decode(file.content, allowMalformed: true));
  }

  final shared = <String>[];
  final sst = docAt('xl/sharedStrings.xml');
  if (sst != null) {
    for (final si in sst.findAllElements('si', namespace: '*')) {
      shared.add(_xlsxText(si));
    }
  }

  final sheet = docAt(_firstSheetPath(zip, docAt));
  if (sheet == null) {
    throw const GuestImportFileException(
      'Failed to read file. Please ensure it is a valid .xlsx or .csv file.',
    );
  }

  final rows = <int, Map<int, Object?>>{};
  var nextRow = 0;
  for (final rowEl in sheet.findAllElements('row', namespace: '*')) {
    final r = int.tryParse(rowEl.getAttribute('r') ?? '');
    final rowIndex = r != null ? r - 1 : nextRow;
    nextRow = rowIndex + 1;

    final cells = <int, Object?>{};
    var nextCol = 0;
    for (final c in rowEl.findElements('c', namespace: '*')) {
      final ref = c.getAttribute('r');
      final col = ref != null ? _xlsxColumn(ref) : nextCol;
      nextCol = col + 1;

      final type = c.getAttribute('t');
      final v = c.getElement('v', namespace: '*')?.innerText;
      Object? value;
      switch (type) {
        case 's':
          final i = int.tryParse(v ?? '');
          value = i != null && i >= 0 && i < shared.length ? shared[i] : '';
        case 'inlineStr':
          final inline = c.getElement('is', namespace: '*');
          value = inline == null ? '' : _xlsxText(inline);
        case 'str':
          value = v ?? '';
        case 'b':
          value = v == '1' ? 'TRUE' : 'FALSE';
        case 'e':
          value = '';
        default:
          value = v == null ? '' : (num.tryParse(v) ?? v);
      }
      cells[col] = value;
    }
    rows[rowIndex] = cells;
  }

  if (rows.isEmpty) return const [];
  final lastRow = rows.keys.reduce((a, b) => a > b ? a : b);
  final grid = <List<Object?>>[];
  for (var r = 0; r <= lastRow; r++) {
    final cells = rows[r];
    if (cells == null || cells.isEmpty) {
      grid.add(<Object?>[]);
      continue;
    }
    final lastCol = cells.keys.reduce((a, b) => a > b ? a : b);
    grid.add([for (var c = 0; c <= lastCol; c++) cells[c] ?? '']);
  }
  return _trimTrailingBlankRows(grid);
}

/// Path of the first sheet in workbook order — not necessarily sheet1.xml
/// when sheets have been reordered.
String _firstSheetPath(
  Archive zip,
  XmlDocument? Function(String) docAt,
) {
  const fallback = 'xl/worksheets/sheet1.xml';
  final workbook = docAt('xl/workbook.xml');
  final rels = docAt('xl/_rels/workbook.xml.rels');
  if (workbook == null || rels == null) return fallback;

  final first = workbook.findAllElements('sheet', namespace: '*').firstOrNull;
  if (first == null) return fallback;
  final rid = first.attributes
      .where((a) => a.name.local == 'id')
      .map((a) => a.value)
      .firstOrNull;
  if (rid == null) return fallback;

  for (final rel in rels.findAllElements('Relationship', namespace: '*')) {
    if (rel.getAttribute('Id') != rid) continue;
    final target = rel.getAttribute('Target') ?? '';
    if (target.isEmpty) return fallback;
    final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
    return zip.findFile(path) != null ? path : fallback;
  }
  return fallback;
}

/// Text of a shared/inline string, skipping phonetic (`rPh`) runs.
String _xlsxText(XmlElement el) {
  final buffer = StringBuffer();
  for (final t in el.findAllElements('t', namespace: '*')) {
    final inPhonetic = t.ancestors
        .whereType<XmlElement>()
        .any((a) => a.name.local == 'rPh');
    if (!inPhonetic) buffer.write(t.innerText);
  }
  return buffer.toString();
}

/// "C12" → 2.
int _xlsxColumn(String ref) {
  var col = 0;
  for (final unit in ref.toUpperCase().codeUnits) {
    if (unit < 65 || unit > 90) break;
    col = col * 26 + (unit - 64);
  }
  return col == 0 ? 0 : col - 1;
}

List<List<Object?>> _trimTrailingBlankRows(List<List<Object?>> grid) {
  var end = grid.length;
  while (end > 0 && grid[end - 1].every((c) => importCellText(c).isEmpty)) {
    end--;
  }
  return end == grid.length ? grid : grid.sublist(0, end);
}

// ---------------------------------------------------------------------------
// Payload (`handleSubmitBulk`)
// ---------------------------------------------------------------------------

/// Group names in the rows that have no group yet and will be created with
/// `POST /groups/add` before the import. Case-insensitive, first spelling
/// wins. Empty when every guest is being put into one chosen group.
List<String> missingImportGroups(
  List<ImportedGuest> guests,
  Map<String, String> groupIdsByLowerName, {
  bool assigningAllToOneGroup = false,
}) {
  if (assigningAllToOneGroup) return const [];
  final seen = <String>{};
  final missing = <String>[];
  for (final g in guests) {
    final raw = (g.city.isNotEmpty ? g.city : g.groupName).trim();
    if (raw.isEmpty) continue;
    final key = raw.toLowerCase();
    if (groupIdsByLowerName.containsKey(key) || !seen.add(key)) continue;
    missing.add(raw);
  }
  return missing;
}

/// Ids that look numeric go as numbers, as the website sends them.
Object _idValue(String id) => int.tryParse(id) ?? id;

/// The per-guest body `/guestlist/bulk` takes — field for field the website's.
List<Map<String, Object?>> buildBulkImportPayload(
  List<ImportedGuest> guests, {
  required Map<String, String> groupIdsByLowerName,
  ImportGroupRef? assignAllTo,
}) {
  return [
    for (final g in guests)
      () {
        var cityOrGroup = (g.city.isNotEmpty ? g.city : g.groupName).trim();
        String? groupId = g.groupId;
        if (assignAllTo != null) {
          groupId = assignAllTo.id;
          if (assignAllTo.name.isNotEmpty) cityOrGroup = assignAllTo.name;
        } else if (cityOrGroup.isNotEmpty) {
          groupId = groupIdsByLowerName[cityOrGroup.toLowerCase()] ?? groupId;
        }
        final email = g.email.trim();
        final phone = g.phoneNumber.trim();
        final seat = g.seatNumber.trim();
        return <String, Object?>{
          'name': g.name.trim(),
          'email': email.isEmpty ? null : email,
          'phone_number': phone.isEmpty ? null : phone,
          'city': cityOrGroup.isEmpty ? null : cityOrGroup,
          'group': cityOrGroup.isEmpty ? null : cityOrGroup,
          'groupId': groupId == null || groupId.isEmpty ? null : _idValue(groupId),
          'type': g.type.isEmpty ? 'Adult' : g.type,
          'menu': g.menu.isEmpty ? 'Veg' : g.menu,
          'companions': g.companions < 0 ? 0 : g.companions,
          'seat_number': seat.isEmpty ? null : seat,
          'status': g.status.isEmpty ? 'Pending' : g.status,
        };
      }(),
  ];
}
