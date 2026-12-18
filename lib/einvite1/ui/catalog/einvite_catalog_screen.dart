/// The design catalogue — port of the website's `EinviteCatalog.jsx`
/// (`/einvites/category/:category`).
///
/// The server does the filtering, as on the web: `GET einvites/cards` with
/// `cardType`, `culture`, `theme`, `price` (videos only), `sort`, `page` and
/// `limit=24`, plus "Load more" while fewer than `pagination.total` are shown.
/// The type tabs carry the server's `typeCounts`.
///
/// One addition over the web page: a search box. The web's `getTemplates`
/// already takes `search` and the live API honours it (checked
/// 2026-12-12), but the web catalogue has no box for it.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../../main.dart' show requireAuthentication;
import '../../data/einvite_api.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_my_cards_screen.dart';
import 'einvite_card_detail_screen.dart';
import 'einvite_template_tile.dart';

class EinviteCatalogScreen extends StatefulWidget {
  const EinviteCatalogScreen({
    super.key,
    this.initialCardType = 'wedding_einvite',
    this.api,
  });

  final String initialCardType;
  final EinviteApi? api;

  @override
  State<EinviteCatalogScreen> createState() => _EinviteCatalogScreenState();
}

class _EinviteCatalogScreenState extends State<EinviteCatalogScreen> {
  late final EinviteApi _api = widget.api ?? EinviteApi();
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;

  late String _cardType = widget.initialCardType;
  String _sort = 'popular';
  String _price = '';
  String _culture = '';
  String _theme = '';

  List<Map<String, dynamic>> _cards = const [];
  Map<String, int> _typeCounts = const {};
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  /// Drops replies to requests a newer filter has replaced.
  int _generation = 0;

