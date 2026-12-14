/// The guest list's "Send Message" (Email / WhatsApp) and "Excel" actions,
/// ported from the website's `Guests.jsx` + `ui/EmailModal.jsx`.
///
/// Everything here is plain logic or HTTP so it can be unit tested; the
/// screens that use it are in `guest_bulk_screens.dart`.
///
/// How the website does each one:
///  * **Excel** — `GET /guestlist/export/excel` with the session token and
///    `responseType: "blob"`; the server builds the .xlsx (the import reads
///    the same column names, so the file can be edited and imported back).
///    Saved as `guest-list-YYYY-MM-DD.xlsx`.
///  * **Email** — a "New mail" composer (To / CC / BCC / Subject / Message)
///    that posts `POST /guestlist/send-guestlist-email`
///    `{userId, toEmail[], ccEmail[]?, bccEmail[]?, subject, message}`.
///  * **WhatsApp** — a "Customize WhatsApp Message" modal prefilled with a
///    bracketed invitation template; "Send on WhatsApp" opens
///    `https://wa.me/<phone>?text=<message>` for every recipient in
///    `whatsappRecipients`, or the user's own number when there are none.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../authservice.dart' show UserPrefs;
import '../core/config/api_config.dart';

// ---------------------------------------------------------------------------
// WhatsApp
// ---------------------------------------------------------------------------

/// The website's `formatGuestListForWhatsApp()` template, verbatim. The
/// placeholders are meant to be edited in the message box before sending.
const String kGuestWhatsAppTemplate =
    'We, the family of [Family Name],\n'
    'warmly invite you to the wedding of\n'
    '[Bride Name] & [Groom Name]\n\n'
    'Date: [Date]\n'
    'Venue: [Venue]\n\n'
    'Your presence means a lot to us.';

/// The website's `sanitizePhone`: drops spaces, `-`, `+`, brackets and dots,
/// then one leading `0`. Anything else (letters, `/`) is left in so the
/// digits-only check that follows rejects it, as on the website.
String sanitizeWhatsAppPhone(String? raw) {
  if (raw == null) return '';
  var phone = raw.replaceAll(RegExp(r'[\s\-+().]'), '');
  if (phone.startsWith('0')) phone = phone.substring(1);
  return phone;
}

/// The website's `/^\d+$/` test on a sanitised number.
bool isValidWhatsAppPhone(String sanitized) =>
    RegExp(r'^\d+$').hasMatch(sanitized);

/// The number put in the wa.me link.
///
/// DEVIATION from the website: a bare 10-digit number gets India's `91`.
/// wa.me needs the country code, and the guest list stores numbers the way
/// people type them ("98765 43210") — the website sends those as-is and
/// WhatsApp answers "phone number shared via url is invalid". Same rule as the
/// vendor screen's WhatsApp button (`vendordetailsscreen.dart`).
String whatsAppDialNumber(String sanitized) =>
    sanitized.length == 10 ? '91$sanitized' : sanitized;

Uri whatsAppUri(String sanitizedPhone, String message) => Uri.parse(
  'https://wa.me/${whatsAppDialNumber(sanitizedPhone)}'
  '?text=${Uri.encodeComponent(message)}',
);

/// One guest the bulk WhatsApp message goes to.
class WhatsAppRecipient {
  const WhatsAppRecipient({required this.name, required this.phone});

  final String name;

  /// Sanitised digits (see [sanitizeWhatsAppPhone]).
  final String phone;
}

/// Splits guests into those WhatsApp can be opened for and those skipped.
/// Mirrors `handleSendWhatsAppMessage`'s `invalids` list; a guest with no
/// number is skipped too (the website never offered such a guest at all).
({List<WhatsAppRecipient> valid, List<String> skipped})
resolveWhatsAppRecipients(Iterable<({String name, String phone})> guests) {
  final valid = <WhatsAppRecipient>[];
  final skipped = <String>[];
  final seen = <String>{};
  for (final g in guests) {
    final phone = sanitizeWhatsAppPhone(g.phone);
    final label = g.name.trim().isEmpty ? g.phone.trim() : g.name.trim();
    if (!isValidWhatsAppPhone(phone)) {
      skipped.add(label.isEmpty ? 'Unnamed guest' : label);
      continue;
    }
    // Two guests sharing one number (a couple) get one chat, not two.
    if (!seen.add(whatsAppDialNumber(phone))) continue;
    valid.add(WhatsAppRecipient(name: label, phone: phone));
  }
  return (valid: valid, skipped: skipped);
}

// ---------------------------------------------------------------------------
// Email
// ---------------------------------------------------------------------------

