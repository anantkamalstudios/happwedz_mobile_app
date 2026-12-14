/// UI for the guest list's "Send Message" actions — the website's
/// "Customize WhatsApp Message" modal (`Guests.jsx`) and its "New mail"
/// composer (`ui/EmailModal.jsx`). Logic lives in `guest_bulk_actions.dart`.
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/core.dart';
import 'guest_bulk_actions.dart';

// ---------------------------------------------------------------------------
// WhatsApp message modal
// ---------------------------------------------------------------------------

/// The website's "Customize WhatsApp Message" modal. Returns the edited
/// message, or null on Cancel.
Future<String?> showGuestWhatsAppMessageDialog(
  BuildContext context, {
  required String initialMessage,
  required String recipientLabel,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _WhatsAppMessageDialog(
      initialMessage: initialMessage,
      recipientLabel: recipientLabel,
    ),
  );
}

class _WhatsAppMessageDialog extends StatefulWidget {
  const _WhatsAppMessageDialog({
    required this.initialMessage,
    required this.recipientLabel,
  });

  final String initialMessage;
  final String recipientLabel;

  @override
  State<_WhatsAppMessageDialog> createState() => _WhatsAppMessageDialogState();
}

class _WhatsAppMessageDialogState extends State<_WhatsAppMessageDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialMessage,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    if (_controller.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a message');
      return;
    }
    Navigator.pop(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Customize WhatsApp Message'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.recipientLabel,
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 12),
          const Text('Message', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('guestlist.whatsappMessage'),
            controller: _controller,
            minLines: 6,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              hintText: 'Edit your message here...',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'You can edit the message before sending. Line breaks will be '
            'preserved.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.successDark),
          onPressed: _send,
          child: const Text('Send on WhatsApp'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Sequential WhatsApp sender
// ---------------------------------------------------------------------------

/// Opens WhatsApp for each recipient in turn.
///
/// The website opens one `wa.me` tab per recipient in a single loop. A phone
/// can only show one WhatsApp chat at a time and leaves the app to do it, so
/// here the list stays on screen: the couple sends, comes back and taps the
/// next one. Each row can also be (re)sent on its own.
class BulkWhatsAppSender extends StatefulWidget {
  const BulkWhatsAppSender({
    super.key,
    required this.recipients,
    required this.message,
    this.launcher,
  });

  final List<WhatsAppRecipient> recipients;
  final String message;

  /// Opens a URL. Defaults to `launchUrl` in an external app; a seam for
  /// tests.
  @visibleForTesting
  final Future<bool> Function(Uri uri)? launcher;

  @override
  State<BulkWhatsAppSender> createState() => _BulkWhatsAppSenderState();
}

class _BulkWhatsAppSenderState extends State<BulkWhatsAppSender> {
  final Set<int> _opened = {};

  int? get _next {
    for (var i = 0; i < widget.recipients.length; i++) {
      if (!_opened.contains(i)) return i;
    }
    return null;
  }

  Future<void> _open(int index) async {
    final r = widget.recipients[index];
    final uri = whatsAppUri(r.phone, widget.message);
    var ok = false;
    try {
      ok =
          await (widget.launcher ??
              (u) => launchUrl(u, mode: LaunchMode.externalApplication))(uri);
    } catch (e) {
      debugPrint('Bulk WhatsApp launch failed: $e');
    }
    if (!mounted) return;
    if (ok) {
      setState(() => _opened.add(index));
    } else {
      AppSnackbar.error(context, "We couldn't open WhatsApp on this device.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final next = _next;
    final total = widget.recipients.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${_opened.length} of $total opened. Send the message in WhatsApp, '
          'then come back for the next guest.',
          style: AppText.bodySm,
        ),
        const SizedBox(height: AppSpacing.sm),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: total,
            itemBuilder: (context, i) {
              final r = widget.recipients[i];
              final done = _opened.contains(i);
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  done ? Icons.check_circle : Icons.chat_outlined,
                  color: done ? AppColors.successDark : AppColors.textTertiary,
                ),
                title: Text(
                  r.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '+${whatsAppDialNumber(r.phone)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: () => _open(i),
                  child: Text(done ? 'Again' : 'Send'),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton.icon(
          key: const ValueKey('guestlist.whatsappNext'),
          style: FilledButton.styleFrom(
            backgroundColor: next == null ? Colors.pink : AppColors.successDark,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          onPressed: next == null
              ? () => Navigator.pop(context)
              : () => _open(next),
          icon: Icon(next == null ? Icons.done_all : Icons.send),
          label: Text(
            next == null
                ? 'Done'
                : 'Open WhatsApp for ${widget.recipients[next].name} '
                      '(${next + 1}/$total)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// "New mail" composer
// ---------------------------------------------------------------------------

/// The website's `EmailModal`: From (the signed-in user), To with optional
/// CC / BCC as address chips, Subject (defaults to "Guest List") and Message.
///
/// [onSend] does the request and returns an error message, or null on
/// success — the screen then closes with `true`.
class GuestListEmailScreen extends StatefulWidget {
  const GuestListEmailScreen({
    super.key,
    required this.onSend,
    this.initialTo = const [],
    this.userName = '',
    this.userEmail = '',
  });

  final Future<String?> Function(GuestListEmailDraft draft) onSend;
  final List<String> initialTo;
  final String userName;
  final String userEmail;

  @override
  State<GuestListEmailScreen> createState() => _GuestListEmailScreenState();
}

enum _AddressField { to, cc, bcc }

class _GuestListEmailScreenState extends State<GuestListEmailScreen> {
  late final List<String> _to = List.of(widget.initialTo);
  final List<String> _cc = [];
  final List<String> _bcc = [];
  final _toInput = TextEditingController();
  final _ccInput = TextEditingController();
  final _bccInput = TextEditingController();
  final _subject = TextEditingController(text: 'Guest List');
  final _message = TextEditingController();
  bool _showCc = false;
  bool _showBcc = false;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _toInput.dispose();
    _ccInput.dispose();
    _bccInput.dispose();
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  List<String> _list(_AddressField f) => switch (f) {
    _AddressField.to => _to,
    _AddressField.cc => _cc,
    _AddressField.bcc => _bcc,
  };

  TextEditingController _input(_AddressField f) => switch (f) {
    _AddressField.to => _toInput,
    _AddressField.cc => _ccInput,
    _AddressField.bcc => _bccInput,
  };

  /// Adds what is typed in [f]'s box. Returns false when something in it
  /// was rejected (the error is shown).
  bool _commit(_AddressField f, {bool quietWhenEmpty = false}) {
    final controller = _input(f);
    if (controller.text.trim().isEmpty) {
      if (!quietWhenEmpty) {
        setState(() => _error = 'Please enter an email address');
      }
      return quietWhenEmpty;
    }
    final result = parseEmailInput(controller.text, _list(f));
    setState(() {
      _list(f).addAll(result.added);
      _error = result.error;
      if (result.error == null) controller.clear();
    });
    return result.error == null;
  }

  Future<void> _send() async {
    if (_sending) return;
    // An address typed but not yet turned into a chip still counts, as long
    // as it is valid.
    for (final f in _AddressField.values) {
      if (!_commit(f, quietWhenEmpty: true)) return;
    }
    if (_to.isEmpty) {
      setState(() => _error = 'Please add at least one recipient email');
      return;
    }
    if (_subject.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a subject');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    final error = await widget.onSend(
      GuestListEmailDraft(
        to: List.of(_to),
        cc: List.of(_cc),
        bcc: List.of(_bcc),
        subject: _subject.text,
        message: _message.text,
      ),
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _sending = false;
      _error = error;
    });
  }

  Widget _addressField(_AddressField f, String label) {
    final list = _list(f);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: Colors.black54, fontSize: 14),
              ),
            ),
            if (f == _AddressField.to) ...[
              TextButton(
                onPressed: () => setState(() => _showCc = !_showCc),
                child: Text(
                  'CC',
                  style: TextStyle(
                    fontWeight: _showCc ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _showBcc = !_showBcc),
                child: Text(
                  'BCC',
                  style: TextStyle(
                    fontWeight: _showBcc ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ],
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFE5E7EB)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final email in list)
                InputChip(
                  label: Text(email, overflow: TextOverflow.ellipsis),
                  visualDensity: VisualDensity.compact,
                  onDeleted: _sending
                      ? null
                      : () => setState(() => list.remove(email)),
                ),
              // Full width on its own run, under the chips.
              SizedBox(
                width: double.infinity,
                child: TextField(
                  key: ValueKey('guestlist.email.${f.name}'),
                  controller: _input(f),
                  enabled: !_sending,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autocorrect: false,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: list.isEmpty
                        ? 'Enter email addresses...'
                        : 'Add more...',
                  ),
                  // The website commits on Enter or a comma.
                  onChanged: (v) {
                    if (v.endsWith(',') || v.endsWith(';')) _commit(f);
                  },
                  onSubmitted: (_) => _commit(f),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final from = [
      widget.userName.trim().isEmpty ? 'You' : widget.userName.trim(),
      widget.userEmail.trim().isEmpty ? '(me)' : '(${widget.userEmail.trim()})',
    ].join(' ');

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        // Moments+ style pink bar (theme default was a white bar).
        backgroundColor: Colors.transparent,
        flexibleSpace: const BrandAppBarBackground(),
        title: const Text('New mail'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'From',
              style: TextStyle(color: Colors.black54, fontSize: 14),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0xFFC31162),
                  child: Icon(Icons.person, size: 18, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    from,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _addressField(_AddressField.to, 'To'),
            if (_showCc) _addressField(_AddressField.cc, 'CC'),
            if (_showBcc) _addressField(_AddressField.bcc, 'BCC'),
            TextField(
              key: const ValueKey('guestlist.email.subject'),
              controller: _subject,
              enabled: !_sending,
              decoration: const InputDecoration(
                labelText: 'Subject',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('guestlist.email.message'),
              controller: _message,
              enabled: !_sending,
              minLines: 6,
              maxLines: 12,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'Message',
                alignLabelWithHint: true,
                hintText: 'Write your message...',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const ValueKey('guestlist.email.error'),
                style: const TextStyle(color: AppColors.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const ValueKey('guestlist.email.send'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC31162),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send),
              label: Text(_sending ? 'Sending...' : 'Send'),
            ),
          ],
        ),
      ),
    );
  }
}
