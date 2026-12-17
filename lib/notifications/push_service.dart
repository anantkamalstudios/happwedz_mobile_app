import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../RealWedding/share_ur_story.dart';
import '../InboxScreen.dart';
import '../authservice.dart';
import '../chat_page_new.dart';
import '../einvite1/ui/share/einvite_share_screen.dart';
import '../ideas.dart' show RealWeddingDetailPage;
import '../ideas_real_weddings.dart' show RealWeddingsApi;
import '../main.dart' show rootNavigatorKey;
import '../my_bookings/my_bookings.dart';
import '../wedding_album/ui/wedding_album_dashboard_page.dart';
import 'notification_api.dart';
import 'notifications_screen.dart';

/// Push notifications for the couple app (backend contract:
/// `backend/src/USER_APP_PUSH.md`).
///
/// * Registers this phone's FCM token after sign-in, on every start while
///   signed in and when FCM rotates it; removes it on logout.
/// * Shows a push that arrives while the app is open (FCM only shows it by
///   itself when the app is in the background or killed), except a chat
///   message for the chat already on screen.
/// * Opens the right screen when a notification is tapped, in all three
///   app states, and marks it read.
/// * Keeps [unreadCount] for the bell badge.
///
/// Permission is not asked on first launch: [askPermission] is called from
/// Inbox, Planning and after the first enquiry.
class PushService with WidgetsBindingObserver {
  PushService._();

  static final PushService instance = PushService._();

