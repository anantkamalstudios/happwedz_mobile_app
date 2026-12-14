/// "Share links" — port of the website's `share/ShareLinksTab.jsx`.
///
/// The card's own link ("Everyone"), plus named links for groups of guests
/// (Family, Office colleagues…). Each named link can show only some of the
/// cards, be paused, or be deleted, and counts its views and replies.
library;

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../data/einvite_api.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_widgets.dart';

const List<String> _labelIdeas = [
  'Family',
  'Close friends',
  'Office colleagues',
  'Neighbours',
];

class EinviteShareLinksTab extends StatefulWidget {
  const EinviteShareLinksTab({
    super.key,
    required this.api,
    required this.cardId,
    required this.cardName,
    required this.pages,
    this.refreshSignal = 0,
  });

  final EinviteApi api;
  final String cardId;
  final String cardName;

  /// The cards a link can pick between (a video's first scene only).
  final List<EinvitePage> pages;

  /// Bumped by the share screen when this tab is shown again or pulled to
  /// refresh, so view/reply counts stay current (the website remounts the tab
  /// on every switch and refetches).
  final int refreshSignal;

  @override
  State<EinviteShareLinksTab> createState() => _EinviteShareLinksTabState();
}

class _EinviteShareLinksTabState extends State<EinviteShareLinksTab> {
  final TextEditingController _label = TextEditingController();

  List<EinviteShareLink> _links = const [];
  bool _loading = true;
  String? _error;
  late List<String> _selected = _allIds;
  bool _saving = false;
  String? _editingId;
  List<String> _editSelected = const [];

