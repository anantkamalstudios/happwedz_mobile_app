/// HTTP calls for bulk guest import — the website's `BulkImportModal.jsx`.
///
///   POST /groups/add             { name }                 → { success, group: { id } }
///   POST /guestlist/bulk         { userId, guests: [...] } → { success, count, skipped }
///   POST /guestlist              { ...guest, userId }     (fallback, see [GuestImportApi.bulkImport])
///   POST /guestlist/import/photo multipart `photo`        → { guests: [...], message? }
///
/// Same auth as the rest of the guest list: `Authorization: Bearer <token>`
/// from SharedPreferences (`UserPrefs.tokenKey`), base [ApiConfig.apiBase].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/core/config/api_config.dart';

import '../authservice.dart';

/// A failure with a message fit to show the couple — the server's own
/// `message` whenever it sent one.
class GuestListApiException implements Exception {
  const GuestListApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// The server's `message` (or `error`) from a JSON body, if any.
String? guestListServerMessage(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map) {
      for (final key in const ['message', 'error']) {
        final value = decoded[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
    }
  } catch (_) {
    // Not JSON (an HTML error page from a proxy, say).
  }
  return null;
}

/// Shared session + header handling for the guest list's new API files.
class GuestListSession {
  const GuestListSession._();

  static Future<String> token() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(UserPrefs.tokenKey);
    if (token == null || token.isEmpty) {
      throw const GuestListApiException(
        'Your session has ended. Please sign in again.',
      );
    }
    return token;
  }