  bool get _isVideo => _cardType == 'video';
  List<EinviteOption> get _sortOptions =>
      _isVideo ? kEinviteVideoSortOptions : kEinviteSortOptions;
  bool get _filtered =>
      _culture.isNotEmpty || _theme.isNotEmpty || _price.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _api.getTemplates(
        cardType: _cardType,
        culture: _culture,
        theme: _theme,
        price: _isVideo ? _price : '',
        sort: _sort,
        search: _search.text,
        page: 1,
        limit: kEinvitePageSize,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _cards = result.cards;
        _total = result.total;
        if (result.typeCounts.isNotEmpty) _typeCounts = result.typeCounts;
        _page = 1;
        _loading = false;
      });
    } on EinviteApiException catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final result = await _api.getTemplates(
        cardType: _cardType,
        culture: _culture,
        theme: _theme,
        price: _isVideo ? _price : '',
        sort: _sort,
        search: _search.text,
        page: _page + 1,
        limit: kEinvitePageSize,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _cards = [..._cards, ...result.cards];
        _page++;
      });
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _setCardType(String type) {
    if (type == _cardType) return;
    setState(() {
      _cardType = type;
      // Price and the price sorts only exist for videos.
      if (!_isVideo) {
        _price = '';
        if (!_sortOptions.any((o) => o.value == _sort)) _sort = 'popular';
      }
    });
    _load();
  }

  void _clearFilters() {
    setState(() {
      _culture = '';
      _theme = '';
      _price = '';
    });
    _load();
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _pick({
    required String title,
    required List<EinviteOption> options,
    required String current,
    required ValueChanged<String> onPicked,
  }) async {
    final picked = await AppBottomSheet.show<String>(
      context,
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in options)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(o.label),
              trailing: o.value == current
                  ? const Icon(Icons.check_rounded, color: AppColors.primary)
                  : null,
              onTap: () => Navigator.pop(context, o.value),
            ),
        ],
      ),
    );
    if (picked == null || picked == current || !mounted) return;
    setState(() => onPicked(picked));
    _load();
  }

  Future<void> _openMyCards() async {
    final signedIn = await requireAuthentication(
      context,
      reason: 'Sign in to see the invitations you have saved.',
    );
    if (!signedIn || !mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EinviteMyCardsScreen(api: widget.api)),
    );
  }

  void _openCard(Map<String, dynamic> card) {
    final slug = '${card['slug'] ?? ''}';
    Navigator.push(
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
    final type = einviteCardType(_cardType);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        // backgroundColor: AppColors.surface,
        // Moments+ style pink bar.
        backgroundColor: Colors.transparent,
        flexibleSpace: const BrandAppBarBackground(),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(type.title, style: AppText.pageTitle.copyWith(color: Colors.white)),
        actions: [
          IconButton(
            tooltip: 'Your cards',
            icon: const Icon(Icons.collections_bookmark_outlined),
            onPressed: _openMyCards,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _controls()),
            ..._results(),
          ],
        ),
      ),
    );
  }

  Widget _controls() {
    String labelOf(List<EinviteOption> options, String value) => options
        .firstWhere((o) => o.value == value, orElse: () => options.first)
        .label;
    final cultures = [
      const EinviteOption('', 'All cultures'),
      for (final c in kEinviteCultures) EinviteOption(c, c),
    ];
    final themes = [
      const EinviteOption('', 'All themes'),
      for (final t in kEinviteThemes) EinviteOption(t, t),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in kEinviteCardTypes)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: ChoiceChip(
                      label: Text(
                        _typeCounts.containsKey(t.value)
                            ? '${t.label} (${_typeCounts[t.value]})'
                            : t.label,
                      ),
                      selected: t.value == _cardType,
                      onSelected: (_) => _setCardType(t.value),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search designs',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                        _load();
                      },
                    ),
            ),
            onChanged: (v) {
              setState(() {});
              _onSearch(v);
            },
            onSubmitted: (_) {
              _debounce?.cancel();
              _load();
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterButton(
                  'Sort: ${labelOf(_sortOptions, _sort)}',
                  highlighted: true,
                  onTap: () => _pick(
                    title: 'Sort by',
                    options: _sortOptions,
                    current: _sort,
                    onPicked: (v) => _sort = v,
                  ),
                ),
                if (_isVideo)
                  _filterButton(
                    _price.isEmpty
                        ? 'Price'
                        : 'Price: ${labelOf(kEinvitePriceOptions, _price)}',
                    highlighted: _price.isNotEmpty,
                    onTap: () => _pick(
                      title: 'Price',
                      options: kEinvitePriceOptions,
                      current: _price,
                      onPicked: (v) => _price = v,
                    ),
                  ),
                _filterButton(
                  _culture.isEmpty ? 'Culture' : 'Culture: $_culture',
                  highlighted: _culture.isNotEmpty,
                  onTap: () => _pick(
                    title: 'Culture',
                    options: cultures,
                    current: _culture,
                    onPicked: (v) => _culture = v,
                  ),
                ),
                _filterButton(
                  _theme.isEmpty ? 'Theme' : 'Theme: $_theme',
                  highlighted: _theme.isNotEmpty,
                  onTap: () => _pick(
                    title: 'Theme',
                    options: themes,
                    current: _theme,
                    onPicked: (v) => _theme = v,
                  ),
                ),
              ],
            ),
          ),
          if (_filtered) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_culture.isNotEmpty)
                  InputChip(
                    label: Text(_culture),
                    onDeleted: () {
                      setState(() => _culture = '');
                      _load();
                    },
                  ),
                if (_theme.isNotEmpty)
                  InputChip(
                    label: Text(_theme),
                    onDeleted: () {
                      setState(() => _theme = '');
                      _load();
                    },
                  ),
                if (_price.isNotEmpty)
                  InputChip(
                    label: Text(labelOf(kEinvitePriceOptions, _price)),
                    onDeleted: () {
                      setState(() => _price = '');
                      _load();
                    },
                  ),
                TextButton(
                  onPressed: _clearFilters,
                  child: const Text('Clear all'),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          if (!_loading)
            Text(
              '$_total ${_total == 1 ? 'Item' : 'Items'}',
              style: AppText.caption,
            ),
        ],
      ),
    );
  }

  Widget _filterButton(
    String label, {
    required bool highlighted,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: _FilterToggle(
        label: label,
        highlighted: highlighted,
        onTap: onTap,
      ),
    );
  }

  List<Widget> _results() {
    if (_loading) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: AppLoader()),
      ];
    }
    if (_error != null && _cards.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorState(
            title: "Couldn't load designs",
            message: _error,
            onRetry: _load,
          ),
        ),
      ];
    }
    if (_cards.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          // child: EmptyState(
          //   icon: Icons.auto_awesome_outlined,
          //   title: 'No designs match these filters',
          //   message: _culture.isNotEmpty || _theme.isNotEmpty
          //       ? 'Try a different culture or theme.'
          //       : 'New designs are added regularly. Please check back soon.',
          //   actionLabel: _filtered ? 'Clear filters' : null,
          //   onAction: _filtered ? _clearFilters : null,
          // ),
          // 2026-12-17: the title blamed filters even when none were set (an
          // empty search, or a card type with no designs yet), and a search
          // had no way to be cleared from here.
          child: Builder(builder: (context) {
            final searching = _search.text.trim().isNotEmpty;
            return EmptyState(
              icon: Icons.auto_awesome_outlined,
              title: searching
                  ? 'No designs found for "${_search.text.trim()}"'
                  : (_filtered
                      ? 'No designs match these filters'
                      : 'No designs here yet'),
              message: searching
                  ? 'Try a different word.'
                  : (_culture.isNotEmpty || _theme.isNotEmpty
                      ? 'Try a different culture or theme.'
                      : 'New designs are added regularly. Please check back soon.'),
              actionLabel: searching
                  ? 'Clear search'
                  : (_filtered ? 'Clear filters' : null),
              onAction: searching
                  ? () {
                      _search.clear();
                      setState(() {});
                      _load();
                    }
                  : (_filtered ? _clearFilters : null),
            );
          }),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            mainAxisSpacing: AppSpacing.lg,
            crossAxisSpacing: AppSpacing.md,
            // Card (1 : 1.4, or 9 : 16 for videos) plus the caption rows.
            childAspectRatio: _isVideo ? 0.48 : 0.56,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) => EinviteTemplateTile(
              card: _cards[index],
              onTap: () => _openCard(_cards[index]),
            ),
            childCount: _cards.length,
          ),
        ),
      ),
      if (_cards.length < _total)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xxxl,
              0,
              AppSpacing.xxxl,
              AppSpacing.xxxl,
            ),
            child: PremiumButton(
              label: _loadingMore ? 'Loading...' : 'Load more designs',
              variant: PremiumButtonVariant.outlined,
              size: PremiumButtonSize.medium,
              isLoading: _loadingMore,
              enabled: !_loadingMore,
              onPressed: _loadMore,
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxl)),
    ];
  }
}

/// A filter "dropdown" button (`FilterDropdown`'s toggle).
class _FilterToggle extends StatelessWidget {
  const _FilterToggle({
    required this.label,
    required this.highlighted,
    required this.onTap,
  });

  final String label;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = highlighted ? AppColors.primary : AppColors.textPrimary;
    return Material(
      color: highlighted ? AppColors.blush : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.rPill,
        side: BorderSide(
          color: highlighted ? AppColors.primaryLight : AppColors.border,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: AppText.labelSm.copyWith(color: color)),
              const SizedBox(width: AppSpacing.xxs),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
