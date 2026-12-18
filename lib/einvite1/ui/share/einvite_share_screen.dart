/// The couple's sharing hub — port of the website's `EinviteSharePage`
/// (`/einvites/share/:id`).
///
/// Tabs, as on the web:
///   * **Share links** — the card's own link plus named links per group;
///   * **Send to guests** — personal links from the guest list, WhatsApp
///     queue, server emails, and who has been sent to;
///   * **RSVPs** — the replies, with totals.
///
/// A video invitation also gets the MP4 panel (create / pay / play / share),
/// and is shared as one piece: links and RSVPs use its first scene only.
/// A paid video that is still locked shows "Pay to share your video" instead
/// of the tabs, exactly as the web does.
///
/// The guest-facing page (where guests reply) stays on the website; links
/// point there through the API's preview redirect.
library;

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../data/einvite_api.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_editor_screen.dart';
import '../einvite_page_view.dart';
import '../einvite_share_sheet.dart' show shareEinviteImages;
import '../einvite_widgets.dart';
import '../video/einvite_video_layers.dart';
import '../video/video_render_panel.dart';
import 'rsvp_tab.dart';
import 'send_to_guests_tab.dart';
import 'share_links_tab.dart';

enum _Tab { links, guests, rsvps }

class EinviteShareScreen extends StatefulWidget {
  const EinviteShareScreen({
    super.key,
    required this.cardId,
    this.api,
    this.autoStartRender = false,
    this.renderLayers,
    this.openRsvps = false,
  });

  final String cardId;

  /// Start on the RSVPs tab (opened from an "RSVP received" notification).
  final bool openRsvps;
  final EinviteApi? api;

  /// Create the video as soon as the screen opens (after the video editor's
  /// Review step) — the web's `?create=1`.
  final bool autoStartRender;

  /// Injected in tests.
  final EinviteLayerRenderer? renderLayers;

  @override
  State<EinviteShareScreen> createState() => _EinviteShareScreenState();
}

class _EinviteShareScreenState extends State<EinviteShareScreen> {
  late final EinviteApi _api = widget.api ?? EinviteApi();

  Map<String, dynamic>? _card;
  List<EinvitePage> _pages = const [];
  bool _loading = true;
  String? _error;
  int _pageIndex = 0;
  late _Tab _tab = widget.openRsvps ? _Tab.rsvps : _Tab.links;
  int _rsvpCount = 0;

  /// Tells the links and RSVP tabs to refetch (see their `refreshSignal`).
  int _tabRefresh = 0;
  bool _downloading = false;

  bool get _isVideo => isVideoCard(_card);

  /// A video is shared as one piece.
  List<EinvitePage> get _sharePages =>
      _isVideo ? _pages.take(1).toList() : _pages;

  String get _name => '${_card?['name'] ?? ''}';

