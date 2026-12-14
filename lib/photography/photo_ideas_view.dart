import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

import '../core/core.dart';
import 'photography_api.dart';

/// The Ideas → Photos tab, fed by the website's photography endpoints
/// (TopSlider.jsx + GridImages.jsx): an "All" chip plus one chip per
/// `/photography-types` row, a two-column grid of active photos, and a
/// detail page (PhotographyDetails.jsx) on tap.
///
/// Filters, as on the website:
/// * "Search photos..." (SortSection.jsx) — local, over title, description,
///   photographer, city and tags (GridImages.jsx).
/// * Sort by Recent / Trending (SortSection.jsx + context/useContext.jsx).
/// * Sub-category + city (SubSection.jsx, `/photography/:subcategory/:city`)
///   — server-side via `/photography/filter?category=&city=`, combined with
///   the selected type chip.
class PhotoIdeasView extends StatefulWidget {
  const PhotoIdeasView({super.key, this.api});

  final PhotographyApi? api;

  @override
  State<PhotoIdeasView> createState() => _PhotoIdeasViewState();
}

class _PhotoIdeasViewState extends State<PhotoIdeasView> {
  late final PhotographyApi _api = widget.api ?? PhotographyApi();

  List<PhotographyType> _types = const [];
  List<InspirationPhoto> _photos = const [];
  int? _typeId; // null = All
  bool _loading = true;
  Object? _error;
  int _request = 0;

  // Types with their sub-categories, for the filter sheet.
  List<PhotographyType> _typesWithCategories = const [];
  int? _categoryId; // null = any sub-category
  String _city = ''; // '' = any city
  PhotoSort _sort = PhotoSort.recent; // the website's default
  final TextEditingController _search = TextEditingController();
  String _query = '';
  // City names seen in unfiltered loads, offered as suggestions.
  final Map<String, String> _knownCities = {};

