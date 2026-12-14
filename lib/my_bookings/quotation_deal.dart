import 'package:intl/intl.dart';

import 'booking_status.dart' show StatusTone;

/// Models and rules behind the two boxes inside an expanded quotation card:
/// the price conversation (web `PriceNegotiationBox.jsx`) and paying the
/// vendor (web `DealPaymentBox.jsx`).
///
/// Kept free of widgets so the conditions that decide which button shows can
/// be tested on their own. Every rule here is the web's, line for line; where
/// a comment quotes "web" it names the JSX expression it mirrors.

/// Offers above this are almost certainly a slipped digit (web MAX_AMOUNT).
const num dealMaxAmount = 100000000;

/// `₹1,24,600` — the web's `rupees()`: rounded, Indian grouping, no decimals.
String dealRupees(Object? amount) {
  final value = _num(amount) ?? 0;
  return '₹${NumberFormat('#,##,##0', 'en_IN').format(value.round())}';
}

/// What a typed amount came to, as the web's send handlers judge it.
enum DealAmountCheck { ok, missing, tooLarge }

/// `Number(String(amount).replace(/,/g, ""))`, then the two checks the web
/// runs before sending: a positive finite number, and not above the cap.
({DealAmountCheck check, num? value}) parseDealAmount(String raw) {
  final cleaned = raw.replaceAll(',', '').trim();
  final value = cleaned.isEmpty ? null : num.tryParse(cleaned);
  if (value == null || !value.isFinite || value <= 0) {
    return (check: DealAmountCheck.missing, value: null);
  }
  if (value > dealMaxAmount) {
    return (check: DealAmountCheck.tooLarge, value: value);
  }
  return (check: DealAmountCheck.ok, value: value);
}

/// A whole amount goes over the wire as an int, so the server never sees
/// `5000.0`.
num dealWireAmount(num value) =>
    value == value.roundToDouble() ? value.toInt() : value;

/// Text for a text field or a UPI link: `666`, never `666.0`.
String dealPlainAmount(Object? amount) {
  final value = _num(amount);
  if (value == null) return '';
  final wire = dealWireAmount(value);
  return wire is int ? '$wire' : wire.toStringAsFixed(2);
}

num? _num(Object? value) {
  if (value is num) return value.isFinite ? value : null;
  final parsed = num.tryParse(value?.toString().trim() ?? '');
  return parsed != null && parsed.isFinite ? parsed : null;
}

String _str(Object? value) => value?.toString().trim() ?? '';

/// JS truthiness for the amounts the web tests with `&&`: null, 0 and an
/// empty string are all "no amount".
bool dealHasAmount(Object? value) {
  final n = _num(value);
  return n != null && n != 0;
}

// =============================================================
// PRICE NEGOTIATION
// =============================================================

/// One round of the price conversation.
///
/// Shape from the web (`round.id`, `proposedBy`, `amount`, `status`,
/// `message`, `responseMessage`). The live API was only seen with an empty
/// `rounds` list, so the fields are read defensively.
class NegotiationRound {
  const NegotiationRound({
    required this.id,
    required this.amount,
    required this.proposedBy,
    required this.status,
    this.message = '',
    this.responseMessage = '',
  });

  factory NegotiationRound.fromJson(Map json) => NegotiationRound(
    id: json['id'] ?? json['_id'],
    amount: _num(json['amount']) ?? 0,
    proposedBy: _str(json['proposedBy']).toLowerCase(),
    status: _str(json['status']).toLowerCase(),
    message: _str(json['message']),
    responseMessage: _str(json['responseMessage']),
  );

  /// `Array.isArray(data?.rounds) ? data.rounds : []`, dropping anything that
  /// is not an object.
  static List<NegotiationRound> listFrom(Object? rounds) => rounds is List
      ? [
          for (final round in rounds)
            if (round is Map) NegotiationRound.fromJson(round),
        ]
      : const [];

  final Object? id;
  final num amount;

  /// `vendor` for a price the vendor sent; anything else is the couple's.
  final String proposedBy;
  final String status;
  final String message;
  final String responseMessage;

  bool get fromVendor => proposedBy == 'vendor';
  bool get isProposed => status == 'proposed';

  /// The vendor's reply line. The web hides it once the round was countered,
  /// because the counter is its own round.
  bool get showsResponse => responseMessage.isNotEmpty && status != 'countered';

  ({String text, StatusTone tone}) get badge {
    final own = _coupleRoundLabel[status];
    final vendor = _vendorRoundLabel[status];
    // web: `(fromVendor ? VENDOR_ROUND_LABEL : STATUS_LABEL)[status] ||
    // STATUS_LABEL.proposed` — a vendor round with an unknown (or
    // "withdrawn") status falls back to the couple's "proposed" label.
    return (fromVendor ? vendor : own) ?? _coupleRoundLabel['proposed']!;
  }
}

const Map<String, ({String text, StatusTone tone})> _coupleRoundLabel = {
  'proposed': (text: 'Waiting for the vendor', tone: StatusTone.warn),
  'accepted': (text: 'Accepted', tone: StatusTone.ok),
  'declined': (text: 'Declined', tone: StatusTone.stop),
  'withdrawn': (text: 'You withdrew this', tone: StatusTone.muted),
  'countered': (text: 'Answered with a new price', tone: StatusTone.info),
};