  /// Unread notifications for the bell badge; 0 for a guest.
  final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);

  final NotificationApi api = NotificationApi();
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  bool _initialised = false;
  bool _wasAuthenticated = false;
  String? _registeredToken;
  Map<String, String>? _pendingTap;

  static const String _askedKey = 'push_permission_asked';

  /// Android channels, as the backend's `android.notification.channelId`.
  static const List<AndroidNotificationChannel> channels = [
    AndroidNotificationChannel('chat', 'Chat with vendors',
        importance: Importance.high),
    AndroidNotificationChannel('bookings', 'Bookings & payments',
        importance: Importance.high),
    AndroidNotificationChannel('rsvps', 'Guest RSVPs'),
    AndroidNotificationChannel('albums', 'Wedding album & photos'),
    AndroidNotificationChannel('account', 'Account & updates'),
    AndroidNotificationChannel('planning', 'Planning reminders'),
    AndroidNotificationChannel('offers', 'Offers & tips',
        importance: Importance.low),
  ];

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Call once after `Firebase.initializeApp()`. Never throws: a push
  /// problem must not stop the app from starting.
  Future<void> init() async {
    if (_initialised || !_supported) return;
    _initialised = true;
    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final data = _decodePayload(response.payload);
          if (data != null) openFromNotification(data);
        },
      );

      final android = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      for (final channel in channels) {
        await android?.createNotificationChannel(channel);
      }

      // The app shows foreground pushes itself (so it can skip the open
      // chat), so iOS must not show them a second time.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );

      FirebaseMessaging.onMessage.listen(_onForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp
          .listen((m) => openFromNotification(_stringData(m)));
      FirebaseMessaging.instance.onTokenRefresh.listen((t) => _register(t));

      // Tapped while the app was killed: by FCM, or by a local notification.
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        openFromNotification(_stringData(initial));
      } else {
        final launch = await _local.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp ?? false) {
          final data = _decodePayload(launch!.notificationResponse?.payload);
          if (data != null) openFromNotification(data);
        }
      }

      WidgetsBinding.instance.addObserver(this);
      AuthSession.instance.addListener(_onAuthChanged);
      AuthSession.instance.onBeforeSignOut = unregister;
      _onAuthChanged();
    } catch (e) {
      debugPrint('Push init failed: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refreshUnread();
  }

  void _onAuthChanged() {
    final signedIn = AuthSession.instance.isAuthenticated;
    if (signedIn && !_wasAuthenticated) {
      _registerCurrentToken();
      refreshUnread();
    } else if (!signedIn && _wasAuthenticated) {
      _registeredToken = null;
      unreadCount.value = 0;
    }
    _wasAuthenticated = signedIn;
    if (signedIn) _flushPendingTap();
  }

  // ------------------------------------------------------------ permission

  /// Asks once, at a useful moment, and only for a signed-in user. Later
  /// calls do nothing; the user can still change it in system settings.
  Future<void> askPermission() async {
    if (!_supported || !AuthSession.instance.isAuthenticated) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) ?? false) return;
      await prefs.setBool(_askedKey, true);
      final settings = await FirebaseMessaging.instance.requestPermission();
      debugPrint('Push permission: ${settings.authorizationStatus}');
      // iOS only issues an APNs (and so FCM) token once allowed.
      await _registerCurrentToken();
    } catch (e) {
      debugPrint('Push permission request failed: $e');
    }
  }

  // ------------------------------------------------------------ token

  Future<void> _registerCurrentToken() async {
    if (!_supported || !AuthSession.instance.isAuthenticated) return;
    try {
      if (Platform.isIOS &&
          await FirebaseMessaging.instance.getAPNSToken() == null) {
        return; // not allowed yet, or APNs not ready; onTokenRefresh follows
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _register(token);
    } catch (e) {
      debugPrint('FCM token unavailable: $e');
    }
  }

  Future<void> _register(String token) async {
    if (!AuthSession.instance.isAuthenticated || token == _registeredToken) {
      return;
    }
    try {
      final info = await PackageInfo.fromPlatform();
      await api.registerDevice(
        token: token,
        platform: Platform.isIOS ? 'ios' : 'android',
        appVersion: info.version,
      );
      _registeredToken = token;
    } catch (e) {
      debugPrint('Device register failed: $e');
    }
  }

  /// Removes this phone from the signed-in account. Runs before logout
  /// clears the auth token ([AuthSession.onBeforeSignOut]); best effort.
  Future<void> unregister() async {
    if (!_supported) return;
    try {
      final token = _registeredToken ??
          await FirebaseMessaging.instance
              .getToken()
              .timeout(const Duration(seconds: 5));
      if (token != null) {
        await api.removeDevice(token).timeout(const Duration(seconds: 8));
      }
    } catch (e) {
      debugPrint('Device remove failed: $e');
    }
    _registeredToken = null;
  }

  // ------------------------------------------------------------ badge

  Future<void> refreshUnread() async {
    if (!AuthSession.instance.isAuthenticated) {
      unreadCount.value = 0;
      return;
    }
    try {
      unreadCount.value = await api.unreadCount();
    } catch (e) {
      debugPrint('Unread count failed: $e');
    }
  }

  // ------------------------------------------------------------ foreground

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    refreshUnread();
    final data = _stringData(message);
    final conversation = int.tryParse(data['conversationId'] ?? '');
    if (data['type'] == 'chat_message' &&
        conversation != null &&
        conversation == ChatPage.activeConversationId) {
      return; // the user is reading this chat already
    }
    final n = message.notification;
    if (n == null) return;
    final category = data['category'] ?? 'account';
    final channel = channels.firstWhere(
      (c) => c.id == category,
      orElse: () => channels[4],
    );
    // Same tag as the backend's grouping, so a newer chat message or RSVP
    // batch replaces the older one.
    final tag = data['type'] == 'chat_message'
        ? 'chat:${data['conversationId'] ?? data['id']}'
        : (data['type'] == 'rsvp_received'
            ? 'rsvp:${data['cardId'] ?? data['id']}'
            : null);
    try {
      await _local.show(
        id: (tag ?? data['notificationId'] ?? '${message.messageId}')
            .hashCode,
        title: n.title,
        body: n.body,
        payload: json.encode(data),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            importance: channel.importance,
            priority: channel.importance == Importance.high
                ? Priority.high
                : Priority.defaultPriority,
            tag: tag,
            icon: '@drawable/ic_stat_notification',
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('Showing push failed: $e');
    }
  }

  // ------------------------------------------------------------ taps

  /// Opens the screen for a tapped push or bell-list row and marks it read.
  /// A tap that arrives before the app is ready (cold start) waits for it.
  void openFromNotification(Map<String, String> data) {
    _pendingTap = data;
    _flushPendingTap();
  }

  void _flushPendingTap() {
    final data = _pendingTap;
    if (data == null) return;
    final navigator = rootNavigatorKey.currentState;
    if (navigator == null || !AuthSession.instance.isReady) {
      // Splash still up: try again shortly.
      Future.delayed(const Duration(milliseconds: 400), _flushPendingTap);
      return;
    }
    _pendingTap = null;
    if (!AuthSession.instance.isAuthenticated) return; // signed out since
    final id = data['notificationId'];
    if (id != null && id.isNotEmpty) {
      api.markRead(id).then((n) => unreadCount.value = n).catchError((e) {
        debugPrint('Mark read failed: $e');
        return 0;
      });
    }
    _route(navigator, data);
  }

  Future<void> _route(NavigatorState nav, Map<String, String> d) async {
    final type = d['type'] ?? '';
    final id = d['id'] ?? '';
    Widget? page;
    switch (type) {
      case 'chat_message':
        page = await _chatPage(d) ?? const Inboxscreen();
        break;
      case 'quotation_received':
      case 'price_update':
      case 'payment_confirmation':
      case 'booking_confirmed':
      case 'booking_failed':
      case 'booking_cancelled':
      case 'payment_failed':
      case 'refund_completed':
        // Quotations, vendor-service payments and hotel / flight / cab /
        // insurance bookings are all listed here with their status.
        page = const MyBookingsScreen();
        break;
      case 'rsvp_received':
        final cardId = d['cardId'] ?? id;
        if (cardId.isNotEmpty) {
          page = EinviteShareScreen(cardId: cardId, openRsvps: true);
        }
        break;
      case 'album_photos_added':
        final websiteId = d['weddingWebsiteId'] ?? '';
        if (websiteId.isNotEmpty) {
          page = WeddingAlbumDashboardPage(websiteId: websiteId);
        }
        break;
      case 'story_published':
        page = await _storyPage(id);
        break;
      case 'story_rejected':
        page = const ShareWeddingStory();
        break;
    }
    nav.push(MaterialPageRoute(
      builder: (_) => page ?? const NotificationsScreen(),
    ));
  }

  /// Push data carries the conversation id; the chat screen needs the
  /// vendor, so look the conversation up.
  Future<Widget?> _chatPage(Map<String, String> d) async {
    final conversationId = int.tryParse(d['conversationId'] ?? d['id'] ?? '');
    if (conversationId == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt(UserPrefs.userIdKey);
      final token = prefs.getString(UserPrefs.tokenKey) ?? '';
      if (userId == null) return null;
      final res = await http.get(
        Uri.parse('${ChatService.baseUrl}/conversations'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final decoded = json.decode(res.body);
      final List list = decoded is List
          ? decoded
          : (decoded is Map
              ? (decoded['data'] ?? decoded['conversations'] ?? const [])
              : const []);
      for (final row in list.whereType<Map>()) {
        final c = ConversationSummary.fromJson(Map<String, dynamic>.from(row));
        if (c.id != conversationId || c.vendorId == 0) continue;
        return ChatPage(
          currentUid: userId,
          otherUid: c.vendorId,
          otherName: c.vendorName,
          vendorId: c.vendorId,
        );
      }
    } catch (e) {
      debugPrint('Chat lookup for push failed: $e');
    }
    return null;
  }

  Future<Widget?> _storyPage(String id) async {
    final storyId = int.tryParse(id);
    if (storyId == null) return null;
    try {
      final weddings = await RealWeddingsApi().fetchWeddings();
      for (final w in weddings) {
        if (w.id == storyId) return RealWeddingDetailPage(wedding: w);
      }
    } catch (e) {
      debugPrint('Story lookup for push failed: $e');
    }
    return null;
  }

  // ------------------------------------------------------------ helpers

  /// `type` and `id` come from `message.data`; every value is a string.
  static Map<String, String> _stringData(RemoteMessage m) => {
        for (final e in m.data.entries) e.key: '${e.value}',
      };

  static Map<String, String>? _decodePayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = json.decode(payload);
      if (decoded is! Map) return null;
      return {for (final e in decoded.entries) '${e.key}': '${e.value}'};
    } catch (_) {
      return null;
    }
  }
}
