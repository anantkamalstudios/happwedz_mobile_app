/// Ceremonies ("Wedding Events") on the guest list — model and API.
///
/// Port of the calls in the website's `WeddingEvents.jsx` and `Guests.jsx`:
///
///   GET    /guestlist/events                → { success, events: [...], totals: {guests, people},
///                                               unassigned: {guests, people} }
///   POST   /guestlist/events                { name, eventDate, startTime, venue }
///   PUT    /guestlist/events/:id            { name, eventDate, startTime, venue }
///   DELETE /guestlist/events/:id            → { message }
///   POST   /guestlist/events/:id/guests     { allGuests: true }  → { message }
///   PUT    /guestlist/:guestId/events       { eventIds: [..] }
///
/// Each event carries `invited` (names), `invitedPeople` and
/// `attendingPeople` (names plus companions). A guest row from
/// `GET /guestlist/user/:id` carries `eventIds`.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'guestlist_import_api.dart';

int? _asInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString().trim() ?? '');
}

/// A guest row's `eventIds`, tolerant of string ids and junk.
List<int> parseGuestEventIds(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final v in raw)
      if (_asInt(v) != null) _asInt(v)!,
  ];
}

class WeddingEvent {
  const WeddingEvent({
    required this.id,
    required this.name,
    this.eventDate = '',
    this.startTime = '',
    this.venue = '',
    this.invited = 0,
    this.invitedPeople = 0,
    this.attendingPeople = 0,
  });

  final int id;
  final String name;

  /// `YYYY-MM-DD` (the website feeds it straight into a date input), or ''.
  final String eventDate;

  /// Free text on purpose — couples write "7pm onwards" or "evening".
  final String startTime;
  final String venue;

  /// Guest rows invited.
  final int invited;

  /// People invited — rows plus their companions.
  final int invitedPeople;

  /// People coming — attending rows plus their companions.
  final int attendingPeople;

  /// Null when the row has no usable id.
  static WeddingEvent? fromJson(Map json) {
    final id = _asInt(json['id']);
    if (id == null) return null;
    return WeddingEvent(
      id: id,
      name: json['name']?.toString() ?? '',
      eventDate: normalizeEventDate(json['eventDate']),
      startTime: json['startTime']?.toString() ?? '',
      venue: json['venue']?.toString() ?? '',
      invited: _asInt(json['invited']) ?? 0,
      invitedPeople: _asInt(json['invitedPeople']) ?? 0,
      attendingPeople: _asInt(json['attendingPeople']) ?? 0,
    );
  }

  /// "20 Dec 2026 · 7pm onwards · Nahata Lawns", leaving out what is blank.
  String get whenLine {
    final parsed = DateTime.tryParse(eventDate);
    final date = parsed == null ? '' : DateFormat('d MMM yyyy').format(parsed);
    return [date, startTime.trim(), venue.trim()]
        .where((s) => s.isNotEmpty)
        .join(' · ');
  }
}

/// `2026-12-20`, `2026-12-20T00:00:00.000Z` → `2026-12-20`; anything else → ''.
String normalizeEventDate(Object? raw) {
  final text = raw?.toString().trim() ?? '';
  final match = RegExp(r'^\d{4}-\d{2}-\d{2}').firstMatch(text);
  return match?.group(0) ?? '';
}

class WeddingEventsSummary {
  const WeddingEventsSummary({
    this.events = const [],
    this.totalGuests = 0,
    this.totalPeople = 0,
    this.unassignedGuests = 0,
    this.unassignedPeople = 0,
  });

  final List<WeddingEvent> events;
  final int totalGuests;
  final int totalPeople;

  /// Guests in no ceremony — counted in the total but in no headcount.
  final int unassignedGuests;
  final int unassignedPeople;

  factory WeddingEventsSummary.fromJson(Map json) {
    final list = json['events'];
    final totals = json['totals'] is Map ? json['totals'] as Map : const {};
    final unassigned =
        json['unassigned'] is Map ? json['unassigned'] as Map : const {};
    return WeddingEventsSummary(
      events: [
        if (list is List)
          for (final item in list)
            if (item is Map && WeddingEvent.fromJson(item) != null)
              WeddingEvent.fromJson(item)!,
      ],
      totalGuests: _asInt(totals['guests']) ?? 0,
      totalPeople: _asInt(totals['people']) ?? 0,
      unassignedGuests: _asInt(unassigned['guests']) ?? 0,
      unassignedPeople: _asInt(unassigned['people']) ?? 0,
    );
  }
}

class WeddingEventsApi {
  WeddingEventsApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 30);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Object? body,
    required String fallback,
  }) async {
    try {
      final token = await GuestListSession.token();
      final request = http.Request(method, GuestListSession.uri(path))
        ..headers.addAll(GuestListSession.jsonHeaders(token));
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client.send(request).timeout(_timeout);
      final res = await http.Response.fromStream(streamed).timeout(_timeout);
      return GuestListSession.decodeOrThrow(res, fallback: fallback);
    } catch (e) {
      throw GuestListSession.networkError(e, fallback);
    }
  }

  Future<WeddingEventsSummary> fetch() async {
    final data = await _send(
      'GET',
      '/guestlist/events',
      fallback: 'Could not load your ceremonies.',
    );
    if (data['success'] != true) {
      throw GuestListApiException(
        data['message']?.toString() ?? 'Could not load your ceremonies.',
      );
    }
    return WeddingEventsSummary.fromJson(data);
  }

  /// Body exactly as the website's form sends it: all four keys, blanks as ''.
  static Map<String, String> eventBody({
    required String name,
    String eventDate = '',
    String startTime = '',
    String venue = '',
  }) =>
      {
        'name': name.trim(),
        'eventDate': eventDate,
        'startTime': startTime.trim(),
        'venue': venue.trim(),
      };

  Future<void> create(Map<String, String> body) => _send(
        'POST',
        '/guestlist/events',
        body: body,
        fallback: 'Could not save that ceremony.',
      );

  Future<void> update(int id, Map<String, String> body) => _send(
        'PUT',
        '/guestlist/events/$id',
        body: body,
        fallback: 'Could not save that ceremony.',
      );

  /// Returns the server's confirmation message, if any.
  Future<String?> delete(int id) async {
    final data = await _send(
      'DELETE',
      '/guestlist/events/$id',
      fallback: 'Could not remove that ceremony.',
    );
    return data['message']?.toString();
  }

  /// Marks every guest on the list as invited to [id].
  Future<String?> inviteEveryone(int id) async {
    final data = await _send(
      'POST',
      '/guestlist/events/$id/guests',
      body: const {'allGuests': true},
      fallback: 'Could not invite your guests.',
    );
    return data['message']?.toString();
  }

  /// Replaces one guest's ceremonies.
  Future<void> setGuestEvents(int guestId, List<int> eventIds) => _send(
        'PUT',
        '/guestlist/$guestId/events',
        body: {'eventIds': eventIds},
        fallback: "Could not save this guest's ceremonies.",
      );
}
