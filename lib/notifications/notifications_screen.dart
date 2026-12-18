import 'package:flutter/material.dart';

import '../core/core.dart';
import 'notification_api.dart';
import 'notification_settings_screen.dart';
import 'push_service.dart';

/// The bell: every notification the backend sent this account, newest first
/// (`GET /notifications`), including muted ones and ones held back for quiet
/// hours. Tapping a row opens the same screen as tapping the push.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.api});

  /// Injected in tests.
  final NotificationApi? api;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final NotificationApi _api = widget.api ?? PushService.instance.api;
  final ScrollController _scroll = ScrollController();

  final List<AppNotification> _items = [];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) _loadMore();
    });
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _items.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final page = await _api.fetchNotifications(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _page += 1;
        _hasMore = page.hasMore && page.items.isNotEmpty;
      });
      PushService.instance.unreadCount.value = page.unreadCount;
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    try {
      final unread = await _api.markAllRead();
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _items.length; i++) {
          _items[i] = _items[i].copyWith(isRead: true);
        }
      });
      PushService.instance.unreadCount.value = unread;
    } catch (_) {
      if (mounted) AppSnackbar.error(context, 'Could not mark all as read.');
    }
  }

  void _open(int index) {
    final n = _items[index];
    if (!n.isRead) setState(() => _items[index] = n.copyWith(isRead: true));
    // Marks it read on the server and opens the screen.
    PushService.instance.openFromNotification(n.pushData);
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _items.any((n) => !n.isRead);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        title: 'Notifications',
        actions: [
          if (hasUnread)
            IconButton(
              tooltip: 'Mark all as read',
              icon: const Icon(Icons.done_all_rounded),
              onPressed: _markAllRead,
            ),
          IconButton(
            tooltip: 'Notification settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => NotificationSettingsScreen(api: _api),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _refresh,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_items.isEmpty) {
      Widget child;
      if (_loading) {
        child = const AppLoader();
      } else if (_error != null) {
        child = ErrorState(error: _error, onRetry: _refresh);
      } else {
        child = const EmptyState(
          icon: Icons.notifications_none_rounded,
          title: 'No notifications yet',
          message: 'Vendor replies, booking updates and guest RSVPs '
              'will show up here.',
        );
      }
      // Scrollable so pull-to-refresh still works on an empty list.
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.15),
          child,
        ],
      );
    }
    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      itemCount: _items.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, __) =>
          const Divider(height: 1, indent: 72, color: AppColors.divider),
      itemBuilder: (context, i) {
        if (i >= _items.length) {
          return const AppLoader(padding: EdgeInsets.all(AppSpacing.lg));
        }
        return _NotificationTile(
          key: ValueKey('notification.${_items[i].id}'),
          item: _items[i],
          onTap: () => _open(i),
        );
      },
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({super.key, required this.item, required this.onTap});

  final AppNotification item;
  final VoidCallback onTap;

  static const Map<String, IconData> _icons = {
    'chat': Icons.chat_bubble_outline_rounded,
    'bookings': Icons.receipt_long_rounded,
    'rsvps': Icons.how_to_reg_rounded,
    'albums': Icons.photo_library_outlined,
    'account': Icons.person_outline_rounded,
    'planning': Icons.event_note_rounded,
    'offers': Icons.local_offer_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final unread = !item.isRead;
    return Material(
      color: unread ? AppColors.pinkSurface.withValues(alpha: 0.45) : null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.hotPink.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _icons[item.category] ?? Icons.notifications_none_rounded,
                  color: AppColors.hotPink,
                  size: 22,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.cardTitle.copyWith(
                        fontWeight:
                            unread ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.bodySm,
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(timeAgo(item.createdAt), style: AppText.caption),
                  ],
                ),
              ),
              if (unread)
                Container(
                  margin: const EdgeInsets.only(left: AppSpacing.sm, top: 6),
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Just now", "5 min ago", "3 h ago", "2 days ago", then the date.
String timeAgo(DateTime? at, {DateTime? now}) {
  if (at == null) return '';
  final diff = (now ?? DateTime.now()).difference(at);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) {
    return diff.inDays == 1 ? '1 day ago' : '${diff.inDays} days ago';
  }
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${at.day} ${months[at.month - 1]} ${at.year}';
}
