/// "RSVPs" — port of the website's `share/RsvpTab.jsx`: the replies from
/// everyone the invitation was shared with (`GET /cards/:id/rsvps`), with
/// the totals, per-ceremony headcounts and an answer filter.
library;

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../data/einvite_api.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_widgets.dart';

class EinviteRsvpTab extends StatefulWidget {
  const EinviteRsvpTab({
    super.key,
    required this.api,
    required this.cardId,
    required this.pages,
    this.onCount,
    this.refreshSignal = 0,
  });

  final EinviteApi api;
  final String cardId;
  final List<EinvitePage> pages;

  /// Reports the number of replies, for the tab's badge.
  final ValueChanged<int>? onCount;

  /// Bumped by the share screen when this tab is shown again or pulled to
  /// refresh (the website remounts the tab on every switch and refetches).
  final int refreshSignal;

  @override
  State<EinviteRsvpTab> createState() => _EinviteRsvpTabState();
}

class _EinviteRsvpTabState extends State<EinviteRsvpTab> {
  EinviteRsvpReport? _data;
  bool _loading = true;
  String? _error;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant EinviteRsvpTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal && !_loading) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.getRsvps(widget.cardId);
      if (!mounted) return;
      setState(() => _data = data);
      widget.onCount?.call(data.responses);
    } on EinviteApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _eventName(String id) {
    final index = widget.pages.indexWhere((p) => p.id == id);
    return index >= 0 ? einvitePageTitle(widget.pages[index], index) : null;
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_loading && data == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xxl),
        child: AppLoader(),
      );
    }
    if (_error != null) {
      return ErrorState(
        compact: true,
        title: "Couldn't load replies",
        message: _error,
        onRetry: _load,
      );
    }
    final summary = data ?? const EinviteRsvpReport();
    final rows = summary.rsvps
        .where((r) => _filter == 'all' || r.attending == _filter)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                "Replies from everyone you've shared the invitation with.",
                style: AppText.bodySm.copyWith(color: AppColors.textSecondary),
              ),
            ),
            EinviteChipButton(
              label: _loading ? 'Refreshing' : 'Refresh',
              icon: Icons.refresh_rounded,
              onPressed: _loading ? null : _load,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            _stat(
              '${summary.yes}',
              'Attending',
              '${summary.headcount} ${summary.headcount == 1 ? 'person' : 'people'}',
            ),
            _stat('${summary.maybe}', 'Maybe'),
            _stat('${summary.no}', 'Not attending'),
            _stat('${summary.responses}', 'Replies'),
          ],
        ),
        if (widget.pages.length > 1 && summary.events.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          EinvitePanel(
            child: Column(
              children: [
                for (final e in summary.events)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xxs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _eventName(e.id) ?? e.name,
                            style: AppText.body,
                          ),
                        ),
                        Text(
                          '${e.headcount} ${e.headcount == 1 ? 'person' : 'people'}',
                          style: AppText.bodyStrong,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final f in const [
              ['all', 'All'],
              ['yes', 'Attending'],
              ['maybe', 'Maybe'],
              ['no', 'Not attending'],
            ])
              ChoiceChip(
                label: Text(f[1]),
                selected: _filter == f[0],
                onSelected: (_) => setState(() => _filter = f[0]),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Text(
              summary.responses == 0
                  ? 'No replies yet. Share your invitation to start collecting RSVPs.'
                  : 'No replies in this list.',
              textAlign: TextAlign.center,
              style: AppText.caption,
            ),
          )
        else
          for (final r in rows) _row(r),
      ],
    );
  }

  Widget _stat(String value, String label, [String? sub]) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.blush,
          borderRadius: AppRadii.rSm,
        ),
        child: Column(
          children: [
            Text(value, style: AppText.sectionTitle),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppText.caption,
              maxLines: 2,
            ),
            if (sub != null) Text(sub, style: AppText.caption),
          ],
        ),
      ),
    );
  }

  Widget _row(EinviteRsvp r) {
    final events = [
      for (final id in r.events)
        if (_eventName(id) != null) _eventName(id)!,
    ];
    final details = [
      if (r.attending != 'no')
        '${r.guestCount} ${r.guestCount == 1 ? 'person' : 'people'}',
      if (r.attending != 'no' && widget.pages.length > 1 && events.isNotEmpty)
        events.join(', '),
      r.phone,
      r.email,
      if (r.linkLabel.isNotEmpty) 'via ${r.linkLabel}',
    ].where((s) => s.isNotEmpty).join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.rMd,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(r.guestName, style: AppText.bodyStrong),
                    EinviteStatusPill.status(
                      ['yes', 'no', 'maybe'].contains(r.attending)
                          ? r.attending
                          : 'maybe',
                    ),
                  ],
                ),
              ),
              Text(einviteFormatDate(r.updatedAt), style: AppText.caption),
            ],
          ),
          if (details.isNotEmpty) Text(details, style: AppText.caption),
          if (r.message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                '“${r.message}”',
                style: AppText.bodySm.copyWith(fontStyle: FontStyle.italic),
              ),
            ),
        ],
      ),
    );
  }
}
