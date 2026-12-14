/// Models and helpers for the e-invite catalogue, payment, sharing, RSVPs and
/// video render — ported from the website's `einviteApi.js`,
/// `einviteDesign.js` and `share/shareUtils.js` (backend/src snapshot,
/// 2026-12).
///
/// Every response shape here was read from the web code that consumes it.
/// The catalogue (`GET einvites/cards?…`) was also checked against the live
/// API; the owner-only endpoints (share links, sends, RSVPs, render,
/// checkout) cannot be exercised with GET on a card the test account owns,
/// so their shapes are the web's reading of them, field for field.
library;

import '../../core/config/api_config.dart';
import 'einvite_design.dart';

// -----------------------------------------------------------------------------
// Catalogue constants (einviteDesign.js / EinviteCatalog.jsx)
// -----------------------------------------------------------------------------

/// A filter or sort choice: the API value and what the customer reads.
class EinviteOption {
  const EinviteOption(this.value, this.label);

  final String value;
  final String label;
}

/// `CARD_TYPES` — value, tab label, page title.
class EinviteCardType {
  const EinviteCardType(this.value, this.label, this.title);

  final String value;
  final String label;
  final String title;
}

const List<EinviteCardType> kEinviteCardTypes = [
  EinviteCardType('wedding_einvite', 'Wedding Cards', 'Wedding Cards'),
  EinviteCardType(
    'save_the_date',
    'Save the Date Cards',
    'Save the Date Cards',
  ),
  EinviteCardType('video', 'Video Cards', 'Video Invitations'),
];

EinviteCardType einviteCardType(String? value) => kEinviteCardTypes.firstWhere(
  (t) => t.value == value,
  orElse: () => kEinviteCardTypes.first,
);

const List<String> kEinviteCultures = [
  'Hindu',
  'Muslim',
  'Sikh',
  'Christian',
  'South Indian',
  'Marathi',
  'Bengali',
  'Gujarati',
];

const List<String> kEinviteThemes = [
  'Floral',
  'Royal',
  'Traditional',
  'Minimal',
  'Beach & Destination',
  'Illustrated',
  'Modern',
  'Vintage',
];

const List<EinviteOption> kEinviteSortOptions = [
  EinviteOption('popular', 'Popular'),
  EinviteOption('newest', 'Newest'),
  EinviteOption('name', 'Name (A–Z)'),
];

/// Video designs have prices, so they can also be sorted by price.
const List<EinviteOption> kEinviteVideoSortOptions = [
  ...kEinviteSortOptions,
  EinviteOption('price_asc', 'Price: Low to High'),
  EinviteOption('price_desc', 'Price: High to Low'),
];

const List<EinviteOption> kEinvitePriceOptions = [
  EinviteOption('', 'Any price'),
  EinviteOption('free', 'Free'),
  EinviteOption('under1000', 'Under ₹1,000'),
  EinviteOption('1000to2000', '₹1,000 – ₹2,000'),
  EinviteOption('over2000', 'Over ₹2,000'),
];

/// The catalogue's page size (`PAGE_SIZE`).
const int kEinvitePageSize = 24;

// -----------------------------------------------------------------------------
// Small helpers ported from the web
// -----------------------------------------------------------------------------

final RegExp _genericPageName = RegExp(
  r'^(page|card|scene)\s*\d+$',
  caseSensitive: false,
);

/// `pageTitle` — "Haldi", or "Card 2" ("Scene 2" in a video) for a page
/// never given a name.
String einvitePageTitle(EinvitePage page, int index) {
  final name = page.name.trim();
  if (name.isNotEmpty && !_genericPageName.hasMatch(name)) return name;
  return '${page.start != null ? 'Scene' : 'Card'} ${index + 1}';
}

/// `cardSetSummary` — "Haldi · Sangeet · Wedding", or '' with no event names.
String einviteCardSetSummary(List<EinvitePage> pages) {
  final names = [
    for (final p in pages)
      if (p.name.trim().isNotEmpty && !_genericPageName.hasMatch(p.name.trim()))
        p.name.trim(),
  ];
  return names.join(' · ');
}