// The same states, read from the couple's side of a price the vendor sent.
const Map<String, ({String text, StatusTone tone})> _vendorRoundLabel = {
  'proposed': (text: 'Waiting for you', tone: StatusTone.warn),
  'accepted': (text: 'You accepted', tone: StatusTone.ok),
  'declined': (text: 'You declined', tone: StatusTone.stop),
  'countered': (text: 'You offered another price', tone: StatusTone.info),
};

/// The conditions the web's PriceNegotiationBox derives from its rounds, the
/// quote and the quotation status.
class NegotiationView {
  NegotiationView({
    required this.rounds,
    required Object? quotePrice,
    required Object? status,
  }) : hasQuote = dealHasAmount(quotePrice),
       closed = _closedStatuses.contains(_str(status).toLowerCase());

  // "accepted" and "plan_selected" belong here as much as the rest: once a
  // price is agreed there is nothing left to negotiate (web comment).
  static const _closedStatuses = {
    'cancelled',
    'declined',
    'paid',
    'booked',
    'accepted',
    'plan_selected',
  };

  final List<NegotiationRound> rounds;
  final bool hasQuote;

  /// The quotation is settled or called off; no new rounds.
  final bool closed;

  /// The couple's own price still waiting on the vendor. A price the vendor
  /// sent back does not block: offering another figure answers it.
  NegotiationRound? get openOffer {
    for (final round in rounds) {
      if (round.isProposed && !round.fromVendor) return round;
    }
    return null;
  }

  /// A price from the vendor waiting on the couple.
  NegotiationRound? get vendorPrice {
    for (final round in rounds) {
      if (round.isProposed && round.fromVendor) return round;
    }
    return null;
  }

  /// web: `!!quotePrice && !openOffer && !closed`.
  bool get canOffer => hasQuote && openOffer == null && !closed;

  /// The "Offer your price" button (web: `canOffer && !showForm &&
  /// !vendorPrice`). With a vendor price waiting, its own "Offer another
  /// price" button opens the form instead.
  bool showOfferButton({required bool formOpen}) =>
      canOffer && !formOpen && vendorPrice == null;

  bool showForm({required bool formOpen}) => canOffer && formOpen;

  /// Accept / Offer another price / Decline under a vendor round.
  bool showVendorActions(NegotiationRound round) =>
      round.fromVendor && round.isProposed && !closed;

  /// Withdraw under the couple's own unanswered round. The web shows it even
  /// on a closed quotation.
  bool showWithdraw(NegotiationRound round) =>
      round.isProposed && !round.fromVendor;

  /// "Withdraw the price above if you want to offer a different figure."
  bool get showWithdrawHint => openOffer != null && !closed;

  /// The form's placeholder: 80% of the quote, as the web suggests.
  static String offerHint(Object? quotePrice) {
    final quote = _num(quotePrice);
    return quote == null || quote == 0 ? '' : '${(quote * 0.8).round()}';
  }
}

// =============================================================
// PAYING THE VENDOR
// =============================================================

/// The vendor's own account details, released once the quote is accepted.
class PayoutDetails {
  const PayoutDetails({
    this.upiId = '',
    this.qrImage = '',
    this.bankName = '',
    this.accountName = '',
    this.accountNumber = '',
    this.ifsc = '',
    this.instructions = '',
  });

  factory PayoutDetails.fromJson(Object? json) {
    if (json is! Map) return const PayoutDetails();
    return PayoutDetails(
      upiId: _str(json['upiId']),
      qrImage: _str(json['qrImage']),
      bankName: _str(json['bankName']),
      accountName: _str(json['accountName']),
      accountNumber: _str(json['accountNumber']),
      ifsc: _str(json['ifsc']),
      instructions: _str(json['instructions']),
    );
  }

  final String upiId;
  final String qrImage;
  final String bankName;
  final String accountName;
  final String accountNumber;
  final String ifsc;
  final String instructions;

  /// web: `details.accountNumber && details.ifsc`.
  bool get hasBank => accountNumber.isNotEmpty && ifsc.isNotEmpty;

  /// What "Copy bank details" puts on the clipboard.
  String get bankText => [
    accountName,
    bankName,
    'A/c $accountNumber',
    'IFSC $ifsc',
  ].where((line) => line.trim().isNotEmpty).join('\n');
}

/// A payment the couple recorded, for the vendor to confirm.
class PaymentClaim {
  const PaymentClaim({
    required this.id,
    required this.amount,
    required this.method,
    required this.status,
    this.reference = '',
    this.note = '',
    this.vendorNote = '',
  });

  factory PaymentClaim.fromJson(Map json) => PaymentClaim(
    id: json['id'] ?? json['_id'],
    amount: _num(json['amount']) ?? 0,
    method: _str(json['method']).toLowerCase(),
    status: _str(json['status']).toLowerCase(),
    reference: _str(json['reference']),
    note: _str(json['note']),
    vendorNote: _str(json['vendorNote']),
  );

