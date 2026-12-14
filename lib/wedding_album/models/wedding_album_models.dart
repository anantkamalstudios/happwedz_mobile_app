/// Models for Moments+ (the website calls it "Wedding Album" / "Guest
/// photos"): the couple's side of a wedding website's guest photo album.
///
/// Field names are the ones `WeddingAlbumDashboard.jsx` reads off the
/// responses of `src/services/api/weddingAlbumApi.js`. The web client has no
/// type definitions, so every shape here was read from how the dashboard
/// uses the data; each `fromJson` is lenient (missing keys fall back to
/// empty/zero) so an extra or renamed field never crashes the screen.
library;

// ---------------------------------------------------------------------------
// Lenient readers. Kept private to this module so they never clash with the
// same-named helpers other modules export.
// ---------------------------------------------------------------------------

String _str(dynamic v) => v == null ? '' : '$v'.trim();

double _num(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(_str(v)) ?? 0;
}

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.round();
  return int.tryParse(_str(v)) ?? _num(v).round();
}

bool _bool(dynamic v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = _str(v).toLowerCase();
  return s == 'true' || s == '1' || s == 'yes';
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? v.map((k, val) => MapEntry('$k', val)) : const <String, dynamic>{};

List<dynamic> _list(dynamic v) => v is List ? v : const [];

// ---------------------------------------------------------------------------
// Album
// ---------------------------------------------------------------------------

/// `album.settings` — the three switches plus the approval choice.
class AlbumSettings {
  const AlbumSettings({
    this.isOpen = false,
    this.showOnWebsite = false,
    this.allowDownload = false,
    this.moderationMode = 'review',
  });

  /// "Collecting photos".
  final bool isOpen;

  /// "Show guest photos on my website".
  final bool showOnWebsite;

  /// "Let people download photos".
  final bool allowDownload;

  /// `auto` (appear straight away) or `review` (wait for my approval).
  final String moderationMode;

  bool get needsApproval => moderationMode == 'review';

  factory AlbumSettings.fromJson(dynamic json) {
    final m = _map(json);
    return AlbumSettings(
      isOpen: _bool(m['isOpen']),
      showOnWebsite: _bool(m['showOnWebsite']),
      allowDownload: _bool(m['allowDownload']),
      moderationMode: _str(m['moderationMode']).isEmpty ? 'review' : _str(m['moderationMode']),
    );
  }
}

/// `album.space` — the storage meter.
class AlbumSpace {
  const AlbumSpace({
    this.usedMb = 0,
    this.limitMb = 0,
    this.remainingMb = 0,
    this.percentUsed = 0,
    this.freeGb = 0,
    this.purchasedGb = 0,
  });

  final double usedMb;
  final double limitMb;
  final double remainingMb;
  final double percentUsed;
  final double freeGb;
  final double purchasedGb;

  bool get isFull => remainingMb <= 0;

  /// `spaceLabel` in the dashboard: "120 MB of 2 GB used".
  String get usageLabel {
    final used = usedMb >= 1024
        ? '${(usedMb / 1024).toStringAsFixed(2)} GB'
        : '${usedMb.round()} MB';
    final limit = limitMb >= 1024
        ? '${(limitMb / 1024).toStringAsFixed(0)} GB'
        : '${_trimNum(limitMb)} MB';
    return '$used of $limit used';
  }

  /// "About 1.2 GB left" — `Number(x.toFixed(1))` drops a trailing ".0".
  String get remainingLabel => remainingMb >= 1024
      ? '${_trimNum(double.parse((remainingMb / 1024).toStringAsFixed(1)))} GB'
      : '${remainingMb.round()} MB';

  /// 0..1 for a progress bar.
  double get fraction => (percentUsed.clamp(0, 100)) / 100;

  factory AlbumSpace.fromJson(dynamic json) {
    final m = _map(json);
    return AlbumSpace(
      usedMb: _num(m['usedMb']),
      limitMb: _num(m['limitMb']),
      remainingMb: _num(m['remainingMb']),
      percentUsed: _num(m['percentUsed']),
      freeGb: _num(m['freeGb']),
      purchasedGb: _num(m['purchasedGb']),
    );
  }
}

/// `album.link` — the QR's target. `url` is exactly what the web dashboard
/// encodes into its QR (`<QRCodeCanvas value={link.url} />`).
class AlbumLink {
  const AlbumLink({
    required this.url,
    this.token = '',
    this.viewCount = 0,
    this.uploadCount = 0,
  });

  final String url;
  final String token;
  final int viewCount;
  final int uploadCount;

  /// Null when the album has no link yet (the web shows "Create my QR code").
  static AlbumLink? fromJsonOrNull(dynamic json, {String webOrigin = ''}) {
    if (json is! Map) return null;
    final m = _map(json);
    final token = _str(m['token']);
    var url = _str(m['url']);
    // The server builds `url` (albumUrlFor in its controller); the guest page
    // lives at `/album/:token` on the website. Only if a response ever came
    // without `url` is it rebuilt from the token, the same way.
    if (url.isEmpty && token.isNotEmpty && webOrigin.isNotEmpty) {
      url = '$webOrigin/album/$token';
    }
    if (url.isEmpty) return null;
    return AlbumLink(
      url: url,
      token: token,
      viewCount: _int(m['viewCount']),
      uploadCount: _int(m['uploadCount']),
    );
  }
}

/// `GET /wedding-albums/:websiteId` → `{ album }`.
class WeddingAlbum {
  const WeddingAlbum({
    this.settings = const AlbumSettings(),
    this.space,
    this.link,
    this.photographerCodeSet = false,
  });

  final AlbumSettings settings;
  final AlbumSpace? space;
  final AlbumLink? link;
  final bool photographerCodeSet;

  /// Accepts either the whole response (`{ album: {...} }`) or the album.
  factory WeddingAlbum.fromJson(dynamic json, {String webOrigin = ''}) {
    final root = _map(json);
    final m = root['album'] is Map ? _map(root['album']) : root;
    return WeddingAlbum(
      settings: AlbumSettings.fromJson(m['settings']),
      space: m['space'] is Map ? AlbumSpace.fromJson(m['space']) : null,
      link: AlbumLink.fromJsonOrNull(m['link'], webOrigin: webOrigin),
      photographerCodeSet: _bool(m['photographerCodeSet']),
    );
  }

  /// True when a response actually carried an album (PATCH settings answers
  /// `{ album }`; anything else means "re-read it").
  static bool hasAlbum(dynamic json) => json is Map && json['album'] is Map;
}

// ---------------------------------------------------------------------------
// Space packs + payment
// ---------------------------------------------------------------------------

/// One entry of `packs` from `GET /wedding-albums/:id/space`.
class AlbumSpacePack {
  const AlbumSpacePack({required this.id, required this.storageGb, required this.price});

  /// Sent back as `packId` untouched, whatever JSON type the server used.
  final Object id;
  final double storageGb;
  final double price;

  String get key => '$id';

  factory AlbumSpacePack.fromJson(dynamic json) {
    final m = _map(json);
    final rawId = m['id'] ?? m['_id'] ?? '';
    return AlbumSpacePack(
      id: rawId is num || rawId is String ? rawId : '$rawId',
      storageGb: _num(m['storageGb']),
      price: _num(m['price']),
    );
  }

  static List<AlbumSpacePack> listFrom(dynamic json) {
    final m = _map(json);
    final raw = json is List ? json : _list(m['packs']);
    return raw
        .map(AlbumSpacePack.fromJson)
        .where((p) => p.key.isNotEmpty && p.storageGb > 0)
        .toList();
  }
}

/// `razorpay` from `POST /wedding-albums/:id/space/checkout` — the options
/// the web hands to `new window.Razorpay({...})`.
class AlbumCheckout {
  const AlbumCheckout({
    required this.keyId,
    required this.orderId,
    this.amount = 0,
    this.currency = 'INR',
    this.name = '',
    this.description = '',
    this.prefillName = '',
    this.prefillEmail = '',
    this.prefillContact = '',
  });

  final String keyId;
  final String orderId;

  /// Passed to Razorpay as-is (paise), exactly like the web.
  final int amount;
  final String currency;
  final String name;
  final String description;
  final String prefillName;
  final String prefillEmail;
  final String prefillContact;

  bool get isUsable => keyId.isNotEmpty && orderId.isNotEmpty;

  factory AlbumCheckout.fromJson(dynamic json) {
    final root = _map(json);
    final m = root['razorpay'] is Map ? _map(root['razorpay']) : root;
    final prefill = _map(m['prefill']);
    return AlbumCheckout(
      keyId: _str(m['keyId'] ?? m['key']),
      orderId: _str(m['orderId'] ?? m['order_id']),
      amount: _int(m['amount']),
      currency: _str(m['currency']).isEmpty ? 'INR' : _str(m['currency']),
      name: _str(m['name']),
      description: _str(m['description']),
      prefillName: _str(prefill['name']),
      prefillEmail: _str(prefill['email']),
      prefillContact: _str(prefill['contact']),
    );
  }
}

// ---------------------------------------------------------------------------
// Media
// ---------------------------------------------------------------------------

/// One photo from `GET /wedding-albums/:id/media`.
class AlbumMedia {
  const AlbumMedia({
    required this.id,
    this.url = '',
    this.uploaderName = '',
    this.uploaderKind = '',
    this.fileSizeMb = 0,
    this.fileDeleted = false,
    this.moderationStatus = '',
  });

  /// Sent back in `ids` untouched, whatever JSON type the server used.
  final Object id;
  final String url;
  final String uploaderName;

  /// `photographer` or a guest.
  final String uploaderKind;
  final double fileSizeMb;

  /// Rejected photos have their file deleted; the row stays.
  final bool fileDeleted;

  /// `pending`, `approved` or `rejected`.
  final String moderationStatus;

  String get key => '$id';
  bool get isPhotographer => uploaderKind == 'photographer';
  bool get isApproved => moderationStatus == 'approved';

  /// "Photographer" / the guest's name / "A guest".
  String get uploaderLabel =>
      isPhotographer ? 'Photographer' : (uploaderName.isEmpty ? 'A guest' : uploaderName);

  factory AlbumMedia.fromJson(dynamic json) {
    final m = _map(json);
    final rawId = m['id'] ?? m['_id'] ?? '';
    return AlbumMedia(
      id: rawId is num || rawId is String ? rawId : '$rawId',
      url: _str(m['url']),
      uploaderName: _str(m['uploaderName']),
      uploaderKind: _str(m['uploaderKind']),
      fileSizeMb: _num(m['fileSizeMb']),
      fileDeleted: _bool(m['fileDeleted']),
      moderationStatus: _str(m['moderationStatus']),
    );
  }
}

/// `{ media, counts: { pending, approved } }`.
class AlbumMediaPage {
  const AlbumMediaPage({
    this.media = const [],
    this.pendingCount = 0,
    this.approvedCount = 0,
  });

  final List<AlbumMedia> media;
  final int pendingCount;
  final int approvedCount;

  factory AlbumMediaPage.fromJson(dynamic json) {
    final m = _map(json);
    final counts = _map(m['counts']);
    return AlbumMediaPage(
      media: _list(m['media'])
          .map(AlbumMedia.fromJson)
          .where((e) => e.key.isNotEmpty)
          .toList(),
      pendingCount: _int(counts['pending']),
      approvedCount: _int(counts['approved']),
    );
  }
}

/// The three queue tabs.
enum AlbumMediaStatus {
  pending('pending'),
  approved('approved'),
  rejected('rejected');

  const AlbumMediaStatus(this.apiValue);

  final String apiValue;
}

/// "10" rather than "10.0"; "2.5" stays "2.5".
String _trimNum(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

/// Shared by the UI for "+10 GB" and the "free + bought" line.
String formatAlbumGb(double v) => _trimNum(v);
