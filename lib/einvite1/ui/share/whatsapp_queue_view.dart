/// Working through a WhatsApp invitation list, one guest at a time — port of
/// the website's `share/WhatsappQueue.jsx`.
///
/// One tap per guest on purpose (the web explains why): the invitation must
/// come from the couple's own number, so WhatsApp opens with the message
/// written and they press send. Each guest is then ticked off on the server
/// (`mark-sent`), so the couple can stop and pick it up another day.
library;

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../data/einvite_api.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_widgets.dart';

class EinviteWhatsappQueueView extends StatefulWidget {
  const EinviteWhatsappQueueView({
    super.key,
    required this.api,
    required this.cardId,
    required this.batch,
    required this.onClose,
    this.onProgress,
  });

  final EinviteApi api;
  final String cardId;
  final EinviteWhatsappBatch batch;
  final VoidCallback onClose;
  final VoidCallback? onProgress;

  @override
  State<EinviteWhatsappQueueView> createState() =>
      _EinviteWhatsappQueueViewState();
}

class _EinviteWhatsappQueueViewState extends State<EinviteWhatsappQueueView> {
  /// Seeded from the server so the couple resumes rather than restarts.
  late final Set<int> _sent = {
    for (final item in widget.batch.queue)
      if (item.alreadySent) item.guestId,
  };

  /// Passed over in this sitting only — deliberately not saved.
  final Set<int> _skippedNow = {};
  bool _busy = false;

  List<EinviteWhatsappItem> get _queue => widget.batch.queue;

  List<EinviteWhatsappItem> get _remaining => [
    for (final item in _queue)
      if (!_sent.contains(item.guestId) && !_skippedNow.contains(item.guestId))
        item,
  ];

  int get _doneCount => _queue.where((i) => _sent.contains(i.guestId)).length;

  Future<void> _record(int guestId) async {
    // Optimistic: the message is already open and the couple is reading a
    // name, not waiting on us.
    setState(() => _sent.add(guestId));
    try {
      await widget.api.markInvitesSent(
        widget.cardId,
        guestIds: [guestId],
        channel: 'whatsapp',
        eventId: widget.batch.event?.id,
      );
      widget.onProgress?.call();
    } on EinviteApiException {
      if (!mounted) return;
      setState(() => _sent.remove(guestId));
      AppSnackbar.warning(
        context,
        "The message is open, so do send it. We just couldn't tick this "
        'guest off - check your connection, or you may be offered them again.',
        title: "Couldn't save your place",
      );
    }
  }