  final Object? id;
  final num amount;

  /// `upi` or `bank_transfer`.
  final String method;

  /// `claimed`, `confirmed` or `rejected`.
  final String status;
  final String reference;
  final String note;
  final String vendorNote;

  String get title =>
      'You paid ${dealRupees(amount)} '
      '${method == 'upi' ? 'by UPI' : 'by bank transfer'}';

  ({String text, StatusTone tone}) get badge =>
      _claimBadge[status] ?? _claimBadge['claimed']!;
}

const Map<String, ({String text, StatusTone tone})> _claimBadge = {
  'claimed': (text: 'Waiting for the vendor to confirm', tone: StatusTone.warn),
  'confirmed': (text: 'Confirmed by the vendor', tone: StatusTone.ok),
  'rejected': (text: 'Vendor could not find it', tone: StatusTone.stop),
};

/// `GET /request-pricing/payment/:id/details`, with the sums the web's
/// DealPaymentBox works out from it.
///
/// Live shape (seen 2026-12-12): `{success, vendorName, amountDue,
/// hasPayoutDetails, payoutDetails: {upiId, qrImage, bankName, accountName,
/// accountNumber, ifsc, instructions}, claims: []}`.
class DealPaymentDetails {
  DealPaymentDetails({
    required this.vendorName,
    required this.amountDue,
    required this.hasPayoutDetails,
    required this.payoutDetails,
    required this.claims,
  });

  factory DealPaymentDetails.fromJson(Map json) => DealPaymentDetails(
    vendorName: _str(json['vendorName']),
    amountDue: _num(json['amountDue']),
    hasPayoutDetails: json['hasPayoutDetails'] == true,
    payoutDetails: PayoutDetails.fromJson(json['payoutDetails']),
    claims: json['claims'] is List
        ? [
            for (final claim in json['claims'] as List)
              if (claim is Map) PaymentClaim.fromJson(claim),
          ]
        : const [],
  );

  final String vendorName;
  final num? amountDue;
  final bool hasPayoutDetails;
  final PayoutDetails payoutDetails;
  final List<PaymentClaim> claims;

  bool get hasAmountDue => dealHasAmount(amountDue);

  /// A payment still waiting on the vendor; only one at a time.
  PaymentClaim? get pending {
    for (final claim in claims) {
      if (claim.status == 'claimed') return claim;
    }
    return null;
  }

  num get confirmedTotal => claims
      .where((claim) => claim.status == 'confirmed')
      .fold<num>(0, (sum, claim) => sum + claim.amount);

  /// What is left of the agreed price, or null when there is no agreed price.
  num? get outstanding {
    if (!hasAmountDue) return null;
    final left = amountDue! - confirmedTotal;
    return left > 0 ? left : 0;
  }

  /// Everything agreed has been confirmed. Nothing should offer to take money
  /// again: a Pay button at this point is an invitation to pay twice.
  bool get settled => outstanding == 0;

  /// web: `outstanding === null ? data?.amountDue : outstanding` — written out
  /// so a fully paid booking never falls back to the full price.
  num? get payNow => outstanding ?? amountDue;

  /// "Agreed price ₹X · ₹Y confirmed · ₹Z still to pay" / "· fully paid".
  String? get summary {
    if (!hasAmountDue) return null;
    final parts = ['Agreed price ${dealRupees(amountDue)}'];
    if (confirmedTotal > 0) {
      parts.add('${dealRupees(confirmedTotal)} confirmed');
      final left = outstanding ?? 0;
      parts.add(left > 0 ? '${dealRupees(left)} still to pay' : 'fully paid');
    }
    return parts.join(' · ');
  }

  /// "I have paid — tell the vendor" (web: `hasPayoutDetails && !pending &&
  /// !showForm`).
  bool showClaimButton({required bool formOpen}) =>
      hasPayoutDetails && pending == null && !formOpen;

  bool showClaimForm({required bool formOpen}) =>
      hasPayoutDetails && pending == null && formOpen;
}

/// A UPI deep link. On a phone this opens the payment app with the vendor's
/// handle and the amount already in, which is safer than retyping either.
Uri dealUpiLink(String upiId, String vendorName, Object? amount) {
  final params = <String, String>{'pa': upiId, 'cu': 'INR'};
  if (vendorName.trim().isNotEmpty) params['pn'] = vendorName.trim();
  if (dealHasAmount(amount)) params['am'] = dealPlainAmount(amount);
  return Uri(scheme: 'upi', host: 'pay', queryParameters: params);
}

/// Server message when there is one, else [fallback]. Transport failures
/// (timeouts, no network) get the friendly fallback, not their raw text.
String dealErrorText(Object error, String fallback) {
  final text = error.toString().replaceFirst('Exception: ', '').trim();
  return text.isEmpty ||
          text.startsWith('TimeoutException') ||
          text.startsWith('ClientException') ||
          text.startsWith('SocketException') ||
          text.startsWith('Instance of') ||
          text.startsWith('FormatException')
      ? fallback
      : text;
}
