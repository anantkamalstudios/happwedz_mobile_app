/// The e-invite endpoints for saving and reopening a customer's own cards.
///
/// Ported from the website's `einviteApi.js`, taking the **live production
/// bundle** as the source of truth where it differs from `src (1)` (the
/// snapshot is older: its `getUserEinvites` sends no auth header, which the
/// live site has since fixed).
///
/// Verified against production on 2026-09-21 before porting, so nothing here
/// is a guess:
///   `GET  einvites/cards/:idOrSlug`      → 200, templates *and* saved copies
///   `PUT  einvites/cards/:id/instance`   → 401 unauthenticated (route exists)
///   `GET  einvites/:userId/einvites`     → 401 unauthenticated (route exists)
///   `GET  einvites/cards/instances/:id`  → 404 "Route not found" — the web
///       tries this first and falls back to `cards/:id`, so only the fallback
///       is used here.
///   `GET  einvites/search`               → 404 — not ported.
/// `DELETE einvites/:id` is also not ported: the website never calls it (its
/// "delete" only clears local drafts) and it sends no auth header.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/api_config.dart';
import 'einvite_design.dart';
import 'einvite_share_models.dart';

/// Public page a guest opens from a shared invitation — the website's
/// `${origin}/einvites/view/:id`.
String einviteViewUrl(String id) =>
    'https://www.happywedz.com/einvites/view/${Uri.encodeComponent(id)}';

/// A failure the UI can show as-is.
class EinviteApiException implements Exception {
  EinviteApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

class EinviteApi {
  EinviteApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 30);

  // ---------------------------------------------------------------------------
  // Plumbing
  // ---------------------------------------------------------------------------

