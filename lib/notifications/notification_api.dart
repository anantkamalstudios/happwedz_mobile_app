import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/api_config.dart';

/// Backend contract for couple-app push notifications
/// (`backend/src/USER_APP_PUSH.md`, 2026-12-15):
///
/// * `POST /devices`, `DELETE /devices` — the phone's FCM token.
/// * `GET /notifications`, `/notifications/unread-count`,
///   `PATCH /notifications/:id/read`, `PATCH /notifications/read-all` — the
///   bell list.
/// * `GET` / `PUT /notifications/settings` — per-category on/off.
///
/// Every call uses the customer login token (`Authorization: Bearer`).
class NotificationApi {
  NotificationApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 20);

  Future<Map<String, String>> _headers({bool json = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(ApiConfig.authTokenKey) ?? '';
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('${ApiConfig.apiBase}$path').replace(queryParameters: query);

  Map<String, dynamic> _decode(http.Response res) {
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw NotificationApiException(res.statusCode, res.body);
    }
    final body = json.decode(res.body);
    return body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{};
  }

  // ------------------------------------------------------------ devices

  /// Safe to call repeatedly; the backend moves the token to this account if
  /// the phone was signed in to another one.
  Future<void> registerDevice({
    required String token,
    required String platform,
    required String appVersion,
  }) async {
    final res = await _client
        .post(
          _uri('/devices'),
          headers: await _headers(json: true),
          body: json.encode({
            'token': token,
            'platform': platform,
            'appVersion': appVersion,
          }),
        )
        .timeout(_timeout);
    _decode(res);
  }

  /// Called on logout, before the auth token is thrown away.
  Future<void> removeDevice(String token) async {
    final res = await _client
        .delete(
          _uri('/devices'),
          headers: await _headers(json: true),
          body: json.encode({'token': token}),
        )
        .timeout(_timeout);
    _decode(res);
  }

  // ------------------------------------------------------------ bell list

  Future<NotificationPage> fetchNotifications({
    int page = 1,
    int limit = 20,
    bool unreadOnly = false,
  }) async {
    final res = await _client
        .get(
          _uri('/notifications', {
            'page': '$page',
            'limit': '$limit',
            if (unreadOnly) 'unreadOnly': 'true',
          }),
          headers: await _headers(),
        )
        .timeout(_timeout);
    return NotificationPage.fromJson(_decode(res));
  }

  Future<int> unreadCount() async {
    final res = await _client
        .get(_uri('/notifications/unread-count'), headers: await _headers())
        .timeout(_timeout);
    return _asInt(_decode(res)['unreadCount']);
  }

  /// Returns the new unread count.
  Future<int> markRead(String notificationId) async {
    final res = await _client
        .patch(
          _uri('/notifications/${Uri.encodeComponent(notificationId)}/read'),
          headers: await _headers(),
        )
        .timeout(_timeout);
    return _asInt(_decode(res)['unreadCount']);
  }

  /// Returns the new unread count (0).
  Future<int> markAllRead() async {
    final res = await _client
        .patch(_uri('/notifications/read-all'), headers: await _headers())
        .timeout(_timeout);
    return _asInt(_decode(res)['unreadCount']);
  }

  // ------------------------------------------------------------ settings

  Future<NotificationSettings> fetchSettings() async {
    final res = await _client
        .get(_uri('/notifications/settings'), headers: await _headers())
        .timeout(_timeout);
    return NotificationSettings.fromJson(_decode(res));
  }

  /// Sends only the changed categories; returns the saved settings.
  Future<NotificationSettings> updateSettings(
    Map<String, bool> categories,
  ) async {
    final res = await _client
        .put(
          _uri('/notifications/settings'),
          headers: await _headers(json: true),
          body: json.encode({'categories': categories}),
        )
        .timeout(_timeout);
    return NotificationSettings.fromJson(_decode(res));
  }
}

class NotificationApiException implements Exception {
  NotificationApiException(this.statusCode, this.body);

  final int statusCode;
  final String body;

  @override
  String toString() => 'NotificationApiException($statusCode)';
}

int _asInt(Object? v) =>
    v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

