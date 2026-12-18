/// The only place in the Wedding Album (Moments+) module that talks HTTP or
/// touches JSON. Screens never parse a response themselves.
///
/// Every endpoint is the couple's half of `src/services/api/weddingAlbumApi.js`.
/// The guest half (`/album-links/*`) is deliberately not here: the QR a
/// couple prints opens the website's `/album/:token` page, and guests upload
/// there, not in this app.
///
/// **Base URL:** the web module builds `${API_BASE_URL}/wedding-albums/...`
/// from `config/constants.js`, whose default is `https://api.happywedz.com`
/// with no extra prefix — unlike the wedding-website module's
/// `weddingwebsite/` prefix. Checked live 2026-12-11:
///   `GET https://api.happywedz.com/wedding-albums/1` → 401 "No token provided"
///   `GET https://api.happywedz.com/album-links/abc`  → 404 "This album link is not valid."
/// so the routes exist at the root of [ApiConfig.apiBase].
///
/// **Errors:** `albumErrorMessage` on the web lets the server's `message`
/// win every time (it is written to be shown — "This album is full…"), then
/// falls back to "`<fallback>` The server answered `<status>`.", then to a
/// connection hint. [WeddingAlbumApiException] carries exactly that, plus the
/// status and the server's `reason`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/api_config.dart';
import '../models/wedding_album_models.dart';

/// A failure the UI can show as-is.
class WeddingAlbumApiException implements Exception {
  WeddingAlbumApiException(this.message, {this.statusCode, this.reason});

  final String message;
  final int? statusCode;

  /// The server's machine-readable `reason`, when it sent one.
  final String? reason;

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

class WeddingAlbumApi {
  WeddingAlbumApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 30);

  // ---------------------------------------------------------------------------
  // Plumbing
  // ---------------------------------------------------------------------------

  static String get _base => ApiConfig.apiBase.replaceAll(RegExp(r'/+$'), '');

  Uri _uri(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('$_base/$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  static String _album(String websiteId) =>
      'wedding-albums/${Uri.encodeComponent(websiteId)}';

  Future<Map<String, String>> _headers() async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(ApiConfig.authTokenKey) ?? '';
      if (token.isNotEmpty) headers['Authorization'] = 'Bearer $token';
    } catch (e) {
      debugPrint('[WeddingAlbumApi] token read failed: $e');
    }
    return headers;
  }

  /// Sends one request and decodes it, turning every failure into a
  /// [WeddingAlbumApiException] worded the way the web words it.
  Future<dynamic> _send(
    String method,
    String path, {
    required String fallback,
    Map<String, String>? query,
    Object? body,
  }) async {
    final label = '$method $path';
    http.Response res;
    try {
      final headers = await _headers();
      final uri = _uri(path, query);
      final encoded = body == null ? null : jsonEncode(body);
      final Future<http.Response> call = switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'POST' => _client.post(uri, headers: headers, body: encoded ?? '{}'),
        'PATCH' => _client.patch(uri, headers: headers, body: encoded ?? '{}'),
        'DELETE' => _client.delete(uri, headers: headers),
        _ => throw ArgumentError('Unsupported method $method'),
      };
      res = await call.timeout(_timeout);
    } on TimeoutException {
      throw WeddingAlbumApiException(
        '$fallback Please check your internet connection and try again.',
      );
    } catch (e) {
      debugPrint('[WeddingAlbumApi] $label transport error: $e');
      throw WeddingAlbumApiException(
        '$fallback Please check your internet connection and try again.',
      );
    }