  static Future<int> userId() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt(UserPrefs.userIdKey);
    if (id == null) {
      throw const GuestListApiException(
        'User session not found. Please log in again.',
      );
    }
    return id;
  }

  static Map<String, String> jsonHeaders(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      };

  static Uri uri(String path) => Uri.parse('${ApiConfig.apiBase}$path');

  /// Decodes a 2xx JSON body, or throws with the server's message.
  static Map<String, dynamic> decodeOrThrow(
    http.Response res, {
    required String fallback,
  }) {
    final ok = res.statusCode >= 200 && res.statusCode < 300;
    if (!ok) {
      throw GuestListApiException(
        guestListServerMessage(res.body) ?? fallback,
        statusCode: res.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return const {};
  }

  /// Network-level failures, in words.
  static GuestListApiException networkError(Object e, String fallback) {
    if (e is GuestListApiException) return e;
    if (e is TimeoutException) {
      return const GuestListApiException(
        'The server took too long to answer. Please try again.',
      );
    }
    if (e is SocketException || e is http.ClientException) {
      return const GuestListApiException(
        "We couldn't reach the server. Check your connection and try again.",
      );
    }
    return GuestListApiException(fallback);
  }
}

class BulkImportResult {
  const BulkImportResult({required this.count, this.skipped = 0, this.failedIndexes = const []});

  /// Rows (by position in the payload) the one-by-one fallback could not
  /// save. Empty for a normal bulk import.
  final List<int> failedIndexes;

  /// Guests saved.
  final int count;

  /// Rows the server left out (no name).
  final int skipped;
}

class GuestImportApi {
  GuestImportApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// The website's photo limit ("Up to 4 MB").
  static const int maxPhotoBytes = 4 * 1024 * 1024;

  /// `POST /groups/add`. Returns the new group's id, or null when the server
  /// would not create it — the website carries on without it in that case
  /// (the guest keeps the name in `city`/`group`, just no `groupId`).
  Future<String?> createGroup(String name) async {
    try {
      final token = await GuestListSession.token();
      final res = await _client
          .post(
            GuestListSession.uri('/groups/add'),
            headers: GuestListSession.jsonHeaders(token),
            body: jsonEncode({'name': name}),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final data = jsonDecode(res.body);
      if (data is Map && data['success'] == true && data['group'] is Map) {
        final id = (data['group'] as Map)['id']?.toString() ?? '';
        return id.isEmpty ? null : id;
      }
    } catch (_) {
      // Non-fatal, as on the website.
    }
    return null;
  }

  /// `POST /guestlist/bulk` — the whole list in one request.
  ///
  /// Like the website, a 4xx is final (the server's considered answer, shown
  /// as is) and only a 5xx falls back to one `POST /guestlist` per guest.
  /// Unlike the website, a timeout does NOT fall back: the bulk request may
  /// still have been saved, and re-sending every guest would duplicate them.
  Future<BulkImportResult> bulkImport(List<Map<String, Object?>> guests) async {
    final token = await GuestListSession.token();
    final userId = await GuestListSession.userId();

    http.Response res;
    try {
      res = await _client
          .post(
            GuestListSession.uri('/guestlist/bulk'),
            headers: GuestListSession.jsonHeaders(token),
            body: jsonEncode({'userId': userId, 'guests': guests}),
          )
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw const GuestListApiException(
        'The import is taking longer than expected. Pull down on your guest '
        'list in a minute to see whether it went through before trying again.',
      );
    } catch (e) {
      throw GuestListSession.networkError(e, 'An error occurred during import.');
    }

    if (res.statusCode >= 500) {
      return _importOneByOne(guests, token: token, userId: userId);
    }

    final data = GuestListSession.decodeOrThrow(
      res,
      fallback: 'An error occurred during import.',
    );
    if (data['success'] != true) {
      throw GuestListApiException(
        guestListServerMessage(res.body) ??
            'Failed to import guests. Please check your data and try again.',
      );
    }
    final count = _asInt(data['count']) ?? guests.length;
    return BulkImportResult(count: count, skipped: _asInt(data['skipped']) ?? 0);
  }

  Future<BulkImportResult> _importOneByOne(
    List<Map<String, Object?>> guests, {
    required String token,
    required int userId,
  }) async {
    var saved = 0;
    final failed = <int>[];
    String? lastMessage;
    // A few at a time rather than all at once: 200 parallel requests from a
    // phone on mobile data mostly time out.
    const batch = 5;
    for (var i = 0; i < guests.length; i += batch) {
      final chunk = guests.skip(i).take(batch).toList();
      final results = await Future.wait(chunk.map((g) async {
        try {
          final res = await _client
              .post(
                GuestListSession.uri('/guestlist'),
                headers: GuestListSession.jsonHeaders(token),
                body: jsonEncode({...g, 'userId': userId}),
              )
              .timeout(const Duration(seconds: 30));
          if (res.statusCode >= 200 && res.statusCode < 300) return true;
          lastMessage = guestListServerMessage(res.body) ?? lastMessage;
        } catch (_) {}
        return false;
      }));
      saved += results.where((ok) => ok).length;
      for (var k = 0; k < results.length; k++) {
        if (!results[k]) failed.add(i + k);
      }
    }
    if (saved == 0) {
      throw GuestListApiException(
        lastMessage ??
            'Failed to import guests. Please check your data and try again.',
      );
    }
    // return BulkImportResult(count: saved);
    // Partial failures are reported (review fix, 2026-12-11) so the screen
    // can keep the rows that did not save instead of dropping them silently.
    return BulkImportResult(count: saved, failedIndexes: failed);
  }

  /// `POST /guestlist/import/photo` — the server reads the names off the
  /// photo with its AI service and returns rows; nothing is saved. The rows
  /// go through the same normaliser as a spreadsheet.
  Future<List<Map<String, Object?>>> readPhoto(
    Uint8List bytes,
    String fileName,
  ) async {
    if (bytes.length > maxPhotoBytes) {
      throw const GuestListApiException(
        'That photo is larger than 4 MB. Try a smaller picture or a screenshot of the page.',
      );
    }
    final token = await GuestListSession.token();

    final mime = lookupMimeType(fileName, headerBytes: bytes) ?? 'image/jpeg';
    final request = http.MultipartRequest(
      'POST',
      GuestListSession.uri('/guestlist/import/photo'),
    )
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      })
      ..files.add(http.MultipartFile.fromBytes(
        'photo',
        bytes,
        filename: fileName,
        contentType: MediaType.parse(mime),
      ));

    const fallback =
        'Could not read that photo. A straight-on picture of the page, in good light, usually works.';
    http.Response res;
    try {
      // The server waits up to sixty seconds for the AI read; the website
      // gives it ninety so the client does not give up first.
      final streamed =
          await _client.send(request).timeout(const Duration(seconds: 90));
      res = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 90));
    } catch (e) {
      throw GuestListSession.networkError(e, fallback);
    }

    final data = GuestListSession.decodeOrThrow(res, fallback: fallback);
    final list = data['guests'];
    final rows = <Map<String, Object?>>[
      if (list is List)
        for (final item in list)
          if (item is Map) item.map((k, v) => MapEntry(k.toString(), v as Object?)),
    ];
    if (rows.isEmpty) {
      throw GuestListApiException(
        guestListServerMessage(res.body) ?? 'No names could be read from that photo.',
      );
    }
    return rows;
  }

  static int? _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }
}