  Future<void> _open(EinviteWhatsappItem item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final uri = Uri.tryParse(item.waUrl);
      final opened = uri != null && await einviteLaunch(uri);
      if (!opened) {
        if (mounted)
          AppSnackbar.error(context, 'WhatsApp could not be opened.');
        return;
      }
      await _record(item.guestId);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _queue.length;
    final done = _doneCount;
    final current = _remaining.isEmpty ? null : _remaining.first;
    final event = widget.batch.event;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event != null
                        ? 'Invite your ${event.name} guests on WhatsApp'
                        : 'Invite your guests on WhatsApp',
                    style: AppText.cardTitle,
                  ),
                  Text(
                    '$done of $total done'
                    '${_skippedNow.isNotEmpty ? ' · ${_skippedNow.length} skipped for now' : ''}',
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
            EinviteChipButton(
              label: 'Close',
              icon: Icons.close_rounded,
              onPressed: widget.onClose,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: AppRadii.rPill,
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : done / total,
            minHeight: 6,
            backgroundColor: AppColors.divider,
            color: AppColors.success,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (current != null)
          EinvitePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  current.name.isEmpty ? 'Guest' : current.name,
                  style: AppText.sectionTitle,
                ),
                Text('+${current.waNumber}', style: AppText.caption),
                if (current.sendCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      'Already sent ${current.sendCount == 1 ? 'once' : '${current.sendCount} times'}',
                      style: AppText.caption.copyWith(color: AppColors.warning),
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: AppRadii.rSm,
                  ),
                  child: Text(current.text, style: AppText.bodySm),
                ),
                const SizedBox(height: AppSpacing.md),
                PremiumButton(
                  label: _busy ? 'Opening...' : 'Open WhatsApp & send',
                  icon: Icons.chat_rounded,
                  size: PremiumButtonSize.medium,
                  enabled: !_busy,
                  onPressed: () => _open(current),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    EinviteChipButton(
                      label: 'Copy message',
                      icon: Icons.copy_rounded,
                      onPressed: () => einviteCopy(
                        context,
                        current.text,
                        'Message copied. Paste it into WhatsApp.',
                      ),
                    ),
                    EinviteChipButton(
                      label: 'Skip',
                      icon: Icons.chevron_right_rounded,
                      onPressed: () =>
                          setState(() => _skippedNow.add(current.guestId)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'WhatsApp opens with the message written. Press send there, '
                  'and we tick ${current.name.isEmpty ? 'this guest' : current.name} '
                  'off here.',
                  style: AppText.caption,
                ),
              ],
            ),
          )
        else
          EinvitePanel(
            child: done == total && total > 0
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("That's everybody", style: AppText.sectionTitle),
                      Text(
                        'All $total ${total == 1 ? 'guest' : 'guests'} on this '
                        'list have had their invitation. Come back here any '
                        'time to see who has been sent to.',
                        style: AppText.bodySm,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nobody left in the queue',
                        style: AppText.sectionTitle,
                      ),
                      Text(
                        '$done sent, ${_skippedNow.length} skipped. The skipped '
                        'ones are not recorded, so they will be waiting here '
                        'next time.',
                        style: AppText.bodySm,
                      ),
                    ],
                  ),
          ),
        if (_skippedNow.isNotEmpty)
          _ListSection(
            title: 'Skipped for now',
            rows: [
              for (final item in _queue)
                if (_skippedNow.contains(item.guestId))
                  _row(
                    item.name,
                    EinviteChipButton(
                      label: 'Put back',
                      onPressed: () =>
                          setState(() => _skippedNow.remove(item.guestId)),
                    ),
                  ),
            ],
          ),
        if (widget.batch.skipped.isNotEmpty)
          _ListSection(
            title:
                "Can't send to ${widget.batch.skipped.length} "
                "${widget.batch.skipped.length == 1 ? 'guest' : 'guests'}",
            footer:
                'Add their numbers to your guest list and open this again '
                '- they are counted in your total but nobody has invited them.',
            rows: [
              for (final item in widget.batch.skipped)
                _row(
                  item.name,
                  Flexible(
                    child: Text(
                      item.reason,
                      textAlign: TextAlign.end,
                      style: AppText.caption,
                    ),
                  ),
                ),
            ],
          ),
        if (done > 0)
          _ListSection(
            title: 'Sent ($done)',
            rows: [
              for (final item in _queue)
                if (_sent.contains(item.guestId))
                  _row(
                    item.name,
                    EinviteChipButton(
                      label: 'Send again',
                      icon: Icons.chat_rounded,
                      onPressed: _busy ? null : () => _open(item),
                    ),
                    sent: true,
                  ),
            ],
          ),
      ],
    );
  }

  Widget _row(String name, Widget trailing, {bool sent = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          if (sent)
            const Padding(
              padding: EdgeInsets.only(right: AppSpacing.xs),
              child: Icon(
                Icons.check_rounded,
                size: 16,
                color: AppColors.successDark,
              ),
            ),
          Expanded(
            child: Text(
              name.isEmpty ? 'Guest' : name,
              style: AppText.body,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

class _ListSection extends StatelessWidget {
  const _ListSection({required this.title, required this.rows, this.footer});

  final String title;
  final List<Widget> rows;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: EinvitePanel(
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...rows,
            if (footer != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(footer!, style: AppText.caption),
              ),
          ],
        ),
      ),
    );
  }
}
