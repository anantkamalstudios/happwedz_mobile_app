/// A design's own page — port of the website's `EinviteCardDetailPage`
/// (`/einvites/card/:slug`).
///
/// Shows every card of a set (event pills, arrows and thumbnails) or plays a
/// video's scenes, with the design's culture/theme, what is included, the
/// price and the four steps for a video, then "Customise the card / video".
/// Below: up to four more designs of the same type
/// (`getTemplates({cardType, limit: 5})` minus this one).
///
/// As on the web, customising asks the guest to sign in first.
library;

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../../main.dart' show requireAuthentication;
import '../../data/einvite_api.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_editor_screen.dart';
import '../einvite_page_view.dart';
import '../einvite_widgets.dart';
import '../video/einvite_video_editor_screen.dart';
import 'einvite_catalog_screen.dart';
import 'einvite_template_tile.dart';

class EinviteCardDetailScreen extends StatefulWidget {
  const EinviteCardDetailScreen({
    super.key,
    required this.idOrSlug,
    this.initialCard,
    this.api,
  });

  final String idOrSlug;

  /// The catalogue's copy, shown while the full card loads.
  final Map<String, dynamic>? initialCard;
  final EinviteApi? api;

  @override
  State<EinviteCardDetailScreen> createState() =>
      _EinviteCardDetailScreenState();
}

class _EinviteCardDetailScreenState extends State<EinviteCardDetailScreen> {
  late final EinviteApi _api = widget.api ?? EinviteApi();

  Map<String, dynamic>? _card;
  List<EinvitePage> _pages = const [];
  List<Map<String, dynamic>> _related = const [];
  bool _loading = true;
  String? _error;
  int _pageIndex = 0;
  bool _videoPlaying = true;

  bool get _isVideo => isVideoCard(_card);

  String? get _videoUrl {
    final video = _card?['video'];
    final url = video is Map ? '${video['videoUrl'] ?? ''}' : '';
    return url.isEmpty ? null : url;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCard;
    if (initial != null) _show(initial);
    _load();
  }