/// One row of `GET /notifications`. [data] keeps real JSON types; [type] and
/// [targetId] are what the push router needs.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.category,
    required this.title,
    required this.body,
    required this.data,
    required this.createdAt,
    required this.isRead,
  });

  final String id;
  final String type;
  final String category;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime? createdAt;
  final bool isRead;

  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final data = j['data'] is Map
        ? Map<String, dynamic>.from(j['data'] as Map)
        : <String, dynamic>{};
    return AppNotification(
      id: '${j['id'] ?? ''}',
      type: '${j['type'] ?? data['type'] ?? ''}',
      category: '${j['category'] ?? data['category'] ?? ''}',
      title: '${j['title'] ?? ''}',
      body: '${j['body'] ?? ''}',
      data: data,
      createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}')?.toLocal(),
      isRead: j['isRead'] == true,
    );
  }

  AppNotification copyWith({bool? isRead}) => AppNotification(
        id: id,
        type: type,
        category: category,
        title: title,
        body: body,
        data: data,
        createdAt: createdAt,
        isRead: isRead ?? this.isRead,
      );

  /// The same string map a push carries, so a tap in the list and a tap on a
  /// push go through one router. The list keeps numbers as numbers; the push
  /// sends strings.
  Map<String, String> get pushData => {
        for (final e in data.entries)
          if (e.value != null) e.key: '${e.value}',
        'type': type,
        'notificationId': id,
        if (category.isNotEmpty) 'category': category,
      };
}

class NotificationPage {
  const NotificationPage({
    required this.items,
    required this.unreadCount,
    required this.page,
    required this.hasMore,
  });

  final List<AppNotification> items;
  final int unreadCount;
  final int page;
  final bool hasMore;

  factory NotificationPage.fromJson(Map<String, dynamic> j) {
    final raw = j['items'] is List ? j['items'] as List : const [];
    return NotificationPage(
      items: raw
          .whereType<Map>()
          .map((m) => AppNotification.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      unreadCount: _asInt(j['unreadCount']),
      page: _asInt(j['page']),
      hasMore: j['hasMore'] == true,
    );
  }
}

/// One toggle on the settings screen.
@immutable
class NotificationCategory {
  const NotificationCategory({
    required this.key,
    required this.label,
    required this.enabled,
    required this.locked,
  });

  final String key;
  final String label;
  final bool enabled;

  /// `account` is locked on: shown, not changeable.
  final bool locked;

  factory NotificationCategory.fromJson(Map<String, dynamic> j) =>
      NotificationCategory(
        key: '${j['key'] ?? ''}',
        label: '${j['label'] ?? j['key'] ?? ''}',
        enabled: j['enabled'] == true,
        locked: j['locked'] == true,
      );
}

class NotificationSettings {
  const NotificationSettings({
    required this.categories,
    required this.quietHoursNote,
    required this.quietStart,
    required this.quietEnd,
  });

  final List<NotificationCategory> categories;
  final String quietHoursNote;
  final String quietStart;
  final String quietEnd;

  factory NotificationSettings.fromJson(Map<String, dynamic> j) {
    final available =
        j['available'] is List ? j['available'] as List : const [];
    var categories = available
        .whereType<Map>()
        .map((m) =>
            NotificationCategory.fromJson(Map<String, dynamic>.from(m)))
        .where((c) => c.key.isNotEmpty)
        .toList();
    // Fall back to the plain `categories` map if `available` is missing.
    if (categories.isEmpty && j['categories'] is Map) {
      categories = (j['categories'] as Map)
          .entries
          .map((e) => NotificationCategory(
                key: '${e.key}',
                label: '${e.key}',
                enabled: e.value == true,
                locked: '${e.key}' == 'account',
              ))
          .toList();
    }
    final quiet = j['quietHours'] is Map
        ? Map<String, dynamic>.from(j['quietHours'] as Map)
        : const <String, dynamic>{};
    return NotificationSettings(
      categories: categories,
      quietHoursNote: '${quiet['note'] ?? ''}',
      quietStart: '${quiet['start'] ?? ''}',
      quietEnd: '${quiet['end'] ?? ''}',
    );
  }
}