final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// `EmailModal.validateEmail`.
bool isValidGuestEmail(String email) => _emailPattern.hasMatch(email.trim());

/// Result of typing / pasting into one of the composer's address fields.
class EmailInputResult {
  const EmailInputResult({required this.added, this.error});

  /// Addresses to append to the field's chips.
  final List<String> added;

  /// The website's message for what was rejected, or null.
  final String? error;
}

/// `EmailModal.addEmailsFromText` / `handleAddEmail`: splits on commas,
/// semicolons and whitespace, drops invalid addresses and ones already in
/// [existing], and reports them with the website's wording.
EmailInputResult parseEmailInput(String text, List<String> existing) {
  final parts = text
      .split(RegExp(r'[,;\s]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (parts.isEmpty) {
    return const EmailInputResult(
      added: [],
      error: 'Please enter an email address',
    );
  }

  final added = <String>[];
  final invalid = <String>[];
  final duplicate = <String>[];
  for (final email in parts) {
    if (!isValidGuestEmail(email)) {
      invalid.add(email);
    } else if (existing.contains(email) || added.contains(email)) {
      duplicate.add(email);
    } else {
      added.add(email);
    }
  }

  String? error;
  if (parts.length == 1 && added.isEmpty) {
    // The website's single-address messages.
    error = invalid.isNotEmpty
        ? 'Please enter a valid email address'
        : 'This email is already added';
  } else if (invalid.isNotEmpty) {
    error =
        'Invalid email${invalid.length > 1 ? 's' : ''}: '
        '${invalid.join(', ')}';
  } else if (duplicate.isNotEmpty) {
    error =
        'Email${duplicate.length > 1 ? 's' : ''} already added: '
        '${duplicate.join(', ')}';
  }
  return EmailInputResult(added: added, error: error);
}

/// What the "New mail" composer hands back.
class GuestListEmailDraft {
  const GuestListEmailDraft({
    required this.to,
    this.cc = const [],
    this.bcc = const [],
    required this.subject,
    required this.message,
  });

  final List<String> to;
  final List<String> cc;
  final List<String> bcc;
  final String subject;
  final String message;

  /// The body of `POST /guestlist/send-guestlist-email`, shaped exactly like
  /// `handleSendGuestListEmail`: cc/bcc only when non-empty, "Guest List"
  /// when the subject is blank, and a numeric userId.
  Map<String, dynamic> toPayload(int userId) => {
    'userId': userId,
    'toEmail': to,
    if (cc.isNotEmpty) 'ccEmail': cc,
    if (bcc.isNotEmpty) 'bccEmail': bcc,
    'subject': subject.trim().isEmpty ? 'Guest List' : subject.trim(),
    'message': message.trim(),
  };
}

// ---------------------------------------------------------------------------
// HTTP
// ---------------------------------------------------------------------------

/// Server limit on `send-guestlist-email` (to + cc + bcc).
const int maxEmailAddressesPerSend = 200;

/// What `send-guestlist-email` reports back: how many went out and which
/// addresses failed. [sent] is null on an older server that omits it.
class GuestEmailResult {
  const GuestEmailResult({this.sent, this.failed = const []});

  factory GuestEmailResult.fromJson(Map json) {
    final body = json['data'] is Map ? json['data'] as Map : json;
    final rawSent = body['sent'] ?? json['sent'];
    final rawFailed = body['failed'] ?? json['failed'];
    return GuestEmailResult(
      sent: rawSent is num ? rawSent.toInt() : int.tryParse('${rawSent ?? ''}'),
      failed: rawFailed is List
          ? [
              for (final f in rawFailed)
                if (f is Map)
                  '${f['email'] ?? f['address'] ?? ''}'.trim()
                else
                  '$f'.trim(),
            ].where((e) => e.isNotEmpty).toList()
          : const [],
    );
  }

  final int? sent;
  final List<String> failed;
}

class GuestBulkException implements Exception {
  const GuestBulkException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// `guest-list-2026-12-12.xlsx`, the name the website saves under.
String guestListExcelFilename(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'guest-list-${now.year}-${two(now.month)}-${two(now.day)}.xlsx';
}

/// The filename in a `Content-Disposition` header, reduced to characters
/// that are safe in a path. Null when there is none or it is not an .xlsx.
String? filenameFromContentDisposition(String? header) {
  if (header == null) return null;
  final match = RegExp(
    r'''filename\*?=(?:UTF-8'')?["']?([^"';]+)''',
    caseSensitive: false,
  ).firstMatch(header);
  if (match == null) return null;
  final name = Uri.decodeComponent(
    match.group(1)!.trim(),
  ).replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  if (!name.toLowerCase().endsWith('.xlsx') || name.startsWith('.')) {
    return null;
  }
  return name;
}

class GuestListBulkApi {
  GuestListBulkApi({
    http.Client? client,
    Future<Directory> Function()? saveDirectory,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _saveDirectory = saveDirectory ?? getTemporaryDirectory,
       _clock = clock ?? DateTime.now;

  final http.Client _client;
  final Future<Directory> Function() _saveDirectory;
  final DateTime Function() _clock;

  static const Duration _timeout = Duration(seconds: 60);

  Future<String> _token() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(UserPrefs.tokenKey) ?? '';
    if (token.isEmpty) {
      throw const GuestBulkException('Please sign in again.', statusCode: 401);
    }
    return token;
  }

  static String _messageFrom(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final m = decoded['message'] ?? decoded['error'];
        if (m is String && m.trim().isNotEmpty && m.length <= 200) {
          return m.trim();
        }
      }
    } catch (_) {}
    return fallback;
  }

  /// `GET /guestlist/export/excel`, saved to a file whose path is returned.
  ///
  /// Checked against the live API on 2026-12-12: 200 with
  /// `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet` and
  /// `Content-Disposition: attachment; filename="guest-list-<date>.xlsx"`;
  /// 401 JSON (`NO_TOKEN`) without a token. A JSON error body is never saved
  /// as an .xlsx — that would hand the user a file that will not open.
  Future<File> downloadExcel() async {
    final token = await _token();
    final uri = Uri.parse('${ApiConfig.apiBase}/guestlist/export/excel');

    late final http.Response res;
    try {
      res = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept':
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet, '
                  'application/octet-stream, application/json',
            },
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('downloadExcel transport error: $e');
      throw const GuestBulkException(
        "We couldn't reach HappyWedz. Please check your connection.",
      );
    }

    final type = (res.headers['content-type'] ?? '').toLowerCase();
    final bytes = res.bodyBytes;
    // An .xlsx is a zip: it starts "PK".
    final looksLikeXlsx =
        bytes.length > 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
    if (res.statusCode != 200 || type.contains('json') || !looksLikeXlsx) {
      debugPrint('downloadExcel failed: HTTP ${res.statusCode} ($type)');
      throw GuestBulkException(
        res.statusCode == 401 || res.statusCode == 403
            ? 'Please sign in again.'
            : _messageFrom(res.body, 'Could not download the spreadsheet.'),
        statusCode: res.statusCode,
      );
    }

    final name =
        filenameFromContentDisposition(res.headers['content-disposition']) ??
        guestListExcelFilename(_clock());
    try {
      final dir = await _saveDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}$name');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (e) {
      debugPrint('downloadExcel save error: $e');
      throw const GuestBulkException(
        "The spreadsheet downloaded but couldn't be saved on this device.",
      );
    }
  }

  /// `POST /guestlist/send-guestlist-email` with the composer's draft.
  /// Success is `{success: true}`, as the website checks. Since 2026-12-14
  /// the reply also carries `sent` (a number) and `failed` (addresses); the
  /// server allows 200 addresses per send and 10 sends an hour (429 with a
  /// "try again in…" message), and answers 400 for invalid addresses — both
  /// messages are shown as the server words them.
  Future<GuestEmailResult> sendGuestListEmail(GuestListEmailDraft draft) async {
    if (draft.to.isEmpty) {
      throw const GuestBulkException('Please add at least one recipient email');
    }
    final count = draft.to.length + draft.cc.length + draft.bcc.length;
    if (count > maxEmailAddressesPerSend) {
      throw GuestBulkException(
        'You can email up to $maxEmailAddressesPerSend addresses at a time '
        '($count added). Send it in smaller batches.',
      );
    }
    final token = await _token();
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt(UserPrefs.userIdKey);
    if (userId == null) {
      throw const GuestBulkException(
        'Authentication error. Please log in again.',
      );
    }

    late final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('${ApiConfig.apiBase}/guestlist/send-guestlist-email'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(draft.toPayload(userId)),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('sendGuestListEmail transport error: $e');
      throw const GuestBulkException(
        'An error occurred while sending the email.',
      );
    }

    var ok = false;
    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
      ok = decoded is Map && decoded['success'] == true;
    } catch (_) {}
    // if (res.statusCode >= 200 && res.statusCode < 300 && ok) return;
    if (res.statusCode >= 200 && res.statusCode < 300 && ok) {
      return GuestEmailResult.fromJson(decoded as Map);
    }

    throw GuestBulkException(
      _messageFrom(res.body, 'Failed to send email'),
      statusCode: res.statusCode,
    );
  }
}