  void _show(Map<String, dynamic> card) {
    _card = card;
    _pages = getCardPages(card);
    _pageIndex = _pageIndex.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1);
  }

  Future<void> _load() async {
    setState(() {
      _loading = _card == null;
      _error = null;
    });
    try {
      final card = await _api.getCard(widget.idOrSlug);
      if (!mounted) return;
      setState(() {
        _show(card);
        _loading = false;
      });
      _loadRelated(card);
    } on EinviteApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (_card == null) _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadRelated(Map<String, dynamic> card) async {
    try {
      final result = await _api.getTemplates(
        cardType: '${card['cardType'] ?? ''}',
        limit: 5,
      );
      if (!mounted) return;
      setState(() {
        _related = result.cards
            .where((c) => '${c['id']}' != '${card['id']}')
            .take(4)
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => _related = const []);
    }
  }

  Future<void> _customise() async {
    final card = _card;
    if (card == null) return;
    final signedIn = await requireAuthentication(
      context,
      reason: 'Sign in to customise this design.',
    );
    if (!signedIn || !mounted) return;
    final id = '${card['id']}';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _isVideo
            ? EinviteVideoEditorScreen(
                cardId: id,
                initialCard: card,
                api: widget.api,
              )
            : EinviteEditorScreen(cardId: id, api: widget.api),
      ),
    );
  }

  void _openRelated(Map<String, dynamic> card) {
    final slug = '${card['slug'] ?? ''}';
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => EinviteCardDetailScreen(
          idOrSlug: slug.isNotEmpty ? slug : '${card['id']}',
          initialCard: card,
          api: widget.api,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    final type = einviteCardType('${card?['cardType'] ?? ''}');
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
          card == null ? type.title : '${card['name'] ?? ''}',
          style: AppText.pageTitle.copyWith(color: Colors.white),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _loading
          ? const AppLoader()
          : (_error != null || card == null || _pages.isEmpty)
          ? ErrorState(
              title: 'Design not found',
              message:
                  _error ?? 'This invitation design is no longer available.',
              onRetry: _load,
            )
          : _body(card, type),
      bottomNavigationBar: card == null || _pages.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: PremiumButton(
                  label: _isVideo
                      ? 'Customise the video'
                      : 'Customise the card',
                  onPressed: _customise,
                ),
              ),
            ),
    );
  }

  Widget _body(Map<String, dynamic> card, EinviteCardType type) {
    final page = _pages[_pageIndex];
    final pricing = EinvitePricing.of(card);
    final summary = einviteCardSetSummary(_pages);
    final culture = '${card['culture'] ?? ''}';
    final theme = '${card['theme'] ?? ''}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        if (!_isVideo && _pages.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _pages.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: ChoiceChip(
                      label: Text(einvitePageTitle(_pages[i], i)),
                      selected: i == _pageIndex,
                      onSelected: (_) => setState(() => _pageIndex = i),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            if (_pages.length > 1)
              IconButton(
                tooltip: _isVideo ? 'Previous scene' : 'Previous card',
                onPressed: _pageIndex == 0
                    ? null
                    : () => setState(() => _pageIndex--),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: _isVideo ? 240 : 340),
                  child: ClipRRect(
                    borderRadius: AppRadii.rMd,
                    child: EinvitePageView(
                      key: ValueKey('${page.id}-$_videoPlaying'),
                      page: page,
                      videoUrl: _isVideo && _videoPlaying ? _videoUrl : null,
                    ),
                  ),
                ),
              ),
            ),
            if (_pages.length > 1)
              IconButton(
                tooltip: _isVideo ? 'Next scene' : 'Next card',
                onPressed: _pageIndex == _pages.length - 1
                    ? null
                    : () => setState(() => _pageIndex++),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
          ],
        ),
        if (_isVideo && _videoUrl != null)
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _videoPlaying = !_videoPlaying),
              icon: Icon(
                _videoPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(_videoPlaying ? 'Show still' : 'Play scene'),
            ),
          ),
        if (!_isVideo && _pages.length > 1) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _pages.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => setState(() => _pageIndex = i),
                child: Container(
                  width: 92 / kCardAspect,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: i == _pageIndex
                          ? AppColors.primary
                          : AppColors.border,
                      width: i == _pageIndex ? 2 : 1,
                    ),
                    borderRadius: AppRadii.rXs,
                  ),
                  child: IgnorePointer(child: EinvitePageView(page: _pages[i])),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        EinvitePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(type.title.toUpperCase(), style: AppText.overline),
              const SizedBox(height: AppSpacing.xs),
              Text('${card['name'] ?? ''}', style: AppText.sectionTitle),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  Chip(
                    label: Text(
                      _isVideo
                          ? '${einviteVideoSeconds(card)}-second video'
                          : '${_pages.length} ${_pages.length == 1 ? 'card' : 'cards'}',
                    ),
                  ),
                  if (culture.isNotEmpty) Chip(label: Text(culture)),
                  if (theme.isNotEmpty) Chip(label: Text(theme)),
                ],
              ),
              if (!_isVideo && _pages.length > 1 && summary.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(
                        text: 'Includes: ',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: summary),
                    ],
                  ),
                  style: AppText.bodySm,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              if (_isVideo) ...[
                EinvitePriceTag(pricing: pricing, large: true),
                const SizedBox(height: AppSpacing.md),
                EinviteStepHeader(current: 1, isPaid: pricing.isPaid),
                const SizedBox(height: AppSpacing.md),
                Text('What you should know', style: AppText.cardTitle),
                const SizedBox(height: AppSpacing.xs),
                ..._points([
                  'Add your names, date and venue to each scene and see them '
                      'on the video as you type',
                  'Get your HD video (MP4) instantly'
                      '${pricing.isPaid ? ' after payment' : ''} — no waiting',
                  'Change your text and re-create the video whenever you like',
                  'Send it on WhatsApp, or share a link and collect RSVPs',
                  if (pricing.isPaid)
                    'Payments are non-refundable once your video is created',
                ]),
              ] else
                ..._points(const [
                  'Add your names, dates and venue on every card',
                  'Elegant wedding fonts, already laid out for you',
                  'Choose which guests see which cards',
                  'Share one link, collect RSVPs, or save in HD',
                ]),
            ],
          ),
        ),
        if (_related.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: Text('More ${type.title}', style: AppText.sectionTitle),
              ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EinviteCatalogScreen(
                      initialCardType: type.value,
                      api: widget.api,
                    ),
                  ),
                ),
                child: const Text('View all'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: _isVideo ? 300 : 260,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _related.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, i) => SizedBox(
                width: 150,
                child: EinviteTemplateTile(
                  card: _related[i],
                  onTap: () => _openRelated(_related[i]),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _points(List<String> points) => [
    for (final p in points)
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                Icons.check_rounded,
                size: 16,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(p, style: AppText.bodySm)),
          ],
        ),
      ),
  ];
}