    dynamic decoded;
    if (res.body.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(res.body);
      } catch (_) {
        decoded = null;
      }
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.trim().isNotEmpty && decoded == null) {
        debugPrint('[WeddingAlbumApi] $label non-JSON success body');
        throw WeddingAlbumApiException(
          'We received an unexpected response. Please try again.',
          statusCode: res.statusCode,
        );
      }
      return decoded ?? <String, dynamic>{};
    }

    debugPrint('[WeddingAlbumApi] $label HTTP ${res.statusCode}: ${res.body}');
    final message = decoded is Map && decoded['message'] is String &&
            (decoded['message'] as String).trim().isNotEmpty
        ? (decoded['message'] as String).trim()
        : '$fallback The server answered ${res.statusCode}.';
    final reason = decoded is Map && decoded['reason'] is String
        ? decoded['reason'] as String
        : null;
    throw WeddingAlbumApiException(message, statusCode: res.statusCode, reason: reason);
  }

  /// Server's `message` from a success body, if any.
  static String messageOf(dynamic json) =>
      json is Map && json['message'] is String ? (json['message'] as String).trim() : '';

  // ---------------------------------------------------------------------------
  // The couple — weddingAlbumApi.js
  // ---------------------------------------------------------------------------

  /// `GET /wedding-albums/:websiteId` — `getAlbum`.
  Future<WeddingAlbum> fetchAlbum(String websiteId) async {
    final json = await _send(
      'GET',
      _album(websiteId),
      fallback: 'We could not load your guest photo album.',
    );
    // An answer without `album` is the web's "We could not open this album",
    // not an album with every setting off (review fix, 2026-12-11).
    if (!WeddingAlbum.hasAlbum(json)) {
      throw WeddingAlbumApiException('We could not load your guest photo album.');
    }
    return WeddingAlbum.fromJson(json, webOrigin: ApiConfig.webAppBaseUrl);
  }

  /// `GET /wedding-albums/:websiteId/space` — `getSpacePacks`.
  Future<List<AlbumSpacePack>> fetchSpacePacks(String websiteId) async {
    final json = await _send(
      'GET',
      '${_album(websiteId)}/space',
      fallback: 'We could not load the space packs.',
    );
    return AlbumSpacePack.listFrom(json);
  }

  /// `POST /wedding-albums/:websiteId/space/checkout` `{ packId }` —
  /// `checkoutSpacePack`. Returns what Razorpay's checkout needs.
  Future<AlbumCheckout> checkoutSpacePack(String websiteId, AlbumSpacePack pack) async {
    final json = await _send(
      'POST',
      '${_album(websiteId)}/space/checkout',
      fallback: 'The payment could not be started.',
      body: {'packId': pack.id},
    );
    final checkout = AlbumCheckout.fromJson(json);
    if (!checkout.isUsable) {
      throw WeddingAlbumApiException('The payment could not be started.');
    }
    return checkout;
  }

  /// `POST /wedding-albums/:websiteId/space/verify` — `verifySpacePayment`.
  ///
  /// The body is Razorpay's handler response as-is:
  /// `{ razorpay_order_id, razorpay_payment_id, razorpay_signature }`.
  /// Returns the server's `message` (may be empty).
  Future<String> verifySpacePayment(
    String websiteId, {
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final json = await _send(
      'POST',
      '${_album(websiteId)}/space/verify',
      fallback: 'The payment could not be confirmed.',
      body: {
        'razorpay_order_id': orderId,
        'razorpay_payment_id': paymentId,
        'razorpay_signature': signature,
      },
    );
    return messageOf(json);
  }

  /// `PATCH /wedding-albums/:websiteId/settings` — `updateAlbumSettings`.
  ///
  /// The web replaces its album with the response's `album`; null here means
  /// the response carried none and the caller should re-read.
  Future<WeddingAlbum?> updateSettings(String websiteId, Map<String, dynamic> patch) async {
    final json = await _send(
      'PATCH',
      '${_album(websiteId)}/settings',
      fallback: 'That setting could not be saved.',
      body: patch,
    );
    return WeddingAlbum.hasAlbum(json)
        ? WeddingAlbum.fromJson(json, webOrigin: ApiConfig.webAppBaseUrl)
        : null;
  }

  /// `POST /wedding-albums/:websiteId/link` `{ replace }` — `createAlbumLink`.
  /// Replacing revokes the printed code.
  Future<void> createLink(String websiteId, {bool replace = false}) async {
    await _send(
      'POST',
      '${_album(websiteId)}/link',
      fallback: 'We could not create your QR code.',
      body: {'replace': replace},
    );
  }

  /// `GET /wedding-albums/:websiteId/photographer-code` — `revealPhotographerCode`.
  Future<String> revealPhotographerCode(String websiteId) async {
    final json = await _send(
      'GET',
      '${_album(websiteId)}/photographer-code',
      fallback: 'We could not read your photographer code.',
    );
    return json is Map ? '${json['code'] ?? ''}'.trim() : '';
  }

  /// `POST /wedding-albums/:websiteId/photographer-code` — `issuePhotographerCode`.
  Future<String> issuePhotographerCode(String websiteId) async {
    final json = await _send(
      'POST',
      '${_album(websiteId)}/photographer-code',
      fallback: 'We could not create a photographer code.',
      body: const <String, dynamic>{},
    );
    return json is Map ? '${json['code'] ?? ''}'.trim() : '';
  }

  /// `DELETE /wedding-albums/:websiteId/photographer-code` — `clearPhotographerCode`.
  Future<void> clearPhotographerCode(String websiteId) async {
    await _send(
      'DELETE',
      '${_album(websiteId)}/photographer-code',
      fallback: 'We could not turn photographer access off.',
    );
  }

  /// `GET /wedding-albums/:websiteId/media?status=&page=&limit=` — `listAlbumMedia`.
  Future<AlbumMediaPage> fetchMedia(
    String websiteId, {
    AlbumMediaStatus status = AlbumMediaStatus.pending,
    int page = 1,
    int limit = 48,
  }) async {
    final json = await _send(
      'GET',
      '${_album(websiteId)}/media',
      fallback: 'We could not load those photos.',
      query: {'status': status.apiValue, 'page': '$page', 'limit': '$limit'},
    );
    return AlbumMediaPage.fromJson(json);
  }

  /// `POST /wedding-albums/:websiteId/media/approve|reject` `{ ids, reason }`
  /// — `moderateAlbumMedia`. Returns the server's `message`.
  Future<String> moderateMedia(
    String websiteId, {
    required List<AlbumMedia> items,
    required bool approve,
    String? reason,
  }) async {
    final json = await _send(
      'POST',
      '${_album(websiteId)}/media/${approve ? 'approve' : 'reject'}',
      fallback: 'We could not update those photos.',
      body: {
        'ids': items.map((m) => m.id).toList(),
        if (reason != null) 'reason': reason,
      },
    );
    return messageOf(json);
  }

  void dispose() => _client.close();
}
