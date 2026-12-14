import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'core/config/api_config.dart';
import 'core/core.dart';
import 'ideas.dart';

// The Ideas → Real Weddings tab, ported from the website's listing
// (components/layouts/realWedding/RealWeddings.jsx +
// context/realWedding.context.jsx):
// * `GET /realwedding/public/`               — every wedding ({weddings})
// * `GET /real-wedding-culture/public`       — culture names ({cultures})
// * `GET /geo/countries/India/cities`        — the city dropdown ({cities})
// * Themes are a fixed list in the website's context.
//
// The website filters on the client: only `status == "published"`, search
// over title / bride / groom / city, and exact (case-insensitive) city,
// first-culture and any-theme matches. Checked live 2026-12-12:
// `/realwedding/public/` ignores `city`, `culture`, `search`, `page` and
// `limit`, so there is nothing server-side to use and the same client-side
// filter is applied here.

const String allCities = 'All Cities';
const String allCultures = 'All Cultures';
const String allThemes = 'All Themes';

/// context/realWedding.context.jsx `themes`.
const List<String> realWeddingThemes = [
  'Destination',
  'Grand & Luxurious',
  'Pocket Friendly Stunners',
  'Intimate & Minimalist',
  'Modern & Stylish',
  'International',
  'Classic',
  'Others',
];

/// The website's `filteredWeddings` predicate (RealWeddings.jsx).
bool realWeddingMatches(
  RealWedding w, {
  String query = '',
  String city = allCities,
  String culture = allCultures,
  String theme = allThemes,
}) {
  if (w.status != 'published') return false;

  final q = query.trim().toLowerCase();
  final matchesSearch = q.isEmpty ||
      w.title.toLowerCase().contains(q) ||
      w.brideName.toLowerCase().contains(q) ||
      w.groomName.toLowerCase().contains(q) ||
      w.city.toLowerCase().contains(q);

  final cityMatch = city == allCities ||
      w.city.trim().toLowerCase() == city.trim().toLowerCase();

  final cultureMatch = culture == allCultures ||
      w.culture.toLowerCase() == culture.toLowerCase();

  final themeMatch = theme == allThemes ||
      w.themes.any((t) => t.toLowerCase() == theme.toLowerCase());

  return matchesSearch && cityMatch && cultureMatch && themeMatch;
}

