import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';

// Photo-inspiration data, as the website reads it
// (services/api/photographyApi.js):
//   `GET /photography-types`              — main types, each with a hero_image
//   `GET /photography/photography`        — every photo ({count, data})
//   `GET /photography/filter?type={id}`   — photos of one type ({count, data})
//   `GET /photography-types/with-categories` — types, each with its
//                                            sub-categories
//   `GET /photography/filter?category={id}&city={name}` — photos of one
//        sub-category, optionally in one city (SubSection.jsx). Verified
//        live 2026-12-12: `type`, `category` and `city` all filter on the
//        server and combine with AND; `city` is a case-insensitive partial
//        match ("goa", "Mum" both work). The unfiltered `/photography/filter`
//        also returns inactive photos, so the active filter below still
//        applies.
// The website only ever shows photos whose status is "active"
// (GridImages.jsx, MansoryImageSection.jsx), so the same filter is applied
// here.

List<String> _stringList(Object? v) {
  if (v is List) {
    return v
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty && e != 'null')
        .toList();
  }
  if (v is String && v.trim().isNotEmpty) return [v.trim()];
  return const [];
}

/// Photo URLs come back absolute; type hero images come back relative
/// (`uploads/hero_image-….jpg`) and the website prefixes them with the API
/// host.
String _absolute(String url) {
  if (url.startsWith('http')) return url;
  if (url.startsWith('//')) return 'https:$url';
  return '${ApiConfig.apiBase}/${url.replaceFirst(RegExp(r'^/+'), '')}';
}

/// A sub-category from `/photography-types/with-categories` (or
/// `/photography-categories`), e.g. "Bridal Lehenga" under "Outfit".
class PhotographyCategory {
  PhotographyCategory({required this.id, required this.name, required this.typeId});

  factory PhotographyCategory.fromJson(Map json, {int? typeId}) {
    return PhotographyCategory(
      id: int.tryParse('${json['id']}') ?? 0,
      name: (json['name'] ?? '').toString(),
      typeId: typeId ?? int.tryParse('${json['photography_type_id']}'),
    );
  }

  final int id;
  final String name;
  final int? typeId;
}

/// A row from `/photography-types` (or `/photography-types/with-categories`,
/// which also carries [categories]).
class PhotographyType {
  // PhotographyType({required this.id, required this.name, required this.heroImage});
  PhotographyType({
    required this.id,
    required this.name,
    required this.heroImage,
    this.categories = const [],
  });

  factory PhotographyType.fromJson(Map json) {
    final hero = (json['hero_image'] ?? '').toString().trim();
    final id = int.tryParse('${json['id']}') ?? 0;
    final cats = json['categories'];
    return PhotographyType(
      // id: int.tryParse('${json['id']}') ?? 0,
      id: id,
      name: (json['name'] ?? '').toString(),
      heroImage: hero.isEmpty ? '' : _absolute(hero),
      categories: cats is List
          ? cats
              .whereType<Map>()
              .map((c) => PhotographyCategory.fromJson(c, typeId: id))
              .where((c) => c.id != 0 && c.name.trim().isNotEmpty)
              .toList()
          : const [],
    );
  }

  final int id;
  final String name;
  final String heroImage;
  final List<PhotographyCategory> categories;
}

/// A photo from `/photography/photography` or `/photography/filter`.
class InspirationPhoto {
  InspirationPhoto({
    required this.id,
    required this.title,
    required this.typeId,
    this.categoryId,
    required this.description,
    required this.photographerName,
    required this.cityName,
    required this.tags,
    required this.thumbnails,
    required this.images,
    required this.status,
    this.createdAt,
  });

  factory InspirationPhoto.fromJson(Map json) {
    return InspirationPhoto(
      id: int.tryParse('${json['id']}') ?? 0,
      title: (json['title'] ?? '').toString(),
      typeId: int.tryParse('${json['photography_type_id']}'),
      categoryId: int.tryParse('${json['photography_category_id']}'),
      description: (json['description'] ?? '').toString(),
      photographerName: (json['photographer_name'] ?? '').toString(),
      cityName: (json['city_name'] ?? '').toString(),
      tags: _stringList(json['tags']),
      thumbnails: _stringList(json['thumbnails']).map(_absolute).toList(),
      images: _stringList(json['images']).map(_absolute).toList(),
      status: (json['status'] ?? '').toString(),
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
    );
  }

