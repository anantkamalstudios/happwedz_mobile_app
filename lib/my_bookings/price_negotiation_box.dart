import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/core.dart';
import 'bookings_api.dart';
import 'quotation_deal.dart';
import 'quotation_deal_ui.dart';

/// The couple's half of the price conversation on one quotation — a port of
/// the web's `PriceNegotiationBox.jsx`.
///
/// Shown inside the expanded quotation card: the vendor's quote, any price
/// the couple has offered, and the vendor's reply. A vendor who has not
/// quoted yet has nothing to negotiate against, so the form only appears once
/// a quote is on record.
class PriceNegotiationBox extends StatefulWidget {
  const PriceNegotiationBox({
    super.key,
    required this.requestId,
    required this.quotePrice,
    required this.status,
    this.onChanged,
  });

  final Object requestId;
  final Object? quotePrice;

  /// The quotation's raw status (`pending`, `accepted`, `booked` …).
  final Object? status;

  /// After a change the quotation itself may have moved (an accepted vendor
  /// price becomes the quote), so the card refetches it.
  final Future<void> Function()? onChanged;

  @override
  State<PriceNegotiationBox> createState() => _PriceNegotiationBoxState();
}

class _PriceNegotiationBoxState extends State<PriceNegotiationBox> {
  List<NegotiationRound> _rounds = const [];
  bool _loading = true;
  String _loadError = '';
  bool _showForm = false;
  bool _sending = false;
  Object? _busyRound;

