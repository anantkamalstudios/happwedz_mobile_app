import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';

// Only the old service card's no-image fallback used it.
// import '../core/config/api_config.dart';
import '../core/core.dart';
import '../main.dart' show requireAuthentication;
import '../honeymoon/data/honeymoon_api.dart';
import '../honeymoon/ui/bookings/cab_booking_detail_page.dart';
import '../honeymoon/models/booking_models.dart' show TravelBooking;
import '../honeymoon/ui/bookings/flight_booking_detail_page.dart'
    show FlightBookingDetailPage;
import '../honeymoon/ui/bookings/hotel_booking_detail_page.dart'
    show HotelBookingDetailPage;
import '../honeymoon/ui/bookings/insurance_booking_detail_page.dart'
    show InsuranceBookingDetailPage;
import '../honeymoon/insurance_config.dart' show insurerLabelFor;
import 'booking_status.dart';
import 'bookings_api.dart';
import 'deal_payment_box.dart';
import 'price_negotiation_box.dart';

/// My Bookings.
///
/// Three categories, matching the web dashboard's Booking tab — Wedding
/// Services (vendor quotation requests), Honeymoon Travel, and Shop Orders —
/// with Travel splitting into Hotels / Flights / Cabs / Insurance.
///
/// Shop orders come from the store backend, a separate service on its own
/// MongoDB. They arrive already reshaped into the same row vocabulary as
/// everything else, which is why they slot in as one more category rather
/// than needing a parallel structure.
///
/// All six lists load together with the screen, because the category tabs and
/// the travel rail count them. Panels are presentational: they filter and
/// render the rows handed to them, so switching sub-tabs is instant.
class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

enum _Category { services, travel, shop }

const List<({_Category key, String label})> _categories = [
  (key: _Category.services, label: 'Wedding Services'),
  (key: _Category.travel, label: 'Honeymoon Travel'),
  (key: _Category.shop, label: 'Shop Orders'),
];

const List<({BookingSource source, String label, IconData icon})>
_travelTabs = [
  (source: BookingSource.hotels, label: 'Hotels', icon: Icons.hotel_rounded),
  (source: BookingSource.flights, label: 'Flights', icon: Icons.flight_rounded),
  (source: BookingSource.cabs, label: 'Cabs', icon: Icons.local_taxi_rounded),
  (
    source: BookingSource.insurance,
    label: 'Insurance',
    icon: Icons.shield_rounded,
  ),
];

const List<BookingSource> _travelSources = [
  BookingSource.hotels,
  BookingSource.flights,
  BookingSource.cabs,
  BookingSource.insurance,
];

