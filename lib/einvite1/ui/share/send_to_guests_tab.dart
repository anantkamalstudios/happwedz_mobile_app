/// "Send to guests" — port of the website's `share/SendToGuestsTab.jsx`.
///
/// Guests come from the couple's own guest list (`GET /guestlist/user/:id`,
/// the endpoint the app's Guest List screen reads). Each guest gets a
/// personal link, so their reply updates their entry in the guest list.
/// Already-invited guests show a "Sent" tick (`GET /cards/:id/sends`).
///
/// Ways to send, as on the web: per-guest WhatsApp / email / copy link; a
/// WhatsApp queue for the ticked guests or a whole ceremony; and a server
/// email to the ticked guests.
library;

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../data/einvite_api.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_widgets.dart';
import 'whatsapp_queue_view.dart';

class EinviteSendToGuestsTab extends StatefulWidget {
  const EinviteSendToGuestsTab({
    super.key,
    required this.api,
    required this.cardId,
    required this.cardName,
    required this.pages,
  });

  final EinviteApi api;
  final String cardId;
  final String cardName;
  final List<EinvitePage> pages;

  @override
  State<EinviteSendToGuestsTab> createState() => _EinviteSendToGuestsTabState();
}

class _EinviteSendToGuestsTabState extends State<EinviteSendToGuestsTab> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _message = TextEditingController();

  List<EinviteGuest> _guests = const [];
  List<EinviteGuestEvent> _events = const [];
  Set<int> _sentGuestIds = const {};
  bool _loading = true;
  String? _error;

  late List<String> _cards = [for (final p in widget.pages) p.id];
  String _group = '';
  int? _ceremony;
  final Set<int> _checked = {};

  bool _sending = false;
  bool _preparing = false;
  int? _busyGuestId;
  EinviteWhatsappBatch? _queue;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final guests = await widget.api.getGuests();
      final events = await widget.api.getGuestEvents();
      if (!mounted) return;
      setState(() {
        _guests = guests;
        _events = events;
      });
      _loadSends();
    } on EinviteApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.statusCode == 401
              ? e.message
              : "Couldn't load your guest list.",
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSends() async {
    try {
      final sends = await widget.api.getInviteSends(widget.cardId);
      if (mounted) {
        setState(() => _sentGuestIds = {for (final s in sends) s.guestId});
      }
    } catch (_) {
      if (mounted) setState(() => _sentGuestIds = const {});
    }
  }

  List<String> get _groups {
    final set = {
      for (final g in _guests)
        if (g.group.isNotEmpty) g.group,
    }.toList()..sort();
    return set;
  }

  EinviteGuestEvent? get _selectedEvent {
    for (final e in _events) {
      if (e.id == _ceremony) return e;
    }
    return null;
  }

  List<EinviteGuest> get _visible {
    final term = _search.text.trim().toLowerCase();
    return _guests.where((g) {
      return (_ceremony == null || g.eventIds.contains(_ceremony)) &&
          (_group.isEmpty || g.group == _group) &&
          (term.isEmpty ||
              g.name.toLowerCase().contains(term) ||
              g.phone.contains(term) ||
              g.email.toLowerCase().contains(term));
    }).toList();
  }

  List<String>? get _pageIds => einvitePickedPageIds(widget.pages, _cards);

  bool _ensureCards() {
    if (_cards.isNotEmpty) return true;
    AppSnackbar.error(context, 'Pick at least one card to send.');
    return false;
  }

  Future<void> _withGuest(
    EinviteGuest guest,
    Future<void> Function() action,
  ) async {
    if (!_ensureCards()) return;
    setState(() => _busyGuestId = guest.id);
    try {
      await action();
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _busyGuestId = null);
    }
  }

  Future<String> _personalLink(EinviteGuest guest) => widget.api.personalLink(
    widget.cardId,
    guestId: guest.id,
    pageIds: _pageIds,
  );

  void _sendWhatsApp(EinviteGuest guest) => _withGuest(guest, () async {
    final url = await _personalLink(guest);
    final message = einviteInviteMessage(
      cardName: widget.cardName,
      url: url,
      guestName: guest.name,
    );
    final opened = await einviteLaunch(
      einviteWhatsappUri(message, phone: guest.phone),
    );
    if (!opened && mounted) {
      AppSnackbar.error(context, 'WhatsApp could not be opened.');
    }
  });

  void _sendEmail(EinviteGuest guest) => _withGuest(guest, () async {
    final url = await _personalLink(guest);
    final opened = await einviteLaunch(
      einviteEmailUri(
        to: guest.email,
        subject: "You're invited: ${widget.cardName}",
        body: einviteInviteMessage(
          cardName: widget.cardName,
          url: url,
          guestName: guest.name,
        ),
      ),
    );
    if (!opened && mounted) {
      AppSnackbar.error(context, 'No email app is set up on this phone.');
    }
  });

  void _copyLink(EinviteGuest guest) => _withGuest(guest, () async {
    final url = await _personalLink(guest);
    if (mounted)
      await einviteCopy(context, url, 'Link for ${guest.name} copied');
  });

  /// Either the ticked guests, or everybody on the chosen ceremony's list —
  /// never "everybody" by default.
  Future<void> _startWhatsapp() async {
    if (!_ensureCards()) return;
    if (_checked.isEmpty && _ceremony == null) {
      AppSnackbar.info(
        context,
        'Tick some guests, or choose a ceremony to invite.',
      );
      return;
    }
    setState(() => _preparing = true);
    try {
      final batch = await widget.api.prepareWhatsappSends(
        widget.cardId,
        guestIds: _checked.toList(),
        eventId: _ceremony,
        pageIds: _pageIds,
        message: _message.text.trim(),
      );
      if (!mounted) return;
      if (batch.queue.isEmpty) {
        AppSnackbar.info(
          context,
          batch.skipped.isNotEmpty
              ? 'None of those guests have a usable phone number. Add numbers '
                    'on your guest list and try again.'
              : 'There is nobody to send to.',
          title: 'No WhatsApp numbers',
        );
        return;
      }
      setState(() => _queue = batch);
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _emailSelected() async {
    if (!_ensureCards()) return;
    final selected = _guests.where((g) => _checked.contains(g.id)).toList();
    final withEmail = selected.where((g) => g.hasEmail).length;
    if (withEmail == 0) {
      AppSnackbar.info(
        context,
        'None of the selected guests have an email address.',
      );
      return;
    }
    final confirmed = await ConfirmPopup.show(
      context,
      title: 'Email your invitation?',
      message:
          'We will email $withEmail ${withEmail == 1 ? 'guest' : 'guests'} '
          'their personal link from HappyWedz.',
      confirmLabel: 'Send',
      icon: Icons.send_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _sending = true);
    try {
      final result = await widget.api.sendGuestEmails(
        widget.cardId,
        guestIds: [for (final g in selected) g.id],
        pageIds: _pageIds,
        message: _message.text.trim(),
        eventId: _ceremony,
      );
      if (!mounted) return;
      AppSnackbar.success(
        context,
        'Sent to ${result.sent} ${result.sent == 1 ? 'guest' : 'guests'}.'
        '${result.skipped > 0 ? ' ${result.skipped} skipped (no email address or sending failed).' : ''}',
      );
      setState(_checked.clear);
      _loadSends();
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xxl),
        child: AppLoader(),
      );
    }
    if (_error != null) {
      return ErrorState(
        compact: true,
        title: "Couldn't load your guest list",
        message: _error,
        onRetry: _load,
      );
    }
    if (_guests.isEmpty) {
      return const EmptyState(
        compact: true,
        icon: Icons.people_outline_rounded,
        title: 'Your guest list is empty',
        message:
            'Add guests with their phone numbers and emails in your '
            'Guest List, then send each of them a personal invitation from '
            'here.',
      );
    }

    final queue = _queue;
    if (queue != null) {
      return EinviteWhatsappQueueView(
        api: widget.api,
        cardId: widget.cardId,
        batch: queue,
        onProgress: _loadSends,
        onClose: () {
          setState(() {
            _queue = null;
            _checked.clear();
          });
          _loadSends();
        },
      );
    }

    final visible = _visible;
    final allVisibleChecked =
        visible.isNotEmpty && visible.every((g) => _checked.contains(g.id));
    final event = _selectedEvent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Each guest gets a personal link. When they reply, their status in '
          'your guest list updates too.',
          style: AppText.bodySm.copyWith(color: AppColors.textSecondary),
        ),
        if (widget.pages.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Cards to send', style: AppText.labelSm),
          const SizedBox(height: AppSpacing.sm),
          EinviteCardPicker(
            pages: widget.pages,
            selected: _cards,
            onChanged: (v) => setState(() => _cards = v),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (_events.isNotEmpty)
              _Dropdown<int?>(
                value: _ceremony,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('All ceremonies'),
                  ),
                  for (final e in _events)
                    DropdownMenuItem(value: e.id, child: Text(e.name)),
                ],
                onChanged: (v) => setState(() {
                  _ceremony = v;
                  _checked.clear();
                }),
              ),
            _Dropdown<String>(
              value: _group,
              items: [
                const DropdownMenuItem(value: '', child: Text('All groups')),
                for (final g in _groups)
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (v) => setState(() => _group = v ?? ''),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _search,
          decoration: const InputDecoration(
            isDense: true,
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Search guests',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.md),
        // A Material (not a decorated box) so the list tiles' ink shows.
        Material(
          color: AppColors.surface,
          clipBehavior: Clip.antiAlias,
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.rMd,
            side: BorderSide(color: AppColors.border),
          ),
          child: Column(
            children: [
              CheckboxListTile(
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: allVisibleChecked,
                onChanged: visible.isEmpty
                    ? null
                    : (_) => setState(() {
                        if (allVisibleChecked) {
                          _checked.removeAll(visible.map((g) => g.id));
                        } else {
                          _checked.addAll(visible.map((g) => g.id));
                        }
                      }),
                title: Text(
                  '${visible.length} ${visible.length == 1 ? 'guest' : 'guests'}',
                  style: AppText.labelSm,
                ),
                secondary: Text(
                  '${_checked.length} selected',
                  style: AppText.caption,
                ),
              ),
              const Divider(height: 1),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text('No guests match.', style: AppText.caption),
                ),
              for (final guest in visible) _guestRow(guest),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        EinvitePanel(
          title: 'Send on WhatsApp${event != null ? ' - ${event.name}' : ''}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${_checked.isNotEmpty
                    ? '${_checked.length} ${_checked.length == 1 ? 'guest' : 'guests'} ticked.'
                    : event != null
                    ? 'Everybody invited to your ${event.name}.'
                    : 'Tick some guests, or choose a ceremony above.'} '
                'We line them up one at a time with the message already '
                'written, and keep your place as you go - so you can stop '
                'halfway and pick it up tomorrow.',
                style: AppText.caption,
              ),
              const SizedBox(height: AppSpacing.md),
              PremiumButton(
                label: _preparing
                    ? 'Getting the list ready...'
                    : 'Start WhatsApp invitations',
                icon: Icons.chat_rounded,
                size: PremiumButtonSize.medium,
                isLoading: _preparing,
                enabled:
                    !_preparing && (_checked.isNotEmpty || _ceremony != null),
                onPressed: _startWhatsapp,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        EinvitePanel(
          title: 'Email selected guests',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "We'll email each selected guest their personal link from "
                'HappyWedz.',
                style: AppText.caption,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _message,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Add a personal message (optional)',
                  counterText: '',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              PremiumButton(
                label: _sending
                    ? 'Sending...'
                    : 'Email ${_checked.isEmpty ? '' : '${_checked.length} '}selected',
                icon: Icons.send_rounded,
                variant: PremiumButtonVariant.outlined,
                size: PremiumButtonSize.medium,
                isLoading: _sending,
                enabled: !_sending && _checked.isNotEmpty,
                onPressed: _emailSelected,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _guestRow(EinviteGuest guest) {
    final busy = _busyGuestId == guest.id;
    final contact = [
      guest.group,
      guest.phone,
      guest.email,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            value: _checked.contains(guest.id),
            onChanged: (_) => setState(() {
              if (!_checked.remove(guest.id)) _checked.add(guest.id);
            }),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(guest.name, style: AppText.bodyStrong),
                    if (_sentGuestIds.contains(guest.id))
                      const EinviteStatusPill(
                        '✓ Sent',
                        color: AppColors.successDark,
                      ),
                    if (guest.status.isNotEmpty)
                      EinviteStatusPill.status(guest.status),
                  ],
                ),
                Text(
                  contact.isEmpty ? 'No contact details' : contact,
                  style: AppText.caption,
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    EinviteChipButton(
                      label: 'WhatsApp',
                      icon: Icons.chat_rounded,
                      color: AppColors.successDark,
                      tooltip: guest.hasWhatsapp
                          ? 'Open WhatsApp with the message ready'
                          : 'Add a phone number in your guest list',
                      onPressed: busy || !guest.hasWhatsapp
                          ? null
                          : () => _sendWhatsApp(guest),
                    ),
                    EinviteChipButton(
                      label: 'Email',
                      icon: Icons.email_outlined,
                      onPressed: busy || !guest.hasEmail
                          ? null
                          : () => _sendEmail(guest),
                    ),
                    EinviteChipButton(
                      label: '',
                      icon: Icons.copy_rounded,
                      tooltip: "Copy this guest's link",
                      onPressed: busy ? null : () => _copyLink(guest),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.rSm,
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          items: items,
          onChanged: onChanged,
          style: AppText.body,
        ),
      ),
    );
  }
}