  final _amount = TextEditingController();
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PriceNegotiationBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.requestId != widget.requestId) _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = '';
    });
    try {
      final rounds = await BookingsApi.negotiationRounds(widget.requestId);
      if (!mounted) return;
      setState(() => _rounds = rounds);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _loadError = dealErrorText(
          e,
          'Could not load the price conversation. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The web reloads the rounds, then calls `onChanged`. The card answers
  /// `onChanged` by remounting this box, which reloads it anyway, so the
  /// rounds are only fetched here when nobody is listening.
  Future<void> _changed() async {
    final onChanged = widget.onChanged;
    if (onChanged == null) return _load();
    await onChanged();
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    final parsed = parseDealAmount(_amount.text);
    if (parsed.check == DealAmountCheck.missing) {
      AppSnackbar.info(
        context,
        'Type the amount you would like to offer.',
        title: 'Enter a price',
      );
      return;
    }
    if (parsed.check == DealAmountCheck.tooLarge) {
      AppSnackbar.info(
        context,
        'That amount looks like a typing slip. Please check it.',
        title: 'Check that figure',
      );
      return;
    }

    setState(() => _sending = true);
    try {
      await BookingsApi.proposePrice(
        widget.requestId,
        amount: dealWireAmount(parsed.value!),
        message: _message.text.trim(),
      );
      _amount.clear();
      _message.clear();
      if (mounted) setState(() => _showForm = false);
      if (mounted) {
        AppSnackbar.success(
          context,
          'The vendor has been told. You will get an email when they reply.',
          title: 'Price sent',
        );
      }
      await _changed();
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          context,
          dealErrorText(
            e,
            'Something went wrong sending your price. Please try again.',
          ),
          title: 'Could not send',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _respond(NegotiationRound round, String action) async {
    final accept = action == 'accept';
    final ok = await ConfirmPopup.show(
      context,
      title: accept
          ? 'Accept ${dealRupees(round.amount)}?'
          : 'Decline this price?',
      message: accept
          ? 'This becomes the price on your quotation, and you can confirm '
                'the booking.'
          : 'The vendor will be told. You can still offer your own price '
                'afterwards.',
      confirmLabel: accept ? 'Yes, accept' : 'Yes, decline',
      cancelLabel: 'Not yet',
      icon: accept ? Icons.handshake_outlined : Icons.do_not_disturb_rounded,
      danger: !accept,
    );
    if (!ok || !mounted || round.id == null) return;

    setState(() => _busyRound = round.id);
    try {
      final message = await BookingsApi.respondToVendorPrice(
        widget.requestId,
        round.id!,
        action,
      );
      if (mounted) {
        AppSnackbar.success(
          context,
          // The web shows the server's message or nothing; a snackbar needs
          // a body, so the fallback repeats what the confirm dialog said.
          message ??
              (accept
                  ? 'This is now the price on your quotation.'
                  : 'The vendor has been told.'),
          title: accept ? 'Price accepted' : 'Price declined',
        );
      }
      await _changed();
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          context,
          dealErrorText(e, 'Something went wrong. Please try again.'),
          title: 'Could not send',
        );
      }
    } finally {
      if (mounted) setState(() => _busyRound = null);
    }
  }

  Future<void> _withdraw(NegotiationRound round) async {
    final ok = await ConfirmPopup.show(
      context,
      title: 'Withdraw this price?',
      message:
          'The vendor will no longer see it, and you can send a different '
          'figure.',
      confirmLabel: 'Yes, withdraw',
      cancelLabel: 'Keep it',
      icon: Icons.undo_rounded,
      danger: true,
    );
    if (!ok || !mounted || round.id == null) return;

    setState(() => _busyRound = round.id);
    try {
      await BookingsApi.withdrawOffer(widget.requestId, round.id!);
      await _changed();
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          context,
          dealErrorText(e, 'Something went wrong. Please try again.'),
          title: 'Could not withdraw',
        );
      }
    } finally {
      if (mounted) setState(() => _busyRound = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = NegotiationView(
      rounds: _rounds,
      quotePrice: widget.quotePrice,
      status: widget.status,
    );

    return DealBox(
      title: 'Price Conversation',
      children: [
        if (_loading)
          const DealLoading()
        else if (_loadError.isNotEmpty)
          DealLoadError(message: _loadError, onRetry: _load)
        else ...[
          if (_rounds.isEmpty)
            DealNote(
              view.hasQuote
                  ? 'The vendor has quoted ${dealRupees(widget.quotePrice)}. '
                        'If that does not fit your budget, you can offer your '
                        'own price.'
                  : 'The vendor has not sent a quote yet. Once they do, you '
                        'can offer your own price.',
            ),
          for (final round in _rounds) _round(view, round),
          if (view.showOfferButton(formOpen: _showForm))
            dealGhostButton(
              label: 'Offer your price',
              icon: Icons.currency_rupee_rounded,
              onPressed: () => setState(() => _showForm = true),
            ),
          if (view.showForm(formOpen: _showForm)) _form(),
          if (view.showWithdrawHint)
            const DealNote(
              'Withdraw the price above if you want to offer a different '
              'figure.',
            ),
        ],
      ],
    );
  }

  Widget _round(NegotiationView view, NegotiationRound round) {
    final badge = round.badge;
    final busy = _busyRound != null && _busyRound == round.id;
    return DealRound(
      children: [
        DealRoundHead(
          title:
              '${round.fromVendor ? 'Vendor offered' : 'You offered'} '
              '${dealRupees(round.amount)}',
          badge: badge.text,
          tone: badge.tone,
        ),
        if (round.message.isNotEmpty)
          DealMessage(round.message, tinted: round.fromVendor),
        if (round.showsResponse)
          DealMessage(
            round.responseMessage,
            from: round.fromVendor ? 'You replied:' : 'Vendor replied:',
            tinted: !round.fromVendor,
          ),
        if (view.showVendorActions(round))
          DealActions(
            children: [
              dealPrimaryButton(
                label: 'Accept ${dealRupees(round.amount)}',
                icon: Icons.check_rounded,
                onPressed: busy ? null : () => _respond(round, 'accept'),
              ),
              dealGhostButton(
                label: 'Offer another price',
                onPressed: busy ? null : () => setState(() => _showForm = true),
              ),
              dealGhostButton(
                label: 'Decline',
                onPressed: busy ? null : () => _respond(round, 'decline'),
              ),
            ],
          ),
        if (round.status == 'accepted')
          const DealNote(
            'This is now the price on your quotation. Go ahead and confirm '
            'the booking.',
          ),
        if (view.showWithdraw(round))
          dealGhostButton(
            label: busy ? 'Withdrawing…' : 'Withdraw',
            icon: Icons.undo_rounded,
            onPressed: busy ? null : () => _withdraw(round),
          ),
      ],
    );
  }

  Widget _form() {
    final hint = NegotiationView.offerHint(widget.quotePrice);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          controller: _amount,
          label: 'Your price (₹)',
          hint: hint.isEmpty ? null : hint,
          fillColor: AppColors.surface,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          textInputAction: TextInputAction.next,
          enabled: !_sending,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppTextField(
          controller: _message,
          label: 'A note for the vendor (optional)',
          hint: 'e.g. This is the budget we have set aside for photography.',
          fillColor: AppColors.surface,
          minLines: 3,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          enabled: !_sending,
        ),
        DealActions(
          children: [
            dealPrimaryButton(
              label: _sending ? 'Sending…' : 'Send price',
              icon: Icons.send_rounded,
              onPressed: _sending ? null : _send,
            ),
            dealGhostButton(
              label: 'Cancel',
              onPressed: _sending
                  ? null
                  : () => setState(() => _showForm = false),
            ),
          ],
        ),
      ],
    );
  }
}