  Uri _uri(String path) => Uri.parse('${ApiConfig.apiBase}/einvites/$path');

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
      debugPrint('[EinviteApi] token read failed: $e');
    }
    return headers;
  }

  /// The signed-in user's id, or empty when there is none.
  Future<String> currentUserId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getInt('user_id');
      if (id != null) return '$id';
      return prefs.getString('user_id') ?? '';
    } catch (_) {
      return '';
    }
  }

  dynamic _decode(http.Response res, String fallback) {
    dynamic body;
    try {
      body = res.body.trim().isEmpty ? null : jsonDecode(res.body);
    } catch (_) {
      body = null;
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return body;

    debugPrint('[EinviteApi] HTTP ${res.statusCode}: ${res.body}');
    throw EinviteApiException(
      _messageFor(res.statusCode, body, fallback),
      statusCode: res.statusCode,
    );
  }

  String _messageFor(int status, dynamic body, String fallback) {
    // if (status == 401 || status == 403) {
    if (status == 401) {
      return 'Please sign in again to save your invitation.';
    }
    if (status == 403) {
      // The owner-only endpoints (sharing, RSVPs, video, payment) answer 403
      // with a reason worth showing, e.g. "Only the owner can share this".
      final message = body is Map ? body['message'] : null;
      if (message is String && message.isNotEmpty && message.length <= 160) {
        return message;
      }
      return 'Please sign in again to save your invitation.';
    }
    if (status >= 500) {
      return 'Our server is busy right now. Please try again shortly.';
    }
    // The web surfaces `body.message`; keep that, but never a wall of text.
    final message = body is Map ? body['message'] : null;
    if (message is String && message.isNotEmpty && message.length <= 160) {
      return message;
    }
    return fallback;
  }

  /// `created?.data || created` — the website accepts either envelope.
  Map<String, dynamic>? _unwrap(dynamic body) {
    if (body is Map) {
      final data = body['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
      return Map<String, dynamic>.from(body);
    }
    return null;
  }

  Future<T> _guard<T>(Future<T> Function() run, String fallback) async {
    try {
      return await run();
    } on EinviteApiException {
      rethrow;
    } on TimeoutException {
      throw EinviteApiException(
        'This is taking too long. Check your connection and try again.',
      );
    } catch (e) {
      debugPrint('[EinviteApi] $fallback: $e');
      throw EinviteApiException(
        'Could not reach HappyWedz. Check your connection and try again.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Endpoints
  // ---------------------------------------------------------------------------

  /// A template or a customer's saved copy — `getCard`.
  Future<Map<String, dynamic>> getCard(String idOrSlug) {
    return _guard(() async {
      final res = await _client
          .get(_uri('cards/${Uri.encodeComponent(idOrSlug)}'),
              headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
      final body = _decode(res, 'Failed to load the invitation');
      final data = body is Map ? body['data'] : null;
      if (data is! Map) {
        throw EinviteApiException('This invitation could not be found.');
      }
      return Map<String, dynamic>.from(data);
    }, 'getCard');
  }

  /// Saves a first copy of a template as the customer's own card.
  ///
  /// Sends `ownerUserId` as the card editor on the website does (its newer
  /// video editor leaves it to the token; including it is harmless).
  Future<Map<String, dynamic>> createInstance({
    required String name,
    required List<EinvitePage> pages,
    required String originalTemplateId,
    required String ownerUserId,
  }) {
    return _guard(() async {
      final res = await _client
          .post(
            _uri('cards/instances'),
            headers: await _headers(),
            body: jsonEncode({
              'name': name,
              'pages': pages.map((p) => p.toSaveJson()).toList(),
              'originalTemplateId': originalTemplateId,
              'ownerUserId': ownerUserId,
            }),
          )
          .timeout(_timeout);
      final saved = _unwrap(_decode(res, 'Failed to save your invitation.'));
      if (saved == null || saved['id'] == null) {
        throw EinviteApiException('Failed to save your invitation.');
      }
      return saved;
    }, 'createInstance');
  }

  /// Saves changes to a card the customer already owns.
  Future<Map<String, dynamic>> updateInstance(
    String id, {
    required String name,
    required List<EinvitePage> pages,
  }) {
    return _guard(() async {
      final res = await _client
          .put(
            _uri('cards/${Uri.encodeComponent(id)}/instance'),
            headers: await _headers(),
            body: jsonEncode({
              'name': name,
              'pages': pages.map((p) => p.toSaveJson()).toList(),
            }),
          )
          .timeout(_timeout);
      final saved = _unwrap(_decode(res, 'Failed to save your invitation.'));
      if (saved == null) {
        throw EinviteApiException('Failed to save your invitation.');
      }
      return saved;
    }, 'updateInstance');
  }

  /// The signed-in customer's saved cards — `getUserEinvites`.
  Future<List<Map<String, dynamic>>> getMyCards() {
    return _guard(() async {
      final userId = await currentUserId();
      if (userId.isEmpty) {
        throw EinviteApiException(
          'Please sign in to see your cards.',
          statusCode: 401,
        );
      }
      final res = await _client
          .get(_uri('${Uri.encodeComponent(userId)}/einvites'),
              headers: await _headers())
          .timeout(_timeout);
      final body = _decode(res, 'Failed to load your cards');

      // `Array.isArray(data) ? data : data?.data || []`
      final rows = body is List ? body : (body is Map ? body['data'] : null);
      if (rows is! List) return const [];
      return rows
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }, 'getMyCards');
  }

  // ---------------------------------------------------------------------------
  // 2026-12 port: catalogue, payment, sharing, RSVPs, video render.
  // Paths and bodies are the website's `einviteApi.js`, verbatim.
  // ---------------------------------------------------------------------------

  /// JSON request with the login token; returns the decoded body.
  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    required String fallback,
  }) {
    return _guard(() async {
      final request = http.Request(method, _uri(path))
        ..headers.addAll(await _headers());
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client.send(request).timeout(_timeout);
      final res = await http.Response.fromStream(streamed).timeout(_timeout);
      return _decode(res, fallback);
    }, fallback);
  }

  /// `body?.data` as a map, or empty.
  Map<String, dynamic> _dataMap(dynamic body) {
    final data = body is Map ? body['data'] : null;
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  /// `body?.data || []` as maps.
  List<Map<String, dynamic>> _dataList(dynamic body) {
    final data = body is Map ? body['data'] : body;
    if (data is! List) return const [];
    return [
      for (final row in data)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  /// `getTemplates` — the public catalogue with filters and per-type counts.
  /// Only non-empty filters are sent, as the web builds its query.
  Future<EinviteCatalogPage> getTemplates({
    String? cardType,
    String? culture,
    String? theme,
    String? price,
    String? sort,
    String? search,
    int page = 1,
    int limit = kEinvitePageSize,
  }) {
    return _guard(() async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      void put(String key, String? value) {
        if (value != null && value.trim().isNotEmpty) params[key] = value.trim();
      }

      put('cardType', cardType);
      put('culture', culture);
      put('theme', theme);
      put('price', price);
      put('sort', sort);
      put('search', search);
      final uri = _uri('cards').replace(queryParameters: params);
      final res = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_timeout);
      return EinviteCatalogPage.fromJson(
        _decode(res, 'Failed to load invitation designs'),
      );
    }, 'getTemplates');
  }

  // ----- Paying for a paid design -----

  /// `checkout` — creates the order for a saved copy.
  Future<EinviteCheckout> checkout(String id) async {
    final body = await _send(
      'POST',
      'cards/${Uri.encodeComponent(id)}/checkout',
      fallback: "Couldn't start the payment",
    );
    final checkout = EinviteCheckout.fromJson(_dataMap(body));
    if (!checkout.isUsable) {
      throw EinviteApiException("Couldn't start the payment");
    }
    return checkout;
  }

  /// `verifyPayment` — the gateway's three fields, as Razorpay returns them.
  /// Resolves with the paid order (`orderNumber`, …).
  Future<Map<String, dynamic>> verifyPayment(Map<String, dynamic> payment) async {
    final body = await _send(
      'POST',
      'orders/verify',
      body: payment,
      fallback: "Couldn't confirm the payment",
    );
    return _dataMap(body);
  }

  // ----- Share links -----

  Future<List<EinviteShareLink>> getShareLinks(String cardId) async {
    final body = await _send(
      'GET',
      'cards/${Uri.encodeComponent(cardId)}/share-links',
      fallback: 'Failed to load your links',
    );
    return [for (final m in _dataList(body)) EinviteShareLink.fromJson(m)];
  }

  Future<EinviteShareLink> createShareLink(
    String cardId, {
    required String label,
    List<String>? pageIds,
  }) async {
    final body = await _send(
      'POST',
      'cards/${Uri.encodeComponent(cardId)}/share-links',
      body: {'label': label, 'pageIds': pageIds},
      fallback: 'Failed to create the link',
    );
    return EinviteShareLink.fromJson(_dataMap(body));
  }

  /// `patch` is `{pageIds}` or `{isActive}`, as the web sends them.
  Future<Map<String, dynamic>> updateShareLink(
    String linkId,
    Map<String, dynamic> patch,
  ) async {
    final body = await _send(
      'PUT',
      'share-links/${Uri.encodeComponent(linkId)}',
      body: patch,
      fallback: 'Failed to update the link',
    );
    return _dataMap(body);
  }

  Future<void> deleteShareLink(String linkId) async {
    await _send(
      'DELETE',
      'share-links/${Uri.encodeComponent(linkId)}',
      fallback: 'Failed to delete the link',
    );
  }

  // ----- Personal invitations to guests -----

  /// The couple's guest list — the same `GET /guestlist/user/:userId` the
  /// app's Guest List screen reads (`{success, guests: [...]}`).
  Future<List<EinviteGuest>> getGuests() {
    return _guard(() async {
      final userId = await currentUserId();
      if (userId.isEmpty) {
        throw EinviteApiException(
          'Please sign in to see your guest list.',
          statusCode: 401,
        );
      }
      final res = await _client
          .get(
            Uri.parse(
              '${ApiConfig.apiBase}/guestlist/user/${Uri.encodeComponent(userId)}',
            ),
            headers: await _headers(),
          )
          .timeout(_timeout);
      final body = _decode(res, "Couldn't load your guest list.");
      final guests = body is Map ? body['guests'] : null;
      if (guests is! List) return const [];
      return [
        for (final g in guests)
          if (g is Map) EinviteGuest.fromJson(Map<String, dynamic>.from(g)),
      ];
    }, "Couldn't load your guest list.");
  }

  /// Ceremonies (`GET /guestlist/events`). Empty when there are none or the
  /// call fails — the web then simply hides the ceremony filter.
  Future<List<EinviteGuestEvent>> getGuestEvents() async {
    try {
      final res = await _client
          .get(
            Uri.parse('${ApiConfig.apiBase}/guestlist/events'),
            headers: await _headers(),
          )
          .timeout(_timeout);
      final body = _decode(res, "Couldn't load your ceremonies.");
      final events = body is Map ? body['events'] : null;
      if (events is! List) return const [];
      return [
        for (final e in events)
          if (e is Map) EinviteGuestEvent.fromJson(Map<String, dynamic>.from(e)),
      ];
    } catch (e) {
      debugPrint('[EinviteApi] getGuestEvents: $e');
      return const [];
    }
  }

  /// `createGuestLinks` — one personal link per guest. Each row is
  /// `{guestId, link: {token, …}}`.
  Future<List<Map<String, dynamic>>> createGuestLinks(
    String cardId, {
    required List<int> guestIds,
    List<String>? pageIds,
  }) async {
    final body = await _send(
      'POST',
      'cards/${Uri.encodeComponent(cardId)}/guest-links',
      body: {'guestIds': guestIds, 'pageIds': pageIds},
      fallback: 'Failed to create guest links',
    );
    return _dataList(body);
  }

  /// A single guest's personal link URL (`personalLink` on the web).
  Future<String> personalLink(
    String cardId, {
    required int guestId,
    List<String>? pageIds,
  }) async {
    final rows = await createGuestLinks(
      cardId,
      guestIds: [guestId],
      pageIds: pageIds,
    );
    final link = rows.isEmpty ? null : rows.first['link'];
    final token = link is Map ? '${link['token'] ?? ''}' : '';
    if (token.isEmpty) throw EinviteApiException("Couldn't create the link");
    return einviteShareLinkUrl(token);
  }

  Future<EinviteEmailResult> sendGuestEmails(
    String cardId, {
    required List<int> guestIds,
    List<String>? pageIds,
    String message = '',
    int? eventId,
  }) async {
    final body = await _send(
      'POST',
      'cards/${Uri.encodeComponent(cardId)}/send-emails',
      body: {
        'guestIds': guestIds,
        'pageIds': pageIds,
        'message': message,
        'eventId': eventId,
      },
      fallback: 'Failed to send the emails',
    );
    return EinviteEmailResult.fromJson(body);
  }

  /// The whole WhatsApp list in one request: each guest's link, the message
  /// already written, and whether they have been sent to before.
  Future<EinviteWhatsappBatch> prepareWhatsappSends(
    String cardId, {
    required List<int> guestIds,
    List<String>? pageIds,
    String message = '',
    int? eventId,
  }) async {
    final body = await _send(
      'POST',
      'cards/${Uri.encodeComponent(cardId)}/whatsapp-batch',
      body: {
        'guestIds': guestIds,
        'pageIds': pageIds,
        'message': message,
        'eventId': eventId,
      },
      fallback: 'Failed to prepare the WhatsApp invitations',
    );
    return EinviteWhatsappBatch.fromJson(_dataMap(body));
  }

  /// WhatsApp sends from the couple's own phone, so this is the only record
  /// that a guest has been invited.
  Future<void> markInvitesSent(
    String cardId, {
    required List<int> guestIds,
    String channel = 'whatsapp',
    int? eventId,
  }) async {
    await _send(
      'POST',
      'cards/${Uri.encodeComponent(cardId)}/mark-sent',
      body: {'guestIds': guestIds, 'channel': channel, 'eventId': eventId},
      fallback: 'Failed to record the invitations',
    );
  }

  Future<List<EinviteInviteSend>> getInviteSends(String cardId) async {
    final body = await _send(
      'GET',
      'cards/${Uri.encodeComponent(cardId)}/sends',
      fallback: 'Failed to load what has been sent',
    );
    return [for (final m in _dataList(body)) EinviteInviteSend.fromJson(m)];
  }

  Future<EinviteRsvpReport> getRsvps(String cardId) async {
    final body = await _send(
      'GET',
      'cards/${Uri.encodeComponent(cardId)}/rsvps',
      fallback: 'Failed to load RSVPs',
    );
    return EinviteRsvpReport.fromJson(body);
  }

  // ----- Video invitations -----

  /// `startVideoRender` — multipart: `layers` (JSON of where each text box
  /// goes) plus every PNG frame as `frames`, in layer order.
  Future<EinviteVideoRender> startVideoRender(
    String cardId, {
    required List<Map<String, dynamic>> layers,
    required List<Uint8List> frames,
  }) {
    return _guard(() async {
      final request = http.MultipartRequest(
        'POST',
        _uri('cards/${Uri.encodeComponent(cardId)}/render'),
      );
      final headers = await _headers();
      // The multipart boundary sets its own content type.
      headers.remove('Content-Type');
      request.headers.addAll(headers);
      request.fields['layers'] = jsonEncode(layers);
      for (var i = 0; i < frames.length; i++) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'frames',
            frames[i],
            filename: 'frame-$i.png',
            contentType: _pngType,
          ),
        );
      }
      // Frames can run to a few MB; give the upload more room.
      final streamed =
          await _client.send(request).timeout(const Duration(seconds: 120));
      final res = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 120));
      final body = _decode(res, 'Failed to start creating the video');
      return EinviteVideoRender.fromJson(_dataMap(body));
    }, 'Failed to start creating the video');
  }

  static final MediaType _pngType = MediaType('image', 'png');

  /// `getVideoRender` — the latest render's status, or null data → none.
  Future<Map<String, dynamic>> getVideoRender(String cardId) async {
    final body = await _send(
      'GET',
      'cards/${Uri.encodeComponent(cardId)}/render',
      fallback: 'Failed to check the video',
    );
    return _dataMap(body);
  }
}