class _MyBookingsScreenState extends State<MyBookingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final BookingsController _data = BookingsController();

  /// Coming back to Travel lands where you left it, not always on Hotels.
  int _travelIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _categories.length, vsync: this)
      ..addListener(() => setState(() {}));
    _data
      ..addListener(_onData)
      ..loadAll();
  }

  void _onData() {
    if (!mounted) return;
    if (_data.signedOut) {
      // GUEST-FIRST: this used to `pushNamed('/customer-login')`, a route the
      // app never registered, so it threw. Ask for sign-in in place instead;
      // on success reload, on cancel leave the screen.
      _data.removeListener(_onData);
      _signInAndReload();
      return;
    }
    setState(() {});
  }

  Future<void> _signInAndReload() async {
    final signedIn = await requireAuthentication(
      context,
      reason: 'Sign in to see your bookings.',
    );
    if (!mounted) return;
    if (!signedIn) {
      Navigator.of(context).maybePop();
      return;
    }
    _data
      ..addListener(_onData)
      ..loadAll();
  }

  @override
  void dispose() {
    _data
      ..removeListener(_onData)
      ..dispose();
    _tabs.dispose();
    super.dispose();
  }

  /// Badge for one category tab: travel sums its four lists, the others
  /// forward their single list's count. Null while anything is unresolved.
  int? _countFor(_Category category) => switch (category) {
    _Category.services => _data.slice(BookingSource.quotations).count,
    _Category.travel => _data.totalOf(_travelSources),
    _Category.shop => _data.slice(BookingSource.orders).count,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.headerGradient),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildAppBar(context),
              TabBar(
                controller: _tabs,
                labelColor: AppColors.textOnPrimary,
                unselectedLabelColor: Colors.white70,
                indicatorColor: AppColors.textOnPrimary,
                indicatorSize: TabBarIndicatorSize.label,
                indicatorWeight: 3,
                labelStyle: AppText.button,
                unselectedLabelStyle: AppText.bodyStrong,
                dividerColor: Colors.transparent,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  for (final category in _categories)
                    Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(category.label),
                          _CategoryBadge(count: _countFor(category.key)),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _WeddingServicesPanel(data: _data),
                      _TravelSection(
                        data: _data,
                        index: _travelIndex,
                        onIndexChanged: (i) => setState(() => _travelIndex = i),
                      ),
                      _ShopPanel(data: _data),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          const AppBackButton(color: AppColors.textOnPrimary),
          Expanded(
            child: Text(
              'My Bookings',
              textAlign: TextAlign.center,
              style: AppText.pageTitle.copyWith(color: AppColors.textOnPrimary),
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// Count chip on a category tab. Renders nothing until the list resolves, so
/// a still-loading or failed category never claims a number.
class _CategoryBadge extends StatelessWidget {
  const _CategoryBadge({required this.count});

  final int? count;

  @override
  Widget build(BuildContext context) {
    if (count == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(left: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count',
        style: AppText.caption.copyWith(
          color: AppColors.textOnPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// =============================================================
// TRAVEL SECTION — four sub-tabs over the shared card
// =============================================================

class _TravelSection extends StatelessWidget {
  const _TravelSection({
    required this.data,
    required this.index,
    required this.onIndexChanged,
  });

  final BookingsController data;
  final int index;
  final ValueChanged<int> onIndexChanged;

  @override
  Widget build(BuildContext context) {
    final active = _travelTabs[index];

    return Column(
      children: [
        // The web uses a left rail here; on a phone that width is better spent
        // on the cards, so the same four choices run as a scrolling chip row.
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              0,
            ),
            itemCount: _travelTabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: (context, i) {
              final tab = _travelTabs[i];
              final selected = i == index;
              final count = data.slice(tab.source).count;

              return Pressable(
                onTap: () => onIndexChanged(i),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.blush,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tab.icon,
                        size: 15,
                        color: selected
                            ? AppColors.textOnPrimary
                            : AppColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        count == null ? tab.label : '${tab.label} ($count)',
                        style: AppText.caption.copyWith(
                          color: selected
                              ? AppColors.textOnPrimary
                              : AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: switch (active.source) {
            BookingSource.hotels => _HotelPanel(data: data),
            BookingSource.flights => _FlightPanel(data: data),
            BookingSource.cabs => _CabPanel(data: data),
            _ => _InsurancePanel(data: data),
          },
        ),
      ],
    );
  }
}

// =============================================================
// PANEL CHROME — status pills, and the shimmer → error → empty → list body
// =============================================================

/// One panel's frame: the status filter row, then whatever state the list is
/// in. Every panel is this widget plus a card builder.
class _Panel extends StatefulWidget {
  const _Panel({
    required this.data,
    required this.source,
    required this.filterSet,
    required this.statusOf,
    required this.cardBuilder,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final BookingsController data;
  final BookingSource source;
  final FilterSet filterSet;
  final BookingStatus Function(dynamic) statusOf;
  final Widget Function(dynamic row, BookingStatus status) cardBuilder;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final slice = widget.data.slice(widget.source);
    Future<void> retry() => widget.data.load(widget.source);

    if (slice.loading) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Skeletons.listCards(count: 3, height: 220),
      );
    }

    if (slice.error != null) {
      return ErrorState(error: slice.error, onRetry: retry);
    }

    final rows = slice.rows;
    final filters = buildStatusFilters(
      widget.filterSet,
      rows,
      (row) => widget.statusOf(row).key,
    );
    final visible = _filter == 'all'
        ? rows
        : rows.where((r) => widget.statusOf(r).key == _filter).toList();

    return Column(
      children: [
        if (rows.isNotEmpty)
          _StatusPills(
            filters: filters,
            active: _filter,
            onChanged: (key) => setState(() => _filter = key),
          ),
        Expanded(
          child: visible.isEmpty
              ? RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: retry,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.06,
                      ),
                      EmptyState(
                        icon: widget.emptyIcon,
                        title: rows.isEmpty
                            ? widget.emptyTitle
                            : 'Nothing to show',
                        message: rows.isEmpty
                            ? widget.emptyMessage
                            : 'No ${_filter.toLowerCase()} bookings at the moment.',
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: retry,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.xxxl,
                    ),
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final row = visible[index];
                      return FadeSlideIn(
                        delay: AppMotion.staggerFor(index),
                        child: widget.cardBuilder(row, widget.statusOf(row)),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

/// Horizontal status filter row. Pills stay put at zero so the row does not
/// reflow as data loads.
class _StatusPills extends StatelessWidget {
  const _StatusPills({
    required this.filters,
    required this.active,
    required this.onChanged,
  });

  final List<StatusFilter> filters;
  final String active;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          0,
        ),
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final selected = filter.key == active;

          return Pressable(
            onTap: () => onChanged(filter.key),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.divider,
                ),
              ),
              child: Text(
                '${filter.label} (${filter.count})',
                style: AppText.caption.copyWith(
                  color: selected
                      ? AppColors.textOnPrimary
                      : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// =============================================================
// TRAVEL CARD — one shell for hotels, flights, cabs and insurance
// =============================================================

/// The travel equivalent of [BookingCard]: type chip and status pill on top,
/// title, detail rows, price. Only `rows` differs per booking type, which is
/// what lets the four travel lists scan as one.
class _TravelCard extends StatelessWidget {
  const _TravelCard({
    required this.typeIcon,
    required this.typeLabel,
    required this.status,
    required this.title,
    this.subtitle,
    this.rows = const [],
    this.price,
    this.actions,
  });

  /// Buttons under the price (cabs: View Details and Invoice, as the web's
  /// `CabPanel` has them). Null keeps the card as it was.
  final Widget? actions;

  final IconData typeIcon;
  final String typeLabel;
  final BookingStatus status;
  final String title;
  final String? subtitle;
  final List<({String label, String value})> rows;
  final String? price;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(typeIcon, size: 14, color: AppColors.primary),
              const SizedBox(width: AppSpacing.xs),
              Text(
                typeLabel.toUpperCase(),
                style: AppText.caption.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              _StatusPill(status: status),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            style: AppText.cardTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              subtitle!,
              style: AppText.bodySm.copyWith(color: AppColors.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (rows.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1, color: AppColors.divider),
            const SizedBox(height: AppSpacing.sm),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 92,
                      child: Text(
                        row.label,
                        style: AppText.caption.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        row.value,
                        style: AppText.bodySm.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (price != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              price!,
              style: AppText.sectionTitle.copyWith(color: AppColors.primary),
            ),
          ],
          if (actions != null) ...[
            const SizedBox(height: AppSpacing.sm),
            actions!,
          ],
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final color = status.tone.color;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.tone.icon, size: 12, color: color),
          const SizedBox(width: AppSpacing.xs),
          Text(
            status.label,
            style: AppText.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================
// FORMAT HELPERS — ported from the web's panels/format.js
// =============================================================

/// `₹1,24,600.00` — falls back to a dash rather than printing `₹NaN`.
String _money(Object? value, [Object? currency]) {
  final amount = double.tryParse(value?.toString() ?? '');
  if (amount == null) return '—';
  final code = currency?.toString().isNotEmpty == true
      ? currency.toString()
      : 'INR';
  try {
    return NumberFormat.simpleCurrency(
      locale: 'en_IN',
      name: code,
    ).format(amount);
  } catch (_) {
    return '₹ ${NumberFormat('#,##,##0.00', 'en_IN').format(amount)}';
  }
}

/// "$50,000 · Worldwide", as the web's InsurancePanel joins them.
String _insuranceCover(Object? cover, Object? region) {
  final parts = [cover, region]
      .map((v) => v?.toString().trim() ?? '')
      .where((v) => v.isNotEmpty && v != 'null')
      .toList();
  return parts.isEmpty ? '—' : parts.join(' · ');
}

/// "2 travellers" / "1 traveller", or a dash.
String _travellerCount(Object? value) {
  final n = int.tryParse(value?.toString() ?? '') ?? 0;
  if (n <= 0) return '—';
  return '$n traveller${n > 1 ? 's' : ''}';
}

String _day(Object? value) {
  final raw = value?.toString();
  if (raw == null || raw.isEmpty) return '—';
  final parsed = DateTime.tryParse(raw);
  // return parsed == null ? raw : DateFormat('d MMM yyyy').format(parsed);
  // Server stamps end in "Z" (UTC); show them in the phone's time zone like
  // the web's formatDate. Plain "2026-12-20" dates are already local.
  return parsed == null
      ? raw
      : DateFormat('d MMM yyyy').format(parsed.toLocal());
}

String _dayTime(Object? value) {
  final raw = value?.toString();
  if (raw == null || raw.isEmpty) return '—';
  final parsed = DateTime.tryParse(raw);
  // return parsed == null ? raw : DateFormat('d MMM yyyy, h:mm a').format(parsed);
  return parsed == null
      ? raw
      : DateFormat('d MMM yyyy, h:mm a').format(parsed.toLocal());
}

/// Whole nights between two dates, or null when either is unusable.
int? _nightsBetween(Object? from, Object? to) {
  final start = DateTime.tryParse(from?.toString() ?? '');
  final end = DateTime.tryParse(to?.toString() ?? '');
  if (start == null || end == null) return null;
  final nights = end.difference(start).inDays;
  return nights > 0 ? nights : null;
}

String _text(Object? value, [String fallback = '—']) {
  final raw = value?.toString().trim();
  return raw == null || raw.isEmpty ? fallback : raw;
}

// =============================================================
// PANELS
// =============================================================

class _WeddingServicesPanel extends StatelessWidget {
  const _WeddingServicesPanel({required this.data});

  final BookingsController data;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      data: data,
      source: BookingSource.quotations,
      filterSet: FilterSet.quotation,
      statusOf: (row) => normalizeStatus(row['status'], StatusSource.quotation),
      emptyIcon: Icons.event_note_outlined,
      emptyTitle: 'No service bookings found',
      emptyMessage:
          "You haven't requested pricing from any vendor yet. Browse vendors "
          'to send your first request.',
      // The old card read vendor.cover_photo / category / address / rating,
      // none of which the quotations API sends, so every card had a broken
      // image, "Service", "No address provided", "₹N/A" and a "Service Booked"
      // banner whatever the status. Replaced by _ServiceCard, which follows
      // the web's WeddingServicesPanel.
      // cardBuilder: (row, status) => BookingCard(
      //   imageUrl:
      //       row['vendor']?['cover_photo'] ??
      //       '${ApiConfig.baseUrl}/images/no-image.jpg',
      //   vendorName: row['vendor']?['businessName'] ?? 'Vendor',
      //   serviceName: row['vendor']?['category'] ?? 'Service',
      //   price: '${row['quote']?['price'] ?? 'N/A'}',
      //   bookingDate: row['eventDate'] ?? '',
      //   address: row['vendor']?['address'] ?? 'No address provided',
      //   rating:
      //       double.tryParse(row['vendor']?['rating'].toString() ?? '0') ?? 0,
      //   reviewCount: row['vendor']?['reviewCount'] ?? 0,
      // ),
      cardBuilder: (row, status) =>
          _ServiceCard(row: row, status: status, data: data),
    );
  }
}

/// One vendor quotation request, as the web's WeddingServicesPanel draws it:
/// type chip and status pill, the vendor's profile image beside its name and
/// city, event date and quote, then Show More / Accept & Confirm / Cancel.
class _ServiceCard extends StatefulWidget {
  const _ServiceCard({
    required this.row,
    required this.status,
    required this.data,
  });

  final dynamic row;
  final BookingStatus status;
  final BookingsController data;

  @override
  State<_ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends State<_ServiceCard> {
  bool _open = false;
  bool _cancelling = false;
  bool _accepting = false;

  /// Bumped after any change to the quotation, so the price and payment boxes
  /// mount afresh and reload — what the web gets for free when `onRetry`
  /// swaps its panel for a spinner and back.
  int _dealVersion = 0;

  /// The web's `onChanged={onRetry}`: refetch the quotation list (quietly, so
  /// this card stays open), then reload both boxes.
  Future<void> _onDealChanged() async {
    await widget.data.refresh(BookingSource.quotations);
    if (mounted) setState(() => _dealVersion++);
  }

  Map get _row => widget.row is Map ? widget.row as Map : const {};
  Map get _vendor => _row['vendor'] is Map ? _row['vendor'] as Map : const {};
  Map get _quote => _row['quote'] is Map ? _row['quote'] as Map : const {};

  Object get _requestId => _row['requestId'] ?? _row['id'];

  /// The web treats a missing, zero or empty price as no quote yet.
  Object? get _price {
    final price = _quote['price'];
    if (price == null || price == 0 || price.toString().trim().isEmpty) {
      return null;
    }
    return price;
  }

  String get _rawStatus => (_row['status'] ?? '').toString().toLowerCase();

  bool get _canAccept =>
      _price != null &&
      !const [
        'accepted',
        'cancelled',
        'declined',
        'paid',
        'booked',
      ].contains(_rawStatus);

  void _setStatus(String status) {
    widget.data.update(
      BookingSource.quotations,
      (rows) => [
        for (final item in rows)
          if (item is Map && (item['requestId'] ?? item['id']) == _requestId)
            {...item, 'status': status}
          else
            item,
      ],
    );
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String yes,
    required String no,
    bool danger = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(no),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
              foregroundColor: danger ? AppColors.error : AppColors.primary,
            ),
            child: Text(yes),
          ),
        ],
      ),
    );
    return result == true;
  }

  String _errorText(Object error, String fallback) {
    final text = error.toString().replaceFirst('Exception: ', '').trim();
    return text.isEmpty ||
            text.startsWith('TimeoutException') ||
            text.startsWith('ClientException') ||
            text.startsWith('SocketException')
        ? fallback
        : text;
  }

  Future<void> _cancel() async {
    final ok = await _confirm(
      title: 'Cancel Quotation?',
      message:
          'Are you sure you want to cancel this quotation request? This '
          'action cannot be undone.',
      yes: 'Yes, cancel it',
      no: 'No, keep it',
      danger: true,
    );
    if (!ok || !mounted) return;

    setState(() => _cancelling = true);
    try {
      await BookingsApi.cancelQuotation(_requestId);
      _setStatus('cancelled');
      if (mounted) setState(() => _dealVersion++);
      if (mounted) {
        AppSnackbar.success(
          context,
          'Your quotation request has been cancelled.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          context,
          _errorText(e, 'Failed to cancel quotation. Please try again.'),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _accept() async {
    final amount = num.tryParse(_price.toString());
    final ok = await _confirm(
      title: 'Confirm this booking?',
      message: amount != null
          ? 'You are accepting ₹${NumberFormat('#,##,##0', 'en_IN').format(amount.round())} '
                'with this vendor.'
          : "You are accepting this vendor's quotation.",
      yes: 'Yes, confirm',
      no: 'Not yet',
    );
    if (!ok || !mounted) return;

    setState(() => _accepting = true);
    try {
      final message = await BookingsApi.acceptQuotation(_requestId);
      _setStatus('accepted');
      // Accepting is what releases the vendor's payment details; on the web
      // the payment box keeps its "confirm first" note until a reload.
      if (mounted) setState(() => _dealVersion++);
      if (mounted) {
        AppSnackbar.success(
          context,
          message ??
              'The vendor has been told. They will be in touch about payment.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          context,
          _errorText(
            e,
            'Something went wrong confirming this booking. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = [_vendor['city'], _vendor['state']]
        .map((v) => v?.toString().trim() ?? '')
        .where((v) => v.isNotEmpty)
        .join(', ');
    final quoteText = _price != null ? '₹ $_price' : 'Awaiting vendor reply';
    final name = [_row['firstName'], _row['lastName']]
        .map((v) => v?.toString().trim() ?? '')
        .where((v) => v.isNotEmpty)
        .join(' ');

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.storefront_rounded,
                size: 14,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'VENDOR',
                style: AppText.caption.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              _StatusPill(status: widget.status),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              NetworkImageWidget(
                url: _vendor['profileImage']?.toString(),
                width: 56,
                height: 56,
                radius: AppRadii.md,
                memCacheWidth: 168,
                errorIcon: Icons.storefront_outlined,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _text(_vendor['businessName'], 'Unknown Vendor'),
                      style: AppText.cardTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 13,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            location.isEmpty ? 'Unknown' : location,
                            style: AppText.bodySm.copyWith(
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _LabelRow(label: 'Event date', value: _text(_row['eventDate'])),
          _LabelRow(label: 'Quote', value: quoteText),
          if (_open) ...[
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1, color: AppColors.divider),
            const SizedBox(height: AppSpacing.md),
            Text('Booking Details', style: AppText.bodyStrong),
            const SizedBox(height: AppSpacing.xs),
            _InfoRow(
              icon: Icons.person_outline_rounded,
              text: name.isEmpty ? '—' : name,
            ),
            const SizedBox(height: AppSpacing.xs),
            _InfoRow(
              icon: Icons.mail_outline_rounded,
              text: _text(_row['email']),
            ),
            const SizedBox(height: AppSpacing.xs),
            _InfoRow(icon: Icons.phone_outlined, text: _text(_row['phone'])),
            const SizedBox(height: AppSpacing.xs),
            _InfoRow(
              icon: Icons.calendar_today_rounded,
              text: _text(_row['eventDate']),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Quotation Details', style: AppText.bodyStrong),
            const SizedBox(height: AppSpacing.xs),
            _LabelRow(
              label: 'Quote Price',
              value: _price != null ? '₹ $_price' : 'Not provided',
            ),
            _LabelRow(
              label: 'Valid Till',
              value: _text(_quote['validTill'], 'N/A'),
            ),
            if (_text(_quote['message'], '').isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.blush,
                  borderRadius: AppRadii.rMd,
                ),
                child: Text(
                  _text(_quote['message'], ''),
                  style: AppText.bodySm,
                ),
              ),
            ],
            // As the web's WeddingServicesPanel: both boxes sit in the
            // expanded card whatever the status; each decides inside what it
            // can offer (the payment box shows the server's "confirm the
            // quotation first" note until it is accepted).
            const SizedBox(height: AppSpacing.md),
            PriceNegotiationBox(
              key: ValueKey('negotiation-$_requestId-$_dealVersion'),
              requestId: _requestId,
              quotePrice: _price,
              status: _row['status'],
              onChanged: _onDealChanged,
            ),
            const SizedBox(height: AppSpacing.md),
            DealPaymentBox(
              key: ValueKey('payment-$_requestId-$_dealVersion'),
              requestId: _requestId,
              onChanged: _onDealChanged,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: PremiumButton.outlined(
                  label: _open ? 'Show Less' : 'Show More',
                  icon: _open
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: PremiumButtonSize.small,
                  onPressed: () => setState(() => _open = !_open),
                ),
              ),
              if (_canAccept) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: PremiumButton(
                    label: _accepting ? 'Confirming…' : 'Accept',
                    icon: Icons.check_rounded,
                    size: PremiumButtonSize.small,
                    onPressed: _accepting ? null : _accept,
                  ),
                ),
              ],
              if (widget.status.key != 'cancelled') ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: PremiumButton(
                    label: _cancelling ? 'Cancelling…' : 'Cancel',
                    icon: Icons.block_rounded,
                    variant: PremiumButtonVariant.danger,
                    size: PremiumButtonSize.small,
                    onPressed: _cancelling ? null : _cancel,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// "Label   value" line used on the service card.
class _LabelRow extends StatelessWidget {
  const _LabelRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: AppText.caption.copyWith(color: AppColors.textTertiary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppText.bodySm.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _HotelPanel extends StatelessWidget {
  const _HotelPanel({required this.data});

  final BookingsController data;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      data: data,
      source: BookingSource.hotels,
      filterSet: FilterSet.travel,
      statusOf: (row) => normalizeStatus(row['status'], StatusSource.hotel),
      emptyIcon: Icons.hotel_outlined,
      emptyTitle: 'No hotel bookings found',
      emptyMessage: "You haven't booked a hotel through HappyWedz yet.",
      cardBuilder: (row, status) {
        final nights = _nightsBetween(row['checkIn'], row['checkOut']);
        return _TravelCard(
          typeIcon: Icons.hotel_rounded,
          typeLabel: 'Hotel',
          status: status,
          title: _text(row['hotelName'], 'Booked Hotel'),
          subtitle: 'Booking ID ${_text(row['bookingId'])}',
          rows: [
            (
              label: 'Stay',
              value:
                  '${_day(row['checkIn'])} – ${_day(row['checkOut'])}'
                  '${nights == null ? '' : ' · $nights night${nights > 1 ? 's' : ''}'}',
            ),
            (label: 'Payment', value: _text(row['paymentStatus'], 'PENDING')),
            (label: 'Booked', value: _day(row['createdAt'])),
          ],
          price: _money(row['amount'], row['currency']),
          // The web's HotelPanel: "Confirm & Pay" on a held room, otherwise
          // "View Details"; "Voucher" once confirmed.
          actions: _TravelActions(
            openLabel: status.key == 'hold' ? 'Confirm & Pay' : 'View Details',
            openPage: (api) => HotelBookingDetailPage(
              api: api,
              booking: TravelBooking.fromHotelRow(row),
            ),
            canOpen: _text(row['bookingId'], '').isNotEmpty,
            downloadLabel: status.key == 'confirmed' ? 'Voucher' : null,
            download: (api) =>
                api.downloadHotelVoucher(row['bookingId'].toString()),
            downloadError: 'Could not download that voucher. Please try again.',
          ),
        );
      },
    );
  }
}

class _FlightPanel extends StatelessWidget {
  const _FlightPanel({required this.data});

  final BookingsController data;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      data: data,
      source: BookingSource.flights,
      filterSet: FilterSet.travel,
      statusOf: (row) =>
          normalizeStatus(row['booking_status'], StatusSource.flight),
      emptyIcon: Icons.flight_outlined,
      emptyTitle: 'No flight bookings found',
      emptyMessage: "You haven't booked a flight through HappyWedz yet.",
      cardBuilder: (row, status) {
        final from = _text(row['from_iata'], '');
        final to = _text(row['to_iata'], '');
        final route = from.isEmpty || to.isEmpty
            ? 'Flight Booking'
            : '$from → $to';
        return _TravelCard(
          typeIcon: Icons.flight_rounded,
          typeLabel: 'Flight',
          status: status,
          title: route,
          subtitle: [
            _text(row['airline'], ''),
            _text(row['flight_no'], ''),
          ].where((s) => s.isNotEmpty).join(' · '),
          rows: [
            (label: 'Depart', value: _dayTime(row['departure'])),
            (label: 'Arrive', value: _dayTime(row['arrival'])),
            (label: 'PNR / Ref', value: _text(row['pnr'] ?? row['order_id'])),
            (label: 'Cabin', value: _text(row['cabin_class'])),
            (
              label: 'Booked',
              value: _day(row['booked_at'] ?? row['createdAt']),
            ),
          ],
          price: _money(row['price']),
          // The web's FlightPanel: "Pay & Confirm" on a held fare, otherwise
          // "View Details"; "Invoice" when a Razorpay order exists.
          actions: _TravelActions(
            openLabel: status.key == 'hold' ? 'Pay & Confirm' : 'View Details',
            openPage: (api) => FlightBookingDetailPage(
              api: api,
              booking: TravelBooking.fromFlightRow(row),
            ),
            canOpen: _text(row['order_id'], '').isNotEmpty,
            downloadLabel: _text(row['razorpay_order_id'], '').isNotEmpty
                ? 'Invoice'
                : null,
            download: (api) => api.downloadFlightInvoice(
              row['razorpay_order_id'].toString(),
              invoiceNumber: _text(row['order_id'], ''),
            ),
            downloadError: 'Could not download that invoice. Please try again.',
          ),
        );
      },
    );
  }
}

class _CabPanel extends StatelessWidget {
  const _CabPanel({required this.data});

  final BookingsController data;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      data: data,
      source: BookingSource.cabs,
      filterSet: FilterSet.travel,
      statusOf: (row) =>
          normalizeStatus(row['bookingStatus'], StatusSource.cab),
      emptyIcon: Icons.local_taxi_outlined,
      emptyTitle: 'No cab bookings found',
      emptyMessage: "You haven't booked a cab through HappyWedz yet.",
      cardBuilder: (row, status) => _TravelCard(
        typeIcon: Icons.local_taxi_rounded,
        typeLabel: 'Cab',
        status: status,
        title: _text(row['route'], 'Cab Booking #${_text(row['id'], '')}'),
        subtitle: row['tripjackBookingId'] == null
            ? null
            : 'Ref ${row['tripjackBookingId']}',
        rows: [
          (label: 'From', value: _text(row['pickupLocation'])),
          (label: 'To', value: _text(row['dropoffLocation'])),
          (label: 'Pickup', value: _dayTime(row['pickupAt'])),
          (label: 'Passenger', value: _text(row['passengerName'])),
          (label: 'Booked', value: _day(row['createdAt'])),
        ],
        price: _money(row['amount'], row['currency']),
        actions: _CabActions(row: row),
      ),
    );
  }
}

class _InsurancePanel extends StatelessWidget {
  const _InsurancePanel({required this.data});

  final BookingsController data;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      data: data,
      source: BookingSource.insurance,
      filterSet: FilterSet.travel,
      statusOf: (row) =>
          normalizeStatus(row['booking_status'], StatusSource.insurance),
      emptyIcon: Icons.shield_outlined,
      emptyTitle: 'No insurance bookings found',
      emptyMessage:
          "You haven't bought travel insurance through HappyWedz yet.",
      cardBuilder: (row, status) {
        final travellers = row['traveller_count'];
        return _TravelCard(
          typeIcon: Icons.shield_rounded,
          typeLabel: 'Insurance',
          status: status,
          title: _text(row['plan_label'], 'Insurance Plan'),
          // subtitle: _text(row['insurer'], ''),
          // The raw insurer code ("ABHI"); the web shows its name.
          subtitle: insurerLabelFor(_text(row['insurer'], '')),
          rows: [
            // (label: 'Cover', value: _money(row['coverage_amount'])),
            // (label: 'Region', value: _text(row['region_name'])),
            // coverage_amount is the plan's text label (e.g. "$50,000"), not a
            // number, so _money() always gave "—". The web's InsurancePanel
            // prints it as text, joined with the region.
            (
              label: 'Cover',
              value: _insuranceCover(row['coverage_amount'], row['region_name']),
            ),
            (
              label: 'Valid',
              value: '${_day(row['start_date'])} – ${_day(row['end_date'])}',
            ),
            // (
            //   label: 'Travellers',
            //   value: travellers == null ? '—' : '$travellers',
            // ),
            (label: 'Travellers', value: _travellerCount(travellers)),
            (label: 'Policy', value: _text(row['tripjack_booking_id'])),
          ],
          price: _money(row['amount'], row['currency']),
          // The web's InsurancePanel: "View Policy" (disabled with no policy
          // id), and "Policy PDF" once the policy is issued.
          actions: _TravelActions(
            openLabel: 'View Policy',
            openPage: (api) => InsuranceBookingDetailPage(
              api: api,
              bookingId: row['tripjack_booking_id'].toString(),
            ),
            canOpen: _text(row['tripjack_booking_id'], '').isNotEmpty,
            downloadLabel:
                status.key == 'confirmed' &&
                    _text(row['tripjack_booking_id'], '').isNotEmpty
                ? 'Policy PDF'
                : null,
            download: (api) => api.downloadInsurancePolicy(
              row['tripjack_booking_id'].toString(),
            ),
            downloadError: 'Could not download that policy. Please try again.',
          ),
        );
      },
    );
  }
}

class _ShopPanel extends StatelessWidget {
  const _ShopPanel({required this.data});

  final BookingsController data;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      data: data,
      source: BookingSource.orders,
      filterSet: FilterSet.shop,
      statusOf: (row) => normalizeStatus(row['status'], StatusSource.shop),
      emptyIcon: Icons.shopping_bag_outlined,
      emptyTitle: 'No shop orders found',
      emptyMessage:
          "You haven't ordered anything from the HappyWedz store yet.",
      cardBuilder: (row, status) => _ShopOrderCard(order: row),
    );
  }
}

// =============================================================
// SHOP ORDER STATUS
// =============================================================

/// The store's `Order.status` enum is exactly Pending / Processing /
/// Delivered / Cancel (not "Cancelled") — the other spellings are matched
/// too so a later widening of that enum still lands somewhere sensible.
class _ShopStatus {
  const _ShopStatus(this.label, this.color);
  final String label;
  final Color color;
}

_ShopStatus _shopStatusFor(dynamic raw) {
  final value = raw?.toString().trim().toUpperCase() ?? '';
  switch (value) {
    case 'PENDING':
      return const _ShopStatus('Pending', AppColors.warning);
    case 'PROCESSING':
      return const _ShopStatus('Processing', AppColors.info);
    case 'DELIVERED':
      return const _ShopStatus('Delivered', AppColors.success);
    case 'CANCEL':
    case 'CANCELLED':
    case 'CANCELED':
      return const _ShopStatus('Cancelled', AppColors.error);
    default:
      return _ShopStatus(
        value.isEmpty ? 'Unknown' : value,
        AppColors.textTertiary,
      );
  }
}

// =============================================================
// SHOP ORDER CARD
// =============================================================

class _ShopOrderCard extends StatefulWidget {
  const _ShopOrderCard({required this.order});

  final dynamic order;

  @override
  State<_ShopOrderCard> createState() => _ShopOrderCardState();
}

class _ShopOrderCardState extends State<_ShopOrderCard> {
  static const String _storeUrl = 'https://store.happywedz.com';

  bool _expanded = false;

  String get _formattedPlacedAt {
    final placedAt = widget.order["placedAt"]?.toString();
    if (placedAt == null || placedAt.isEmpty) return 'Date not set';
    try {
      // return DateFormat('EEE, d MMM yyyy').format(DateTime.parse(placedAt));
      return DateFormat('EEE, d MMM yyyy')
          .format(DateTime.parse(placedAt).toLocal());
    } catch (_) {
      return placedAt;
    }
  }

  /// "Rose Gold Garland +2 more" — names the thing the person actually
  /// recognises, then says how much else is in the box.
  String _itemSummary(List<dynamic> items) {
    if (items.isEmpty) return 'No items';
    final first = items.first;
    final rest = items.length - 1;
    final title = first["title"]?.toString() ?? 'Item';
    return rest > 0 ? '$title +$rest more' : title;
  }

  Future<void> _openStore() async {
    final uri = Uri.parse(_storeUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Could not open store: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final items = (order["items"] as List<dynamic>?) ?? [];
    final itemCount = order["itemCount"] ?? items.length;
    final status = _shopStatusFor(order["status"]);
    final discount = num.tryParse('${order["discount"] ?? 0}') ?? 0;
    final firstImage = items.isNotEmpty
        ? items.first["image"]?.toString()
        : null;

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: AppRadii.rSm,
                child: firstImage != null && firstImage.isNotEmpty
                    ? NetworkImageWidget(url: firstImage, height: 64, width: 64)
                    : Container(
                        height: 64,
                        width: 64,
                        color: AppColors.pinkSurface,
                        child: const Icon(
                          Icons.shopping_bag_outlined,
                          color: AppColors.primary,
                        ),
                      ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order["invoice"] != null
                          ? 'Order #${order["invoice"]}'
                          : 'Shop Order',
                      style: AppText.sectionTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      _itemSummary(items),
                      style: AppText.cardSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: status.color.withValues(alpha: 0.12),
                  borderRadius: AppRadii.rPill,
                  border: Border.all(
                    color: status.color.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  status.label,
                  style: AppText.caption.copyWith(
                    color: status.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _InfoRow(
            icon: Icons.inventory_2_outlined,
            text: '$itemCount item${itemCount == 1 ? "" : "s"}',
          ),
          const SizedBox(height: AppSpacing.sm),
          _InfoRow(
            icon: Icons.payments_outlined,
            text: order["paymentMethod"]?.toString() ?? '—',
          ),
          const SizedBox(height: AppSpacing.sm),
          _InfoRow(
            icon: Icons.local_shipping_outlined,
            text: order["shipTo"]?.toString() ?? '—',
          ),
          const SizedBox(height: AppSpacing.sm),
          _InfoRow(
            icon: Icons.calendar_today_rounded,
            text: _formattedPlacedAt,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.pinkSurface,
                  borderRadius: AppRadii.rSm,
                ),
                child: Text('₹${order["total"] ?? "—"}', style: AppText.price),
              ),
              if (discount > 0) ...[
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '₹$discount off',
                  style: AppText.caption.copyWith(color: AppColors.successDark),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              if (items.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                  ),
                  label: Text(_expanded ? 'Hide Items' : 'View Items'),
                ),
              const Spacer(),
              TextButton.icon(
                onPressed: _openStore,
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Visit Store'),
              ),
            ],
          ),
          if (_expanded)
            Column(
              children: items.map((item) {
                final title = item["title"]?.toString() ?? 'Item';
                final quantity = item["quantity"] ?? 1;
                final price = item["price"] ?? 0;
                final lineTotal = item["lineTotal"] ?? 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$title  ·  $quantity × ₹$price',
                          style: AppText.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text('₹$lineTotal', style: AppText.bodyStrong),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

// =============================================================
// BOOKING CARD
// =============================================================

class BookingCard extends StatelessWidget {
  final String imageUrl;
  final String vendorName;
  final String serviceName;

  /// Bare amount — the ₹ symbol is added at render time.
  final String price;
  final String bookingDate;
  final String address;
  final double rating;
  final int reviewCount;

  const BookingCard({
    super.key,
    required this.imageUrl,
    required this.vendorName,
    required this.serviceName,
    required this.price,
    required this.bookingDate,
    required this.address,
    required this.rating,
    required this.reviewCount,
  });

  /// Formats the ISO event date for display, falling back to the raw string.
  String get _formattedDate {
    if (bookingDate.isEmpty) return 'Date not set';
    try {
      return DateFormat('EEE, d MMM yyyy').format(DateTime.parse(bookingDate));
    } catch (_) {
      return bookingDate;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Image with rating overlay
          Stack(
            children: [
              NetworkImageWidget(
                url: imageUrl,
                height: 190,
                width: double.infinity,
                memCacheWidth: 900,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.lg),
                ),
                scrim: true,
              ),
              if (rating > 0)
                Positioned(
                  right: AppSpacing.md,
                  top: AppSpacing.md,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: AppRadii.rPill,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Text(
                          '${rating.toStringAsFixed(1)} ($reviewCount)',
                          style: AppText.caption.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),

          // Details
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  serviceName,
                  style: AppText.sectionTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  vendorName,
                  style: AppText.cardSubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),

                const SizedBox(height: AppSpacing.md),

                // Price chip
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.pinkSurface,
                    borderRadius: AppRadii.rSm,
                  ),
                  child: Text('₹$price', style: AppText.price),
                ),

                const SizedBox(height: AppSpacing.md),

                _InfoRow(
                  icon: Icons.calendar_today_rounded,
                  text: _formattedDate,
                ),
                const SizedBox(height: AppSpacing.sm),
                _InfoRow(icon: Icons.location_on_rounded, text: address),

                const SizedBox(height: AppSpacing.lg),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.12),
                    borderRadius: AppRadii.rMd,
                    border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: AppColors.successDark,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        'Service Booked',
                        style: AppText.button.copyWith(
                          color: AppColors.successDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textTertiary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: AppText.body)),
      ],
    );
  }
}

/// The web's cab card actions: View Details (by the invoice row's `id`) and
/// the Invoice PDF (by its Razorpay `orderId`), each shown only when that id
/// is present.
/// Buttons under a hotel / flight / insurance card, as the web's panels have
/// them: one that opens the booking (the app's own detail page) and an
/// optional document download (voucher, invoice, policy PDF).
class _TravelActions extends StatefulWidget {
  const _TravelActions({
    required this.openLabel,
    required this.openPage,
    required this.canOpen,
    required this.download,
    required this.downloadError,
    this.downloadLabel,
  });

  final String openLabel;
  final Widget Function(HoneymoonApi api) openPage;

  /// False when the row has no id to open — the button shows disabled.
  final bool canOpen;

  /// Null hides the download button.
  final String? downloadLabel;
  final Future<String> Function(HoneymoonApi api) download;
  final String downloadError;

  @override
  State<_TravelActions> createState() => _TravelActionsState();
}

class _TravelActionsState extends State<_TravelActions> {
  bool _downloading = false;

  Future<void> _open() async {
    final api = HoneymoonApi();
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => widget.openPage(api)),
      );
    } finally {
      api.dispose();
    }
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    final api = HoneymoonApi();
    try {
      final path = await widget.download(api);
      await OpenFilex.open(path);
    } catch (_) {
      if (mounted) AppSnackbar.error(context, widget.downloadError);
    } finally {
      api.dispose();
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      children: [
        PremiumButton.text(
          label: widget.openLabel,
          icon: Icons.visibility_outlined,
          size: PremiumButtonSize.small,
          onPressed: widget.canOpen ? _open : null,
        ),
        if (widget.downloadLabel != null)
          PremiumButton.text(
            label: _downloading ? 'Downloading…' : widget.downloadLabel!,
            icon: Icons.download_rounded,
            size: PremiumButtonSize.small,
            onPressed: _downloading ? null : _download,
          ),
      ],
    );
  }
}

class _CabActions extends StatefulWidget {
  const _CabActions({required this.row});

  final Map<String, dynamic> row;

  @override
  State<_CabActions> createState() => _CabActionsState();
}

class _CabActionsState extends State<_CabActions> {
  bool _downloading = false;

  String get _invoiceId => widget.row['id']?.toString() ?? '';
  String get _orderId => widget.row['razorpayOrderId']?.toString() ?? '';

  Future<void> _downloadInvoice() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    final api = HoneymoonApi();
    try {
      final path = await api.downloadCabInvoice(
        _orderId,
        invoiceNumber: _invoiceId,
      );
      await OpenFilex.open(path);
    } catch (_) {
      if (mounted) AppSnackbar.error(context, 'Failed to download invoice');
    } finally {
      api.dispose();
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      children: [
        if (_invoiceId.isNotEmpty)
          PremiumButton.text(
            label: 'View Details',
            size: PremiumButtonSize.small,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CabBookingDetailPage(
                  invoiceId: _invoiceId,
                  orderId: _orderId,
                ),
              ),
            ),
          ),
        if (_orderId.isNotEmpty)
          PremiumButton.text(
            label: _downloading ? 'Downloading…' : 'Invoice',
            size: PremiumButtonSize.small,
            onPressed: _downloading ? null : _downloadInvoice,
          ),
      ],
    );
  }
}