  @override
  void initState() {
    super.initState();
    _loadTypes();
    _loadCategories();
    _loadPhotos();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final types = await _api.fetchTypesWithCategories();
      if (mounted) setState(() => _typesWithCategories = types);
    } catch (_) {
      // Optional: without it the sheet simply has no category section.
    }
  }

  void _rememberCities(List<InspirationPhoto> photos) {
    for (final p in photos) {
      final name = p.cityName.trim();
      if (name.isEmpty) continue;
      _knownCities.putIfAbsent(name.toLowerCase(), () => _titleCase(name));
    }
  }

  PhotographyCategory? get _category {
    if (_categoryId == null) return null;
    for (final t in _typesWithCategories) {
      for (final c in t.categories) {
        if (c.id == _categoryId) return c;
      }
    }
    return null;
  }

  bool get _hasServerFilters => _categoryId != null || _city.isNotEmpty;

  Future<void> _loadTypes() async {
    try {
      final types = await _api.fetchTypes();
      if (mounted) setState(() => _types = types);
    } catch (_) {
      // Chips are optional; the "All" grid still works without them.
    }
  }

  Future<void> _loadPhotos() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // final photos = await _api.fetchPhotos(typeId: _typeId);
      final photos = await _api.fetchPhotos(
        typeId: _typeId,
        categoryId: _categoryId,
        city: _city,
      );
      if (!mounted || request != _request) return;
      if (_city.isEmpty) _rememberCities(photos);
      setState(() {
        _photos = photos;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _selectType(int? id) {
    if (_typeId == id) return;
    // setState(() => _typeId = id);
    setState(() {
      _typeId = id;
      // A sub-category only survives a type switch when it belongs to it.
      if (_category?.typeId != id) _categoryId = null;
    });
    _loadPhotos();
  }

  void _applyFilters({int? categoryId, String city = '', PhotoSort? sort}) {
    final serverChanged = categoryId != _categoryId || city != _city;
    setState(() {
      _categoryId = categoryId;
      _city = city;
      if (sort != null) _sort = sort;
    });
    if (serverChanged) _loadPhotos();
  }

  void _clearAll() {
    _search.clear();
    setState(() => _query = '');
    _applyFilters(categoryId: null, city: '', sort: PhotoSort.recent);
  }

  Future<void> _openFilters() async {
    FocusScope.of(context).unfocus();
    final result = await AppBottomSheet.show<_PhotoFilterResult>(
      context,
      title: 'Filter photos',
      // The sheet scrolls its own body so Clear/Apply stay pinned in view
      // (with ~25 category chips they used to sit below the fold).
      scrollable: false,
      child: _PhotoFilterSheet(
        types: _typeId == null
            ? _typesWithCategories
            : _typesWithCategories.where((t) => t.id == _typeId).toList(),
        categoryId: _categoryId,
        city: _city,
        sort: _sort,
        cities: (_knownCities.values.toList()..sort()),
      ),
    );
    if (result == null || !mounted) return;
    _applyFilters(categoryId: result.categoryId, city: result.city, sort: result.sort);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (_types.isNotEmpty) _typeChips(),
        _searchRow(),
        if (_hasServerFilters || _sort != PhotoSort.recent) _activeFilters(),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _searchRow() {
    final count = (_categoryId != null ? 1 : 0) + (_city.isNotEmpty ? 1 : 0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: AppTextField(
              controller: _search,
              hint: 'Search photos...',
              prefixIcon: Icons.search_rounded,
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _FilterButton(count: count, onTap: _openFilters),
        ],
      ),
    );
  }

  Widget _activeFilters() {
    final category = _category;
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        children: [
          // First, so it stays on screen however many chips follow.
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: TextButton(
              onPressed: _clearAll,
              child: Text(
                'Clear filters',
                style: AppText.label.copyWith(color: AppColors.primary),
              ),
            ),
          ),
          if (_sort == PhotoSort.trending)
            _removable('Trending', () => setState(() => _sort = PhotoSort.recent)),
          if (_categoryId != null)
            _removable(
              category?.name ?? 'Category',
              () => _applyFilters(categoryId: null, city: _city),
            ),
          if (_city.isNotEmpty)
            _removable(_city, () => _applyFilters(categoryId: _categoryId, city: '')),
        ],
      ),
    );
  }

  Widget _removable(String label, VoidCallback onRemove) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm, bottom: AppSpacing.sm),
      child: InputChip(
        label: Text(label, style: AppText.labelSm.copyWith(color: AppColors.primary)),
        backgroundColor: AppColors.blush,
        side: const BorderSide(color: AppColors.pinkSurfaceStrong),
        deleteIcon: const Icon(Icons.close_rounded, size: 16),
        deleteIconColor: AppColors.primary,
        onDeleted: onRemove,
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _typeChips() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        children: [
          _chip('All', null),
          for (final t in _types) _chip(t.name, t.id),
        ],
      ),
    );
  }

  Widget _chip(String label, int? id) {
    final selected = _typeId == id;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm, bottom: AppSpacing.sm),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => _selectType(id),
        selectedColor: AppColors.primary,
        backgroundColor: Colors.white,
        labelStyle: AppText.label.copyWith(
          color: selected ? Colors.white : AppColors.textPrimary,
        ),
        side: BorderSide(color: selected ? AppColors.primary : AppColors.divider),
        showCheckmark: false,
      ),
    );
  }

  Widget _body() {
    if (_loading && _photos.isEmpty) {
      return Skeletons.grid(count: 6, aspectRatio: 0.8);
    }
    if (_error != null && _photos.isEmpty) {
      return ErrorState(error: _error, onRetry: _loadPhotos);
    }

    final visible = sortPhotos(
      _photos.where((p) => p.matchesSearch(_query)).toList(),
      _sort,
    );
    final filtering = _hasServerFilters || _query.trim().isNotEmpty;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadPhotos,
      // child: _photos.isEmpty
      child: visible.isEmpty && filtering
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxl),
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No photos found',
                    message: 'Try a different search, category or city.',
                    actionLabel: 'Clear filters',
                    onAction: _clearAll,
                  ),
                ),
              ],
            )
          : visible.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                Padding(
                  padding: EdgeInsets.only(top: AppSpacing.xxl),
                  child: EmptyState(
                    icon: Icons.photo_library_outlined,
                    title: 'No photos yet',
                    message: 'Wedding inspiration photos will appear here once they are published.',
                  ),
                ),
              ],
            )
          : GridView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, AppSpacing.xxxl,
              ),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.8,
              ),
              // itemCount: _photos.length,
              // itemBuilder: (context, i) => _PhotoCard(
              //   photo: _photos[i],
              //   onTap: () => Navigator.push(
              //     context,
              //     MaterialPageRoute(
              //       builder: (_) => InspirationPhotoPage(photo: _photos[i]),
              //     ),
              //   ),
              // ),
              itemCount: visible.length,
              itemBuilder: (context, i) => _PhotoCard(
                photo: visible[i],
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => InspirationPhotoPage(photo: visible[i]),
                  ),
                ),
              ),
            ),
    );
  }
}