  List<String> get _allIds => [for (final p in widget.pages) p.id];
  bool get _multi => widget.pages.length > 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant EinviteShareLinksTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal && !_loading) _load();
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final links = await widget.api.getShareLinks(widget.cardId);
      if (!mounted) return;
      setState(() => _links = links);
    } on EinviteApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final label = _label.text.trim();
    if (label.isEmpty) {
      AppSnackbar.error(
        context,
        'Give the link a name, like Family or Office colleagues.',
      );
      return;
    }
    if (_selected.isEmpty) {
      AppSnackbar.error(context, 'Pick at least one card for this link.');
      return;
    }
    setState(() => _saving = true);
    try {
      final link = await widget.api.createShareLink(
        widget.cardId,
        label: label,
        pageIds: einvitePickedPageIds(widget.pages, _selected),
      );
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _links = [..._links, link];
        _label.clear();
        _selected = _allIds;
      });
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _update(
    EinviteShareLink link,
    Map<String, dynamic> patch,
  ) async {
    try {
      final updated = await widget.api.updateShareLink(link.id, patch);
      if (!mounted) return false;
      // The reply may be empty; the patch itself is what changed.
      final merged = link.mergedWith({...patch, ...updated});
      setState(() {
        _links = [for (final l in _links) l.id == link.id ? merged : l];
      });
      return true;
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
      return false;
    }
  }

  Future<void> _saveCards(EinviteShareLink link) async {
    if (_editSelected.isEmpty) {
      AppSnackbar.error(context, 'Pick at least one card for this link.');
      return;
    }
    final ok = await _update(link, {
      'pageIds': einvitePickedPageIds(widget.pages, _editSelected),
    });
    if (ok && mounted) setState(() => _editingId = null);
  }

  Future<void> _delete(EinviteShareLink link) async {
    final confirmed = await ConfirmPopup.show(
      context,
      title: 'Delete "${link.label}"?',
      message:
          "Guests who have it won't be able to open the invitation any "
          'more.',
      confirmLabel: 'Delete',
      icon: Icons.delete_outline_rounded,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.api.deleteShareLink(link.id);
      if (!mounted) return;
      setState(() => _links = _links.where((l) => l.id != link.id).toList());
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _multi
              ? 'Send different links to different guests. Each link shows '
                    'only the cards you pick, and replies come back to your '
                    'RSVP list.'
              : 'Send a separate link to each group of guests to see who '
                    'viewed and replied through it.',
          style: AppText.bodySm.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        _LinkRow(
          title: 'Everyone',
          subtitle: _multi
              ? 'All cards · anyone with this link'
              : 'Anyone with this link',
          url: einviteCardViewUrl(widget.cardId),
          cardName: widget.cardName,
        ),
        // if (_loading)
        // Keep the current links on screen while a refresh runs.
        if (_loading && _links.isEmpty)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: AppLoader(),
          )
        else if (_error != null)
          ErrorState(
            compact: true,
            title: "Couldn't load your links",
            message: _error,
            onRetry: _load,
          )
        else
          for (final link in _links) ...[
            _LinkRow(
              title: link.label,
              subtitle: _multi
                  ? einviteCardNames(widget.pages, link.pageIds)
                  : null,
              stats:
                  '${link.viewCount} ${link.viewCount == 1 ? 'view' : 'views'}'
                  ' · ${link.rsvpCount} ${link.rsvpCount == 1 ? 'reply' : 'replies'}',
              url: link.url,
              cardName: widget.cardName,
              paused: !link.isActive,
              actions: [
                if (_multi)
                  EinviteChipButton(
                    label: 'Cards',
                    icon: Icons.edit_outlined,
                    onPressed: () => setState(() {
                      _editingId = _editingId == link.id ? null : link.id;
                      _editSelected = link.pageIds ?? _allIds;
                    }),
                  ),
                EinviteChipButton(
                  label: link.isActive ? 'Pause' : 'Resume',
                  icon: link.isActive
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  tooltip: link.isActive
                      ? 'Stop this link working for now'
                      : 'Turn this link back on',
                  onPressed: () => _update(link, {'isActive': !link.isActive}),
                ),
                EinviteChipButton(
                  label: '',
                  icon: Icons.delete_outline_rounded,
                  color: AppColors.error,
                  tooltip: 'Delete ${link.label}',
                  onPressed: () => _delete(link),
                ),
              ],
            ),
            if (_editingId == link.id)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: EinvitePanel(
                  title: 'Cards guests with this link will see',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EinviteCardPicker(
                        pages: widget.pages,
                        selected: _editSelected,
                        onChanged: (v) => setState(() => _editSelected = v),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          EinviteChipButton(
                            label: 'Save',
                            filled: true,
                            onPressed: () => _saveCards(link),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          EinviteChipButton(
                            label: 'Cancel',
                            onPressed: () => setState(() => _editingId = null),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        const SizedBox(height: AppSpacing.md),
        EinvitePanel(
          title: 'Create a link for a group',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _label,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Link name',
                  hintText: 'e.g. Office colleagues',
                  counterText: '',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final idea in _labelIdeas)
                    ActionChip(
                      label: Text(idea),
                      onPressed: () => setState(() => _label.text = idea),
                    ),
                ],
              ),
              if (_multi) ...[
                const SizedBox(height: AppSpacing.md),
                Text('Cards this group will see', style: AppText.labelSm),
                const SizedBox(height: AppSpacing.sm),
                EinviteCardPicker(
                  pages: widget.pages,
                  selected: _selected,
                  onChanged: (v) => setState(() => _selected = v),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              PremiumButton(
                label: _saving ? 'Creating...' : 'Create link',
                icon: Icons.add_rounded,
                size: PremiumButtonSize.medium,
                isLoading: _saving,
                onPressed: _saving ? null : _create,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One row per link: where it goes, what it shows, and ways to send it.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.title,
    required this.url,
    required this.cardName,
    this.subtitle,
    this.stats,
    this.paused = false,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final String? stats;
  final String url;
  final String cardName;
  final bool paused;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final message = einviteInviteMessage(cardName: cardName, url: url);
    return Opacity(
      opacity: paused ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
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
                Flexible(
                  child: Text(
                    title,
                    style: AppText.cardTitle,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (paused) ...[
                  const SizedBox(width: AppSpacing.sm),
                  const EinviteStatusPill('Paused'),
                ],
              ],
            ),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(
                subtitle!,
                style: AppText.caption.copyWith(color: AppColors.textSecondary),
              ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(color: AppColors.info),
            ),
            if (stats != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(stats!, style: AppText.caption),
              ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                EinviteChipButton(
                  label: 'Copy',
                  icon: Icons.copy_rounded,
                  onPressed: () => einviteCopy(context, url, 'Link copied'),
                ),
                EinviteChipButton(
                  label: 'WhatsApp',
                  icon: Icons.chat_rounded,
                  color: AppColors.successDark,
                  onPressed: () async {
                    final opened = await einviteLaunch(
                      einviteWhatsappUri(message),
                    );
                    if (!opened && context.mounted) {
                      AppSnackbar.error(
                        context,
                        'WhatsApp could not be opened.',
                      );
                    }
                  },
                ),
                EinviteChipButton(
                  label: 'Email',
                  icon: Icons.email_outlined,
                  onPressed: () async {
                    final opened = await einviteLaunch(
                      einviteEmailUri(
                        subject: "You're invited: $cardName",
                        body: message,
                      ),
                    );
                    if (!opened && context.mounted) {
                      AppSnackbar.error(
                        context,
                        'No email app is set up on this phone.',
                      );
                    }
                  },
                ),
                ...actions,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
