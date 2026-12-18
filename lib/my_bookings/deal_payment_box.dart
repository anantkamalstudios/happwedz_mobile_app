import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/core.dart';
import 'bookings_api.dart';
import 'quotation_deal.dart';
import 'quotation_deal_ui.dart';

/// Paying the vendor directly — a port of the web's `DealPaymentBox.jsx`.
///
/// The vendor's bank and UPI details are released by the server only once
/// the quotation has been accepted, so before that this just says so. After
/// paying, the couple records it here and the vendor confirms it against
/// their own account — nobody else can.
///
/// There is no Razorpay step: HappyWedz does not hold this money. The web
/// sends the couple to the vendor's UPI handle / QR / bank account and then
/// records a "claim" for the vendor to confirm, and so does this.
class DealPaymentBox extends StatefulWidget {
  const DealPaymentBox({super.key, required this.requestId, this.onChanged});

  final Object requestId;
  final Future<void> Function()? onChanged;

  @override
  State<DealPaymentBox> createState() => _DealPaymentBoxState();
}

class _DealPaymentBoxState extends State<DealPaymentBox> {
  DealPaymentDetails? _data;
  bool _loading = true;
  String _notYet = '';
  String _loadError = '';
  bool _showForm = false;
  bool _sending = false;
  bool _qrBroken = false;
  String _method = 'bank_transfer';

  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DealPaymentBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.requestId != widget.requestId) _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = '';
      _notYet = '';
    });
    try {
      final data = await BookingsApi.dealPaymentDetails(widget.requestId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _qrBroken = false;
        // Prefill with the agreed price, never over what was typed.
        if (data.hasAmountDue && _amount.text.isEmpty) {
          _amount.text = dealPlainAmount(data.amountDue);
        }
      });
    } on DealPaymentNotReady catch (e) {
      if (!mounted) return;
      setState(() {
        _notYet = e.message;
        _data = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _loadError = dealErrorText(
          e,
          'Could not load the payment details. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) AppSnackbar.success(context, '$label copied');
  }

  Future<void> _openUpi(DealPaymentDetails data) async {
    final link = dealUpiLink(
      data.payoutDetails.upiId,
      data.vendorName,
      data.payNow,
    );
    var opened = false;
    try {
      opened = await launchUrl(link, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      AppSnackbar.warning(
        context,
        'No UPI app could be opened. Copy the UPI ID into your UPI app '
        'instead.',
        title: 'No UPI app found',
      );
    }
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    final parsed = parseDealAmount(_amount.text);
    if (parsed.check == DealAmountCheck.missing) {
      AppSnackbar.info(
        context,
        'Type what you paid.',
        title: 'Enter an amount',
      );
      return;
    }
    if (parsed.check == DealAmountCheck.tooLarge) {
      AppSnackbar.info(
        context,
        'That amount looks like a typing slip.',
        title: 'Check that figure',
      );
      return;
    }

    setState(() => _sending = true);
    try {
      final message = await BookingsApi.claimDealPayment(
        widget.requestId,
        amount: dealWireAmount(parsed.value!),
        method: _method,
        reference: _reference.text.trim(),
        note: _note.text.trim(),
      );
      _reference.clear();
      _note.clear();
      if (mounted) setState(() => _showForm = false);
      if (mounted) {
        AppSnackbar.success(
          context,
          message ??
              'The vendor has been asked to confirm it against their account.',
          title: 'Noted',
        );
      }
      // The card answers onChanged by remounting this box, which reloads it.
      final onChanged = widget.onChanged;
      if (onChanged == null) {
        await _load();
      } else {
        await onChanged();
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          context,
          dealErrorText(e, 'Something went wrong. Please try again.'),
          title: 'Could not record it',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return DealBox(
      title: 'Paying the vendor',
      children: [
        if (_loading)
          const DealLoading()
        else ...[
          if (_notYet.isNotEmpty) DealNote(_notYet),
          if (_loadError.isNotEmpty)
            DealLoadError(message: _loadError, onRetry: _load),
          if (data != null) ..._details(data),
        ],
      ],
    );
  }

  List<Widget> _details(DealPaymentDetails data) {
    final details = data.payoutDetails;
    final pending = data.pending;
    return [
      if (data.summary != null) DealNote(data.summary!),
      if (!data.hasPayoutDetails)
        DealNote(
          '${data.vendorName.isEmpty ? 'This vendor' : data.vendorName} has '
          'not added their payment details yet. Please contact them directly '
          'to arrange payment.',
        ),
      if (data.hasPayoutDetails) _payoutCard(data, details),
      for (final claim in data.claims) _claim(claim),
      if (data.showClaimButton(formOpen: _showForm))
        dealGhostButton(
          label: 'I have paid — tell the vendor',
          icon: Icons.task_alt_rounded,
          onPressed: () => setState(() => _showForm = true),
        ),
      if (pending != null)
        const DealNote(
          'The vendor has been asked to confirm the payment above. You can '
          'record another once they have.',
        ),
      if (data.showClaimForm(formOpen: _showForm)) _form(),
    ];
  }

  Widget _payoutCard(DealPaymentDetails data, PayoutDetails details) {
    final settled = data.settled;
    final sections = <Widget>[
      if (details.upiId.isNotEmpty)
        _section(
          label: 'UPI',
          children: [
            SelectableText(
              details.upiId,
              style: AppText.bodyStrong.copyWith(color: AppColors.textPrimary),
            ),
            DealActions(
              children: [
                // The web hides this on a computer, where nothing handles
                // upi://. The app always runs on a phone.
                if (!settled)
                  dealPrimaryButton(
                    label: 'Pay ${dealRupees(data.payNow)} by UPI',
                    icon: Icons.account_balance_wallet_outlined,
                    onPressed: () => _openUpi(data),
                  ),
                if (settled)
                  dealPrimaryButton(
                    label: 'Copy UPI ID',
                    icon: Icons.copy_rounded,
                    onPressed: () => _copy(details.upiId, 'UPI ID'),
                  )
                else
                  dealGhostButton(
                    label: 'Copy UPI ID',
                    icon: Icons.copy_rounded,
                    onPressed: () => _copy(details.upiId, 'UPI ID'),
                  ),
              ],
            ),
            if (!settled)
              const DealNote(
                'The Pay button opens your UPI app with the amount already '
                'filled in.',
              ),
          ],
        ),
      if (details.qrImage.isNotEmpty && !_qrBroken && !settled)
        _section(
          label: 'Scan to pay',
          children: [
            ClipRRect(
              borderRadius: AppRadii.rSm,
              child: Image.network(
                details.qrImage,
                width: 160,
                height: 160,
                fit: BoxFit.contain,
                semanticLabel:
                    '${data.vendorName.isEmpty ? 'Vendor' : data.vendorName} '
                    'payment QR',
                // The web drops a QR that fails to load rather than showing
                // a broken image.
                errorBuilder: (context, error, stack) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_qrBroken) {
                      setState(() => _qrBroken = true);
                    }
                  });
                  return const SizedBox.shrink();
                },
              ),
            ),
          ],
        ),
      if (details.hasBank)
        _section(
          label: 'Bank transfer',
          children: [
            if (details.accountName.isNotEmpty)
              _bankRow('Name', details.accountName),
            if (details.bankName.isNotEmpty) _bankRow('Bank', details.bankName),
            _bankRow('Account', details.accountNumber),
            _bankRow('IFSC', details.ifsc),
            DealActions(
              children: [
                dealGhostButton(
                  label: 'Copy bank details',
                  icon: Icons.copy_rounded,
                  onPressed: () => _copy(details.bankText, 'Bank details'),
                ),
              ],
            ),
          ],
        ),
    ];

    return DealRound(
      children: [
        if (details.instructions.isNotEmpty) DealMessage(details.instructions),
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0 || details.instructions.isNotEmpty)
            const Divider(height: AppSpacing.sm, color: AppColors.blushDeep),
          sections[i],
        ],
        const DealNote(
          'You pay the vendor directly. HappyWedz does not hold this money, '
          'so please check the details above against what the vendor has '
          'told you before sending anything.',
        ),
      ],
    );
  }

  Widget _section({required String label, required List<Widget> children}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DealLabel(label),
        const SizedBox(height: AppSpacing.xs),
        ...children,
      ],
    );
  }

  Widget _bankRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: AppText.caption.copyWith(color: AppColors.textTertiary),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: AppText.bodySm.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _claim(PaymentClaim claim) {
    final badge = claim.badge;
    return DealRound(
      children: [
        DealRoundHead(title: claim.title, badge: badge.text, tone: badge.tone),
        if (claim.reference.isNotEmpty)
          DealNote('Reference: ${claim.reference}'),
        if (claim.note.isNotEmpty) DealMessage(claim.note),
        if (claim.vendorNote.isNotEmpty)
          DealMessage(claim.vendorNote, from: 'Vendor said:', tinted: true),
      ],
    );
  }

  Widget _form() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          controller: _amount,
          label: 'How much did you pay? (₹)',
          fillColor: AppColors.surface,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          textInputAction: TextInputAction.next,
          enabled: !_sending,
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs, left: 2),
          child: Text(
            'How did you pay?',
            style: AppText.formLabel.copyWith(color: AppColors.textSecondary),
          ),
        ),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final option in const [
              (value: 'bank_transfer', label: 'Bank transfer'),
              (value: 'upi', label: 'UPI'),
            ])
              ChoiceChip(
                label: Text(option.label),
                selected: _method == option.value,
                selectedColor: AppColors.pinkSurface,
                backgroundColor: AppColors.surface,
                side: BorderSide(
                  color: _method == option.value
                      ? AppColors.primary
                      : AppColors.divider,
                ),
                labelStyle: AppText.bodySm.copyWith(
                  color: _method == option.value
                      ? AppColors.primaryDeep
                      : AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                showCheckmark: false,
                onSelected: _sending
                    ? null
                    : (_) => setState(() => _method = option.value),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        AppTextField(
          controller: _reference,
          label: 'Reference number (optional, but it helps them find it)',
          hint: 'UTR, UPI transaction ID or cheque number',
          fillColor: AppColors.surface,
          textInputAction: TextInputAction.next,
          enabled: !_sending,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppTextField(
          controller: _note,
          label: 'A note for the vendor (optional)',
          hint: 'e.g. This is the booking deposit.',
          fillColor: AppColors.surface,
          minLines: 2,
          maxLines: 4,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          enabled: !_sending,
        ),
        DealActions(
          children: [
            dealPrimaryButton(
              label: _sending ? 'Sending…' : 'Tell the vendor',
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