String _titleCase(String s) => s
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// Square "tune" button with a badge counting the active sheet filters.
class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: active ? AppColors.primary : Colors.white,
          borderRadius: AppRadii.rMd,
          border: Border.all(color: active ? AppColors.primary : AppColors.divider),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Icon(
              Icons.tune_rounded,
              semanticLabel: 'Filters',
              color: active ? Colors.white : AppColors.textPrimary,
            ),
            if (active)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$count',
                    style: AppText.labelSm.copyWith(
                      color: AppColors.primary,
                      fontSize: 9,
                      height: 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PhotoFilterResult {
  const _PhotoFilterResult({this.categoryId, required this.city, required this.sort});

  final int? categoryId;
  final String city;
  final PhotoSort sort;
}

/// Sort, sub-category and city, applied together with "Apply".
class _PhotoFilterSheet extends StatefulWidget {
  const _PhotoFilterSheet({
    required this.types,
    required this.categoryId,
    required this.city,
    required this.sort,
    required this.cities,
  });

  final List<PhotographyType> types;
  final int? categoryId;
  final String city;
  final PhotoSort sort;
  final List<String> cities;

  @override
  State<_PhotoFilterSheet> createState() => _PhotoFilterSheetState();
}

class _PhotoFilterSheetState extends State<_PhotoFilterSheet> {
  late int? _categoryId = widget.categoryId;
  late PhotoSort _sort = widget.sort;
  late final TextEditingController _city = TextEditingController(text: widget.city);

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  Widget _pill(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primary,
      backgroundColor: Colors.white,
      labelStyle: AppText.label.copyWith(
        color: selected ? Colors.white : AppColors.textPrimary,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.divider),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
        child: Text(text, style: AppText.bodyStrong),
      );

  @override
  Widget build(BuildContext context) {
    final typed = _city.text.trim().toLowerCase();
    final groups = widget.types.where((t) => t.categories.isNotEmpty).toList();
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _heading('Sort by'),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            _pill('Recent', _sort == PhotoSort.recent,
                () => setState(() => _sort = PhotoSort.recent)),
            _pill('Trending', _sort == PhotoSort.trending,
                () => setState(() => _sort = PhotoSort.trending)),
          ],
        ),
        if (groups.isNotEmpty) ...[
          _heading('Category'),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              _pill('Any category', _categoryId == null,
                  () => setState(() => _categoryId = null)),
            ],
          ),
          for (final t in groups) ...[
            if (groups.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
                child: Text(t.name, style: AppText.caption),
              ),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final c in t.categories)
                  _pill(c.name, _categoryId == c.id,
                      () => setState(() => _categoryId = c.id)),
              ],
            ),
          ],
        ],
        _heading('City'),
        AppTextField(
          controller: _city,
          hint: 'Type a city',
          prefixIcon: Icons.location_on_outlined,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
        ),
        if (widget.cities.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              for (final c in widget.cities)
                _pill(c, typed == c.toLowerCase(), () {
                  setState(() {
                    _city.text = typed == c.toLowerCase() ? '' : c;
                  });
                }),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: SingleChildScrollView(child: body)),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: PremiumButton.outlined(
                label: 'Clear',
                size: PremiumButtonSize.medium,
                onPressed: () => Navigator.pop(
                  context,
                  const _PhotoFilterResult(city: '', sort: PhotoSort.recent),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: PremiumButton(
                label: 'Apply',
                size: PremiumButtonSize.medium,
                onPressed: () => Navigator.pop(
                  context,
                  _PhotoFilterResult(
                    categoryId: _categoryId,
                    city: _city.text.trim(),
                    sort: _sort,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.photo, required this.onTap});

  final InspirationPhoto photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.15),
              spreadRadius: 1,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              NetworkImageWidget(
                url: photo.coverUrl,
                fit: BoxFit.cover,
                heroTag: 'inspiration_${photo.id}',
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.7),
                      ],
                    ),
                  ),
                  child: Text(
                    photo.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One inspiration photo (PhotographyDetails.jsx): images, title,
/// photographer, city, tags and description. Tapping an image opens it
/// full screen with pinch-zoom.
class InspirationPhotoPage extends StatefulWidget {
  const InspirationPhotoPage({super.key, required this.photo});

  final InspirationPhoto photo;

  @override
  State<InspirationPhotoPage> createState() => _InspirationPhotoPageState();
}

class _InspirationPhotoPageState extends State<InspirationPhotoPage> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final images = photo.allImages;
    final byline = [
      if (photo.photographerName.isNotEmpty) 'By ${photo.photographerName}',
      if (photo.cityName.isNotEmpty) photo.cityName,
    ].join(' · ');

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(photo.title, style: AppText.pageTitle.copyWith(color: Colors.white)),
        // backgroundColor: Colors.white,
        // Moments+ style pink bar.
        backgroundColor: Colors.transparent,
        flexibleSpace: const BrandAppBarBackground(),
        // foregroundColor: AppColors.textPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxxl),
        children: [
          AspectRatio(
            aspectRatio: 4 / 5,
            child: Stack(
              children: [
                PageView.builder(
                  itemCount: images.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) => GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _FullScreenPhotos(images: images, index: i),
                      ),
                    ),
                    child: NetworkImageWidget(
                      url: images[i],
                      fit: BoxFit.cover,
                      heroTag: i == 0 ? 'inspiration_${photo.id}' : null,
                    ),
                  ),
                ),
                if (images.length > 1)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${_index + 1} / ${images.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(photo.title, style: AppText.sectionTitle),
                if (byline.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(byline, style: AppText.bodySm),
                ],
                if (photo.tags.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final tag in photo.tags)
                        Chip(
                          label: Text('#$tag', style: AppText.labelSm),
                          backgroundColor: AppColors.surface,
                          side: const BorderSide(color: AppColors.divider),
                        ),
                    ],
                  ),
                ],
                if (photo.description.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(photo.description, style: AppText.body),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenPhotos extends StatelessWidget {
  const _FullScreenPhotos({required this.images, required this.index});

  final List<String> images;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PhotoViewGallery.builder(
            itemCount: images.length,
            pageController: PageController(initialPage: index),
            builder: (context, i) => PhotoViewGalleryPageOptions(
              imageProvider: NetworkImage(images[i]),
              minScale: PhotoViewComputedScale.contained,
            ),
          ),
          Positioned(
            top: 40,
            left: 20,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}