class RealWeddingsApi {
  RealWeddingsApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 25);

  Future<dynamic> _get(String path) async {
    final res = await _client
        .get(Uri.parse('${ApiConfig.apiBase}$path'))
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw Exception('Failed to load ($path: ${res.statusCode})');
    }
    return json.decode(res.body);
  }

  Future<List<RealWedding>> fetchWeddings() async {
    final decoded = await _get('/realwedding/public/');
    final data = decoded is Map ? decoded['weddings'] : decoded;
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((m) => RealWedding.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<String>> fetchCultures() async {
    final decoded = await _get('/real-wedding-culture/public');
    final list = decoded is Map ? decoded['cultures'] : null;
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((c) => (c['name'] ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toList();
  }

  /// services/api/geoApi.js `getCities("India")`.
  Future<List<String>> fetchCities() async {
    final decoded = await _get('/geo/countries/India/cities');
    final list = decoded is Map ? decoded['cities'] : null;
    if (list is! List) return const [];
    return list
        .map((c) => (c ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toList();
  }
}

/// The Real Weddings list with the website's search, city, culture and
/// theme filters. Kept alive so filters survive swiping between Ideas tabs.
class RealWeddingsListView extends StatefulWidget {
  const RealWeddingsListView({super.key, this.api, this.cardBuilder});

  final RealWeddingsApi? api;

  /// Builds one card; defaults to [RealWeddingCard].
  final Widget Function(RealWedding wedding)? cardBuilder;

  @override
  State<RealWeddingsListView> createState() => _RealWeddingsListViewState();
}

class _RealWeddingsListViewState extends State<RealWeddingsListView>
    with AutomaticKeepAliveClientMixin {
  late final RealWeddingsApi _api = widget.api ?? RealWeddingsApi();
  final TextEditingController _search = TextEditingController();

  List<RealWedding> _weddings = const [];
  List<String> _cultures = const [];
  List<String> _cities = const [];
  bool _loading = true;
  Object? _error;

  String _query = '';
  String _city = allCities;
  String _culture = allCultures;
  String _theme = allThemes;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    _api.fetchCultures().then((c) {
      if (mounted) setState(() => _cultures = c);
    }).catchError((_) {});
    _api.fetchCities().then((c) {
      if (mounted) setState(() => _cities = c);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final weddings = await _api.fetchWeddings();
      if (!mounted) return;
      setState(() => _weddings = weddings);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _anyFilter =>
      _query.trim().isNotEmpty ||
      _city != allCities ||
      _culture != allCultures ||
      _theme != allThemes;

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _city = allCities;
      _culture = allCultures;
      _theme = allThemes;
    });
  }

  /// Cities that have a published wedding first, then the full list.
  List<String> get _cityOptions {
    final seen = <String>{};
    final out = <String>[];
    void add(String c) {
      final key = c.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) return;
      out.add(c.trim());
    }

    for (final w in _weddings) {
      if (w.status == 'published') add(w.city);
    }
    _cities.forEach(add);
    return out;
  }

  Future<void> _pickCity() async {
    FocusScope.of(context).unfocus();
    final picked = await AppBottomSheet.show<String>(
      context,
      title: 'City',
      child: _CityPickerSheet(cities: _cityOptions, selected: _city),
    );
    if (picked != null && mounted) setState(() => _city = picked);
  }

  Future<void> _pickOption(
    String title,
    String allLabel,
    List<String> options,
    String selected,
    ValueChanged<String> onPicked,
  ) async {
    FocusScope.of(context).unfocus();
    final picked = await AppBottomSheet.show<String>(
      context,
      title: title,
      child: _OptionSheet(
        options: [allLabel, ...options],
        selected: selected,
      ),
    );
    if (picked != null && mounted) setState(() => onPicked(picked));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading && _weddings.isEmpty) {
      return Skeletons.listCards(count: 3, height: 240);
    }
    if (_error != null && _weddings.isEmpty) {
      return ErrorState(error: _error, onRetry: _load);
    }

    final visible = _weddings
        .where((w) => realWeddingMatches(
              w,
              query: _query,
              city: _city,
              culture: _culture,
              theme: _theme,
            ))
        .toList();
    final card = widget.cardBuilder ?? (w) => RealWeddingCard(wedding: w);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm,
          ),
          child: AppTextField(
            controller: _search,
            hint: 'Search by name and location...',
            prefixIcon: Icons.search_rounded,
            textInputAction: TextInputAction.search,
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            children: [
              // First, so it stays on screen next to the pills.
              if (_anyFilter)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm, bottom: AppSpacing.sm),
                  child: Pressable(
                    onTap: _clearFilters,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: AppRadii.rPill,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            'Clear filters',
                            style: AppText.label.copyWith(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              _DropdownPill(
                label: _city == allCities ? 'City' : _city,
                icon: Icons.location_on_outlined,
                active: _city != allCities,
                onTap: _pickCity,
              ),
              _DropdownPill(
                label: _culture == allCultures ? 'Culture' : _culture,
                icon: Icons.diversity_3_outlined,
                active: _culture != allCultures,
                onTap: () => _pickOption(
                  'Culture',
                  allCultures,
                  _cultures,
                  _culture,
                  (v) => _culture = v,
                ),
              ),
              _DropdownPill(
                label: _theme == allThemes ? 'Theme' : _theme,
                icon: Icons.palette_outlined,
                active: _theme != allThemes,
                onTap: () => _pickOption(
                  'Theme',
                  allThemes,
                  realWeddingThemes,
                  _theme,
                  (v) => _theme = v,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _load,
            child: visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xxl),
                        child: _anyFilter
                            ? EmptyState(
                                icon: Icons.search_off_rounded,
                                title: 'No wedding stories found',
                                message:
                                    'Try a different name, city, culture or theme.',
                                actionLabel: 'Clear filters',
                                onAction: _clearFilters,
                              )
                            : const EmptyState(
                                icon: Icons.favorite_border_rounded,
                                title: 'No weddings found',
                                message:
                                    'Real wedding stories will appear here once they are published.',
                              ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xxxl,
                    ),
                    itemCount: visible.length,
                    separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.lg),
                    itemBuilder: (context, i) {
                      final wedding = visible[i];
                      return GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RealWeddingDetailPage(wedding: wedding),
                          ),
                        ),
                        child: card(wedding),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

/// A plain wedding card, used when no [RealWeddingsListView.cardBuilder] is
/// given (the Ideas screen passes its own card).
class RealWeddingCard extends StatelessWidget {
  const RealWeddingCard({super.key, required this.wedding});

  final RealWedding wedding;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          NetworkImageWidget(
            url: wedding.coverPhoto ?? '',
            height: 180,
            width: double.infinity,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadii.lg),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  wedding.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cardTitle,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(wedding.city, style: AppText.bodySm),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DropdownPill extends StatelessWidget {
  const _DropdownPill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm, bottom: AppSpacing.sm),
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: active ? AppColors.blush : Colors.white,
            borderRadius: AppRadii.rPill,
            border: Border.all(
              color: active ? AppColors.primary : AppColors.divider,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: AppSpacing.xs),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(color: color),
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chips for a short list (cultures, themes); pops the tapped one.
class _OptionSheet extends StatelessWidget {
  const _OptionSheet({required this.options, required this.selected});

  final List<String> options;
  final String selected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o),
            selected: o == selected,
            onSelected: (_) => Navigator.pop(context, o),
            selectedColor: AppColors.primary,
            backgroundColor: Colors.white,
            labelStyle: AppText.label.copyWith(
              color: o == selected ? Colors.white : AppColors.textPrimary,
            ),
            side: BorderSide(
              color: o == selected ? AppColors.primary : AppColors.divider,
            ),
            showCheckmark: false,
          ),
      ],
    );
  }
}

/// The website's searchable city dropdown ("Search cities...").
class _CityPickerSheet extends StatefulWidget {
  const _CityPickerSheet({required this.cities, required this.selected});

  final List<String> cities;
  final String selected;

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final f = _filter.trim().toLowerCase();
    final matches = [
      if (f.isEmpty) allCities,
      ...widget.cities.where((c) => c.toLowerCase().contains(f)),
    ];
    final height = math.min(MediaQuery.of(context).size.height * 0.5, 420.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          hint: 'Search cities...',
          prefixIcon: Icons.search_rounded,
          onChanged: (v) => setState(() => _filter = v),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: height,
          child: matches.isEmpty
              ? Center(child: Text('No cities found', style: AppText.bodySm))
              : ListView.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, i) {
                    final c = matches[i];
                    final selected = c.toLowerCase() == widget.selected.toLowerCase();
                    return ListTile(
                      dense: true,
                      title: Text(
                        c,
                        style: AppText.body.copyWith(
                          color: selected ? AppColors.primary : AppColors.textPrimary,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(Icons.check_rounded, color: AppColors.primary, size: 18)
                          : null,
                      onTap: () => Navigator.pop(context, c),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