bool isVideoCard(Map<String, dynamic>? card) => card?['cardType'] == 'video';

/// `card.video?.duration || 10`.
int einviteVideoSeconds(Map<String, dynamic>? card) {
  final video = card?['video'];
  final d = video is Map ? video['duration'] : null;
  final n = d is num ? d : num.tryParse('$d');
  return (n == null || n == 0) ? 10 : n.round();
}

/// `m:ss`, as the catalogue's video badge shows it.
String einviteDuration(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// `₹1,23,456` — `toLocaleString("en-IN")`, Indian digit grouping.
String einviteRupees(num? value) {
  final n = (value ?? 0).round();
  final negative = n < 0;
  final digits = n.abs().toString();
  String grouped;
  if (digits.length <= 3) {
    grouped = digits;
  } else {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    grouped = '${parts.join(',')},$last3';
  }
  return '${negative ? '-' : ''}₹$grouped';
}

/// `formatDate` — "12 Dec 2026", or '' for nothing usable.
String einviteFormatDate(dynamic value) {
  if (value == null) return '';
  final date = DateTime.tryParse('$value');
  if (date == null) return '';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = date.toLocal();
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}

// -----------------------------------------------------------------------------
// Links and messages (shareUtils.js)
// -----------------------------------------------------------------------------

String _apiOrigin() => ApiConfig.apiBase.replaceAll(RegExp(r'/+$'), '');

/// The card's plain link, showing every card. Served by the API as real HTML
/// with the invitation's artwork in its Open Graph tags (so WhatsApp shows a
/// preview), which then forwards to the website's guest page.
String einviteCardViewUrl(String cardId) =>
    '${_apiOrigin()}/c/${Uri.encodeComponent(cardId)}';

/// A share link or personal guest link, by token (`/i/:token`).
String einviteShareLinkUrl(String token) =>
    '${_apiOrigin()}/i/${Uri.encodeComponent(token)}';

/// `inviteMessage`, word for word.
String einviteInviteMessage({
  required String cardName,
  required String url,
  String? guestName,
}) {
  final greeting = (guestName ?? '').trim().isEmpty
      ? ''
      : 'Dear ${guestName!.trim()},\n\n';
  final name = cardName.trim().isEmpty ? 'our invitation' : cardName.trim();
  return "${greeting}You're invited! 💌\nPlease view $name and let us know "
      'if you can come:\n$url';
}

/// `whatsappNumber` — digits with country code; ten digits are taken to be
/// Indian. '' when the number is unusable.
String einviteWhatsappNumber(String? phone) {
  var digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (digits.length == 10) digits = '91$digits';
  return digits.length >= 11 && digits.length <= 15 ? digits : '';
}

/// `whatsappUrl` — `wa.me/<number>?text=…` (no number: pick a chat).
Uri einviteWhatsappUri(String message, {String? phone}) {
  final number = einviteWhatsappNumber(phone);
  return Uri.parse(
    'https://wa.me/$number?text=${Uri.encodeComponent(message)}',
  );
}

/// `emailUrl`.
Uri einviteEmailUri({
  String to = '',
  required String subject,
  required String body,
}) {
  return Uri.parse(
    'mailto:${Uri.encodeComponent(to)}'
    '?subject=${Uri.encodeComponent(subject)}'
    '&body=${Uri.encodeComponent(body)}',
  );
}

/// `pickedPageIds` — null (every card) or the chosen ids, in card order.
List<String>? einvitePickedPageIds(
  List<EinvitePage> pages,
  List<String> selected,
) {
  if (selected.length == pages.length &&
      pages.every((p) => selected.contains(p.id))) {
    return null;
  }
  return [
    for (final p in pages)
      if (selected.contains(p.id)) p.id,
  ];
}

/// `cardNames` — which cards a link shows, for its subtitle.
String einviteCardNames(List<EinvitePage> pages, List<String>? pageIds) {
  if (pageIds == null) return 'All cards';
  final names = [
    for (var i = 0; i < pages.length; i++)
      if (pageIds.contains(pages[i].id)) einvitePageTitle(pages[i], i),
  ];
  return names.isEmpty ? 'All cards' : names.join(' · ');
}

// -----------------------------------------------------------------------------
// JSON coercion
// -----------------------------------------------------------------------------

String _str(dynamic v) => v == null ? '' : '$v';

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}'.trim()) ?? 0;
}