  String? get _videoUrl {
    final video = _card?['video'];
    final url = video is Map ? '${video['videoUrl'] ?? ''}' : '';
    return url.isEmpty ? null : url;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final userId = await _api.currentUserId();
      final card = await _api.getCard(widget.cardId);
      if (card['isTemplate'] == true) {
        throw EinviteApiException(
          'This is a design, not your invitation. Customise and save it first.',
        );
      }
      final owner = '${card['ownerUserId'] ?? ''}';
      if (owner.isNotEmpty && userId.isNotEmpty && owner != userId) {
        throw EinviteApiException(
          'This invitation belongs to another account.',
        );
      }
      final pages = getCardPages(card);
      if (pages.isEmpty)
        throw EinviteApiException('This invitation has no pages.');
      if (!mounted) return;
      setState(() {
        _card = card;
        _pages = pages;
        _pageIndex = 0;
      });
    } on EinviteApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EinviteEditorScreen(cardId: widget.cardId),
      ),
    );
    if (mounted) _load();
  }

  /// The web's "Download": every card as a full-size PNG. On a phone the
  /// share sheet is both save and send.
  Future<void> _downloadAll() async {
    setState(() => _downloading = true);
    try {
      final images = [for (final p in _pages) await renderPagePng(p)];
      await shareEinviteImages(images, _name);
    } catch (e) {
      debugPrint('[EinviteShare] download failed: $e');
      if (mounted) {
        AppSnackbar.error(
          context,
          "Couldn't create the images. Please try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        // backgroundColor: AppColors.surface,
        // Moments+ style pink bar.
        backgroundColor: Colors.transparent,
        flexibleSpace: const BrandAppBarBackground(),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          _name.isEmpty ? 'Share & RSVP' : _name,
          style: AppText.pageTitle.copyWith(color: Colors.white),
          overflow: TextOverflow.ellipsis,
        ),
        actions: _card == null
            ? null
            : [
                IconButton(
                  tooltip: 'Guest view',
                  icon: const Icon(Icons.open_in_new_rounded),
                  onPressed: () => einviteLaunch(
                    Uri.parse(einviteCardViewUrl(widget.cardId)),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _edit,
                ),
                if (!_isVideo)
                  IconButton(
                    tooltip: 'Download',
                    icon: _downloading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded),
                    onPressed: _downloading ? null : _downloadAll,
                  ),
              ],
      ),
      body: _loading
          ? const AppLoader()
          : _error != null
          ? ErrorState(
              title: 'Invitation not found',
              message: _error,
              onRetry: _load,
            )
          : _body(),
    );
  }

  Widget _body() {
    final card = _card!;
    final page = _pages[_pageIndex.clamp(0, _pages.length - 1)];
    final lockedVideo = _isVideo && card['isUnlocked'] == false;

    return RefreshIndicator(
      // onRefresh: _load,
      onRefresh: () {
        setState(() => _tabRefresh++);
        return _load();
      },
      color: AppColors.primary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xxxl,
        ),
        children: [
          Text(
            _isVideo
                ? '${einviteVideoSeconds(card)}-second video invitation'
                : '${_pages.length} ${_pages.length == 1 ? 'card' : 'cards'}'
                      '${_pages.length > 1 ? ' · ${einvitePageTitle(page, _pageIndex)}' : ''}',
            style: AppText.caption,
          ),
          const SizedBox(height: AppSpacing.sm),
          _preview(page),
          if (_pages.length > 1) _pager(),
          if (_isVideo) ...[
            const SizedBox(height: AppSpacing.md),
            EinviteVideoRenderPanel(
              api: _api,
              card: card,
              pages: _pages,
              autoStart: widget.autoStartRender,
              renderLayers: widget.renderLayers ?? renderVideoLayers,
              onUnlocked: () => setState(() => card['isUnlocked'] = true),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          if (lockedVideo)
            const EmptyState(
              compact: true,
              icon: Icons.lock_outline_rounded,
              title: 'Pay to share your video',
              message:
                  "This is a paid design. Once you've paid, you can "
                  'create the video and share it with guests here.',
            )
          else ...[
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                _tabChip(_Tab.links, 'Share links'),
                _tabChip(_Tab.guests, 'Send to guests'),
                _tabChip(
                  _Tab.rsvps,
                  _rsvpCount > 0 ? 'RSVPs ($_rsvpCount)' : 'RSVPs',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            // Each tab keeps its own state while switching.
            IndexedStack(
              index: _tab.index,
              sizing: StackFit.loose,
              children: [
                _visibleOnly(
                  _Tab.links,
                  EinviteShareLinksTab(
                    api: _api,
                    cardId: widget.cardId,
                    cardName: _name,
                    pages: _sharePages,
                    refreshSignal: _tabRefresh,
                  ),
                ),
                _visibleOnly(
                  _Tab.guests,
                  EinviteSendToGuestsTab(
                    api: _api,
                    cardId: widget.cardId,
                    cardName: _name,
                    pages: _sharePages,
                  ),
                ),
                _visibleOnly(
                  _Tab.rsvps,
                  EinviteRsvpTab(
                    api: _api,
                    cardId: widget.cardId,
                    pages: _sharePages,
                    refreshSignal: _tabRefresh,
                    onCount: (n) {
                      if (mounted && n != _rsvpCount) {
                        setState(() => _rsvpCount = n);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// An IndexedStack sizes to its largest child; hiding the others keeps the
  /// list from scrolling past the end of a short tab.
  Widget _visibleOnly(_Tab tab, Widget child) =>
      Visibility(visible: _tab == tab, maintainState: true, child: child);

  Widget _tabChip(_Tab tab, String label) => ChoiceChip(
    label: Text(label),
    selected: _tab == tab,
    // onSelected: (_) => setState(() => _tab = tab),
    onSelected: (_) => setState(() {
      // Coming back to a tab refetches its links / replies, like the website.
      if (_tab != tab) _tabRefresh++;
      _tab = tab;
    }),
  );

  Widget _preview(EinvitePage page) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _isVideo ? 260 : 360),
        child: ClipRRect(
          borderRadius: AppRadii.rMd,
          child: EinvitePageView(page: page, videoUrl: _videoUrl),
        ),
      ),
    );
  }

  Widget _pager() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: _isVideo ? 'Previous scene' : 'Previous card',
          onPressed: _pageIndex == 0
              ? null
              : () => setState(() => _pageIndex--),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Text(
          einvitePageTitle(_pages[_pageIndex], _pageIndex),
          style: AppText.labelSm,
        ),
        IconButton(
          tooltip: _isVideo ? 'Next scene' : 'Next card',
          onPressed: _pageIndex == _pages.length - 1
              ? null
              : () => setState(() => _pageIndex++),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}