  final int id;
  final String title;
  final int? typeId;
  final int? categoryId;
  final String description;
  final String photographerName;
  final String cityName;
  final List<String> tags;
  final List<String> thumbnails;
  final List<String> images;
  final String status;
  final DateTime? createdAt;

  bool get isActive => status == 'active';

  /// Grid image: the full image first, as the website's grid does
  /// (`img.images[0]`), falling back to the thumbnail.
  String get coverUrl =>
      images.isNotEmpty ? images.first : (thumbnails.isNotEmpty ? thumbnails.first : '');

  /// Everything viewable full screen, full images first.
  List<String> get allImages => images.isNotEmpty ? images : thumbnails;

  /// The website's "Search photos..." box (GridImages.jsx): title,
  /// description, photographer, city or any tag contains the query.
  bool matchesSearch(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        description.toLowerCase().contains(q) ||
        photographerName.toLowerCase().contains(q) ||
        cityName.toLowerCase().contains(q) ||
        tags.any((t) => t.toLowerCase().contains(q));
  }
}

/// The website's "Sort by" buttons (SortSection.jsx + context/useContext.jsx):
/// "Recent" orders by `createdAt`, newest first; "Trending" keeps the
/// server's order (the website has no other trending logic).
enum PhotoSort { recent, trending }

List<InspirationPhoto> sortPhotos(List<InspirationPhoto> photos, PhotoSort sort) {
  if (sort != PhotoSort.recent) return photos;
  // Index tie-break keeps the sort stable (List.sort is not).
  final indexed = photos.asMap().entries.toList();
  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  indexed.sort((a, b) {
    final byDate = (b.value.createdAt ?? epoch).compareTo(a.value.createdAt ?? epoch);
    return byDate != 0 ? byDate : a.key.compareTo(b.key);
  });
  return [for (final e in indexed) e.value];
}

class PhotographyApi {
  PhotographyApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<PhotographyType>> fetchTypes() async {
    final res = await _client.get(Uri.parse('${ApiConfig.apiBase}/photography-types'));
    if (res.statusCode != 200) {
      throw Exception('Failed to load photo categories (${res.statusCode})');
    }
    final decoded = json.decode(res.body);
    final list = decoded is List ? decoded : (decoded is Map ? decoded['data'] : null);
    if (list is! List) return const [];
    return list.whereType<Map>().map(PhotographyType.fromJson).toList();
  }

  /// `GET /photography-types/with-categories` — types with their
  /// sub-categories, for the category filter.
  Future<List<PhotographyType>> fetchTypesWithCategories() async {
    final res = await _client
        .get(Uri.parse('${ApiConfig.apiBase}/photography-types/with-categories'));
    if (res.statusCode != 200) {
      throw Exception('Failed to load photo categories (${res.statusCode})');
    }
    final decoded = json.decode(res.body);
    final list = decoded is List ? decoded : (decoded is Map ? decoded['data'] : null);
    if (list is! List) return const [];
    return list.whereType<Map>().map(PhotographyType.fromJson).toList();
  }

  /// All active photos, or only those matching [typeId], [categoryId] and
  /// [city] when any is given (server-side, `/photography/filter`).
  // Future<List<InspirationPhoto>> fetchPhotos({int? typeId}) async {
  //   final url = typeId == null
  //       ? '${ApiConfig.apiBase}/photography/photography'
  //       : '${ApiConfig.apiBase}/photography/filter?type=$typeId';
  Future<List<InspirationPhoto>> fetchPhotos({
    int? typeId,
    int? categoryId,
    String? city,
  }) async {
    final cityName = city?.trim() ?? '';
    final params = <String, String>{
      if (typeId != null) 'type': '$typeId',
      if (categoryId != null) 'category': '$categoryId',
      if (cityName.isNotEmpty) 'city': cityName,
    };
    final url = params.isEmpty
        ? Uri.parse('${ApiConfig.apiBase}/photography/photography')
        : Uri.parse('${ApiConfig.apiBase}/photography/filter')
            .replace(queryParameters: params);
    // final res = await _client.get(Uri.parse(url));
    final res = await _client.get(url);
    if (res.statusCode != 200) {
      throw Exception('Failed to load photos (${res.statusCode})');
    }
    return parsePhotos(res.body);
  }

  static List<InspirationPhoto> parsePhotos(String body) {
    final decoded = json.decode(body);
    final list = decoded is List ? decoded : (decoded is Map ? decoded['data'] : null);
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map(InspirationPhoto.fromJson)
        .where((p) => p.isActive && p.coverUrl.isNotEmpty)
        .toList();
  }
}