num? _num(dynamic v) {
  if (v is num) return v;
  return num.tryParse('${v ?? ''}'.trim());
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? [
        for (final e in v)
          if (e is Map) Map<String, dynamic>.from(e),
      ]
    : const [];

List<String>? _ids(dynamic v) => v is List ? [for (final e in v) '$e'] : null;

// -----------------------------------------------------------------------------
// Pricing and payment
// -----------------------------------------------------------------------------

/// `card.pricing` — `{isPaid, price, mrp, discountPercent}` (rupees).
class EinvitePricing {
  const EinvitePricing({
    this.isPaid = false,
    this.price = 0,
    this.mrp,
    this.discountPercent = 0,
  });

  final bool isPaid;
  final num price;
  final num? mrp;
  final num discountPercent;

  bool get hasDiscount => mrp != null && mrp! > price;

  factory EinvitePricing.of(Map<String, dynamic>? card) {
    final p = _map(card?['pricing']);
    return EinvitePricing(
      isPaid: p['isPaid'] == true,
      price: _num(p['price']) ?? 0,
      mrp: _num(p['mrp']),
      discountPercent: _num(p['discountPercent']) ?? 0,
    );
  }
}

/// The web's unlock rule: a template is usable when free; a saved copy
/// unless the server marked it locked (`isUnlocked === false`).
bool einviteIsUnlocked(Map<String, dynamic>? card) {
  if (card == null) return true;
  if (card['isTemplate'] == true) return !EinvitePricing.of(card).isPaid;
  return card['isUnlocked'] != false;
}

/// `POST einvites/cards/:id/checkout` → `data: {order, razorpay}`, where
/// `razorpay` is exactly what the web hands `new window.Razorpay(...)`:
/// `{keyId, orderId, amount (paise), currency, name, description, prefill}`.
class EinviteCheckout {
  const EinviteCheckout({
    required this.orderNumber,
    required this.keyId,
    required this.orderId,
    required this.amountInPaise,
    required this.currency,
    required this.name,
    required this.description,
    required this.prefillName,
    required this.prefillEmail,
    required this.prefillContact,
    this.order = const {},
  });

  final String orderNumber;
  final String keyId;
  final String orderId;
  final int amountInPaise;
  final String currency;
  final String name;
  final String description;
  final String prefillName;
  final String prefillEmail;
  final String prefillContact;
  final Map<String, dynamic> order;

  bool get isUsable => keyId.isNotEmpty && orderId.isNotEmpty;

  factory EinviteCheckout.fromJson(Map<String, dynamic> data) {
    final order = _map(data['order']);
    final rzp = _map(data['razorpay']);
    final prefill = _map(rzp['prefill']);
    return EinviteCheckout(
      orderNumber: _str(order['orderNumber']),
      keyId: _str(rzp['keyId'] ?? rzp['key']),
      orderId: _str(rzp['orderId'] ?? rzp['order_id']),
      amountInPaise: _int(rzp['amount']),
      currency: _str(rzp['currency']).isEmpty ? 'INR' : _str(rzp['currency']),
      name: _str(rzp['name']).isEmpty ? 'HappyWedz' : _str(rzp['name']),
      description: _str(rzp['description']),
      prefillName: _str(prefill['name']),
      prefillEmail: _str(prefill['email']),
      prefillContact: _str(prefill['contact']),
      order: order,
    );
  }
}

// -----------------------------------------------------------------------------
// Catalogue page
// -----------------------------------------------------------------------------

/// `GET einvites/cards?…` — `{data, pagination: {total,…}, typeCounts}`.
/// Verified live 2026-12-12.
class EinviteCatalogPage {
  const EinviteCatalogPage({
    required this.cards,
    required this.total,
    this.typeCounts = const {},
  });

  final List<Map<String, dynamic>> cards;
  final int total;
  final Map<String, int> typeCounts;

  factory EinviteCatalogPage.fromJson(dynamic body) {
    final root = _map(body);
    final cards = _maps(root['data']);
    final pagination = _map(root['pagination']);
    final counts = _map(root['typeCounts']);
    return EinviteCatalogPage(
      cards: cards,
      total: pagination.containsKey('total')
          ? _int(pagination['total'])
          : cards.length,
      typeCounts: {for (final e in counts.entries) e.key: _int(e.value)},
    );
  }
}

// -----------------------------------------------------------------------------
// Sharing
// -----------------------------------------------------------------------------

/// A named link for a group of guests (`/cards/:id/share-links`).
class EinviteShareLink {
  const EinviteShareLink({
    required this.id,
    required this.label,
    required this.token,
    this.pageIds,
    this.isActive = true,
    this.viewCount = 0,
    this.rsvpCount = 0,
  });

  final String id;
  final String label;
  final String token;

  /// null shows every card.
  final List<String>? pageIds;
  final bool isActive;
  final int viewCount;
  final int rsvpCount;

  String get url => einviteShareLinkUrl(token);

  factory EinviteShareLink.fromJson(Map<String, dynamic> j) => EinviteShareLink(
    id: _str(j['id']),
    label: _str(j['label']),
    token: _str(j['token']),
    pageIds: _ids(j['pageIds']),
    isActive: j['isActive'] != false,
    viewCount: _int(j['viewCount']),
    rsvpCount: _int(j['rsvpCount']),
  );

  /// `{ ...item, ...updated, rsvpCount: item.rsvpCount }` — the update reply
  /// does not carry the reply count, so the old one is kept.
  EinviteShareLink mergedWith(Map<String, dynamic> updated) {
    return EinviteShareLink(
      id: updated.containsKey('id') ? _str(updated['id']) : id,
      label: updated.containsKey('label') ? _str(updated['label']) : label,
      token: updated.containsKey('token') ? _str(updated['token']) : token,
      pageIds: updated.containsKey('pageIds')
          ? _ids(updated['pageIds'])
          : pageIds,
      isActive: updated.containsKey('isActive')
          ? updated['isActive'] != false
          : isActive,
      viewCount: updated.containsKey('viewCount')
          ? _int(updated['viewCount'])
          : viewCount,
      rsvpCount: rsvpCount,
    );
  }
}

/// One guest from the couple's guest list (`GET /guestlist/user/:id`,
/// verified live) — only what sending invitations needs.
class EinviteGuest {
  const EinviteGuest({
    required this.id,
    required this.name,
    this.email = '',
    this.phone = '',
    this.group = '',
    this.status = '',
    this.eventIds = const [],
  });

  final int id;
  final String name;
  final String email;
  final String phone;
  final String group;
  final String status;
  final List<int> eventIds;

  bool get hasEmail => email.contains('@');
  bool get hasWhatsapp => einviteWhatsappNumber(phone).isNotEmpty;

  factory EinviteGuest.fromJson(Map<String, dynamic> j) => EinviteGuest(
    id: _int(j['id']),
    name: _str(j['name']),
    email: _str(j['email']),
    phone: _str(j['phone_number']),
    group: _str(j['group']).trim(),
    status: _str(j['status']),
    eventIds: j['eventIds'] is List
        ? [
            for (final e in j['eventIds'] as List)
              if (int.tryParse('$e') != null) int.parse('$e'),
          ]
        : const [],
  );
}

/// A ceremony from `GET /guestlist/events` (verified live).
class EinviteGuestEvent {
  const EinviteGuestEvent({required this.id, required this.name});

  final int id;
  final String name;

  factory EinviteGuestEvent.fromJson(Map<String, dynamic> j) =>
      EinviteGuestEvent(id: _int(j['id']), name: _str(j['name']));
}

/// One record of an invitation sent (`GET /cards/:id/sends`).
class EinviteInviteSend {
  const EinviteInviteSend({required this.guestId, this.channel = ''});

  final int guestId;
  final String channel;

  factory EinviteInviteSend.fromJson(Map<String, dynamic> j) =>
      EinviteInviteSend(
        guestId: _int(j['guestId']),
        channel: _str(j['channel']),
      );
}

/// One guest in the WhatsApp queue (`POST /cards/:id/whatsapp-batch`).
class EinviteWhatsappItem {
  const EinviteWhatsappItem({
    required this.guestId,
    required this.name,
    required this.waNumber,
    required this.waUrl,
    required this.text,
    this.lastSentAt,
    this.sendCount = 0,
  });

  final int guestId;
  final String name;
  final String waNumber;
  final String waUrl;
  final String text;
  final String? lastSentAt;
  final int sendCount;

  bool get alreadySent => (lastSentAt ?? '').isNotEmpty;

  factory EinviteWhatsappItem.fromJson(Map<String, dynamic> j) {
    final last = j['lastSentAt'];
    return EinviteWhatsappItem(
      guestId: _int(j['guestId']),
      name: _str(j['name']),
      waNumber: _str(j['waNumber']),
      waUrl: _str(j['waUrl']),
      text: _str(j['text']),
      lastSentAt: (last == null || last == false || last == '')
          ? null
          : '$last',
      sendCount: _int(j['sendCount']),
    );
  }
}

/// A guest the server could not queue, and why.
class EinviteSkippedGuest {
  const EinviteSkippedGuest({
    required this.guestId,
    required this.name,
    this.reason = '',
  });

  final int guestId;
  final String name;
  final String reason;

  factory EinviteSkippedGuest.fromJson(Map<String, dynamic> j) =>
      EinviteSkippedGuest(
        guestId: _int(j['guestId']),
        name: _str(j['name']),
        reason: _str(j['reason']),
      );
}

/// `data` of `POST /cards/:id/whatsapp-batch`: `{event, queue, skipped}`.
class EinviteWhatsappBatch {
  const EinviteWhatsappBatch({
    this.event,
    this.queue = const [],
    this.skipped = const [],
  });

  final EinviteGuestEvent? event;
  final List<EinviteWhatsappItem> queue;
  final List<EinviteSkippedGuest> skipped;

  factory EinviteWhatsappBatch.fromJson(Map<String, dynamic> j) {
    final event = j['event'];
    return EinviteWhatsappBatch(
      event: event is Map
          ? EinviteGuestEvent.fromJson(Map<String, dynamic>.from(event))
          : null,
      queue: [
        for (final m in _maps(j['queue'])) EinviteWhatsappItem.fromJson(m),
      ],
      skipped: [
        for (final m in _maps(j['skipped'])) EinviteSkippedGuest.fromJson(m),
      ],
    );
  }
}

/// Result of `POST /cards/:id/send-emails` — the web reads `sent` and
/// `skipped` off the reply; accepted at the top level or under `data`.
class EinviteEmailResult {
  const EinviteEmailResult({this.sent = 0, this.skipped = 0});

  final int sent;
  final int skipped;

  factory EinviteEmailResult.fromJson(dynamic body) {
    final root = _map(body);
    final data = root['sent'] == null && root['data'] is Map
        ? _map(root['data'])
        : root;
    final skipped = data['skipped'];
    return EinviteEmailResult(
      sent: _int(data['sent']),
      skipped: skipped is List ? skipped.length : _int(skipped),
    );
  }
}

// -----------------------------------------------------------------------------
// RSVPs
// -----------------------------------------------------------------------------

class EinviteRsvpEventCount {
  const EinviteRsvpEventCount({
    required this.id,
    required this.name,
    this.headcount = 0,
  });

  final String id;
  final String name;
  final int headcount;
}

class EinviteRsvp {
  const EinviteRsvp({
    required this.id,
    required this.guestName,
    required this.attending,
    this.guestCount = 0,
    this.events = const [],
    this.phone = '',
    this.email = '',
    this.linkLabel = '',
    this.message = '',
    this.updatedAt,
  });

  final String id;
  final String guestName;

  /// `yes` / `no` / `maybe`.
  final String attending;
  final int guestCount;
  final List<String> events;
  final String phone;
  final String email;
  final String linkLabel;
  final String message;
  final String? updatedAt;

  factory EinviteRsvp.fromJson(Map<String, dynamic> j) => EinviteRsvp(
    id: _str(j['id']),
    guestName: _str(j['guestName']),
    attending: _str(j['attending']),
    guestCount: _int(j['guestCount']),
    events: _ids(j['events']) ?? const [],
    phone: _str(j['phone']),
    email: _str(j['email']),
    linkLabel: _str(j['linkLabel']),
    message: _str(j['message']),
    updatedAt: j['updatedAt'] == null ? null : '${j['updatedAt']}',
  );
}

/// `GET /cards/:id/rsvps` — the whole body: `{data: [rsvp], summary}`.
class EinviteRsvpReport {
  const EinviteRsvpReport({
    this.rsvps = const [],
    this.responses = 0,
    this.yes = 0,
    this.no = 0,
    this.maybe = 0,
    this.headcount = 0,
    this.events = const [],
  });

  final List<EinviteRsvp> rsvps;
  final int responses;
  final int yes;
  final int no;
  final int maybe;
  final int headcount;
  final List<EinviteRsvpEventCount> events;

  factory EinviteRsvpReport.fromJson(dynamic body) {
    final root = _map(body);
    final summary = _map(root['summary']);
    return EinviteRsvpReport(
      rsvps: [for (final m in _maps(root['data'])) EinviteRsvp.fromJson(m)],
      responses: _int(summary['responses']),
      yes: _int(summary['yes']),
      no: _int(summary['no']),
      maybe: _int(summary['maybe']),
      headcount: _int(summary['headcount']),
      events: [
        for (final e in _maps(summary['events']))
          EinviteRsvpEventCount(
            id: _str(e['id']),
            name: _str(e['name']),
            headcount: _int(e['headcount']),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Video render
// -----------------------------------------------------------------------------

/// `GET/POST einvites/cards/:id/render` → `data: {status, url, isCurrent,
/// error, position}`; also embedded as `card.videoRender`.
/// `status` is one of none / queued / rendering / done / failed.
class EinviteVideoRender {
  const EinviteVideoRender({
    this.status = 'none',
    this.url,
    this.isCurrent = false,
    this.error,
    this.position = 0,
  });

  final String status;
  final String? url;
  final bool isCurrent;
  final String? error;
  final int position;

  bool get isWorking => status == 'queued' || status == 'rendering';
  bool get hasVideo => status == 'done' || (url ?? '').isNotEmpty;

  /// `{ ...prev, ...next, status: next?.status || "none" }`.
  EinviteVideoRender merge(Map<String, dynamic>? next) {
    final n = next ?? const <String, dynamic>{};
    final status = _str(n['status']);
    return EinviteVideoRender(
      status: status.isEmpty ? 'none' : status,
      url: n.containsKey('url')
          ? (n['url'] == null ? null : '${n['url']}')
          : url,
      isCurrent: n.containsKey('isCurrent')
          ? n['isCurrent'] == true
          : isCurrent,
      error: n.containsKey('error')
          ? (n['error'] == null ? null : '${n['error']}')
          : error,
      position: n.containsKey('position') ? _int(n['position']) : position,
    );
  }

  factory EinviteVideoRender.fromJson(dynamic json) {
    final j = _map(json);
    final status = _str(j['status']);
    final url = _str(j['url']);
    return EinviteVideoRender(
      status: status.isEmpty ? 'none' : status,
      url: url.isEmpty ? null : url,
      isCurrent: j['isCurrent'] == true,
      error: j['error'] == null ? null : '${j['error']}',
      position: _int(j['position']),
    );
  }
}

/// A file-name-safe slug, as the web names downloads.
String einviteFileSlug(String name) {
  final cleaned = name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return cleaned.isEmpty ? 'invitation' : cleaned;
}
