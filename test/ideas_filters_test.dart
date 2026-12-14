import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:happy_wedz/blog/blog_api.dart';
import 'package:happy_wedz/blog/blog_list_view.dart';
import 'package:happy_wedz/ideas.dart';
import 'package:happy_wedz/ideas_real_weddings.dart';
import 'package:happy_wedz/photography/photo_ideas_view.dart';
import 'package:happy_wedz/photography/photography_api.dart';

/// Image placeholders shimmer forever, so pumpAndSettle never returns.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

// ---------------------------------------------------------------- photos

Map<String, dynamic> _photo(
  int id,
  String title, {
  int type = 1,
  int category = 1,
  String city = 'Pune',
  String created = '2025-11-06T12:00:00.000Z',
  List<String> tags = const ['lehenga'],
}) =>
    {
      'id': id,
      'title': title,
      'photography_type_id': type,
      'photography_category_id': category,
      'description': 'About $title',
      'photographer_name': 'Darshana',
      'city_name': city,
      'tags': tags,
      'thumbnails': ['https://cdn.example/t$id.jpg'],
      'images': ['https://cdn.example/p$id.jpg'],
      'status': 'active',
      'createdAt': created,
    };

// ---------------------------------------------------------------- weddings

Map<String, dynamic> _wedding(
  int id,
  String title, {
  String city = 'Nashik',
  Object? cultures = const ['Maharashtrian'],
  List<String> themes = const ['Pocket Friendly Stunners'],
  String status = 'published',
  String bride = 'Asha',
  String groom = 'Ravi',
}) =>
    {
      'id': id,
      'title': title,
      'city': city,
      'cultures': cultures,
      'themes': themes,
      'status': status,
      'bride_name': bride,
      'groom_name': groom,
      'cover_photo': 'https://cdn.example/w$id.jpg',
    };

void main() {
  final requests = <Uri>[];
  setUp(requests.clear);

  group('Photo ideas filters', () {
    MockClient server() => MockClient((req) async {
          requests.add(req.url);
          final path = req.url.path;
          if (path == '/photography-types') {
            return http.Response(
              jsonEncode([
                {'id': 1, 'name': 'Outfit', 'hero_image': ''},
                {'id': 3, 'name': 'Groom Wear', 'hero_image': ''},
              ]),
              200,
            );
          }
          if (path == '/photography-types/with-categories') {
            return http.Response(
              jsonEncode([
                {
                  'id': 1,
                  'name': 'Outfit',
                  'categories': [
                    {'id': 1, 'name': 'Bridal Lehenga'},
                    {'id': 2, 'name': 'Wedding Sarees'},
                  ],
                },
                {
                  'id': 3,
                  'name': 'Groom Wear',
                  'categories': [
                    {'id': 10, 'name': 'Sherwani For Groom'},
                  ],
                },
              ]),
              200,
            );
          }
          if (path == '/photography/photography') {
            return http.Response(
              jsonEncode({
                'data': [
                  _photo(1, 'Old Lehenga', created: '2025-01-01T00:00:00Z'),
                  _photo(2, 'New Saree',
                      category: 2, city: 'Goa', tags: ['saree'],
                      created: '2025-12-01T00:00:00Z'),
                  _photo(3, 'Sherwani', type: 3, category: 10, city: 'Nashik'),
                ],
              }),
              200,
            );
          }
          if (path == '/photography/filter') {
            return http.Response(
              jsonEncode({
                'data': [
                  _photo(2, 'New Saree', category: 2, city: 'Goa', tags: ['saree']),
                ],
              }),
              200,
            );
          }
          return http.Response('not found', 404);
        });

    test('sortPhotos: recent is newest first and stable; trending keeps order', () {
      final photos = [
        InspirationPhoto.fromJson(_photo(1, 'A', created: '2025-01-01T00:00:00Z')),
        InspirationPhoto.fromJson(_photo(2, 'B', created: '2025-12-01T00:00:00Z')),
        InspirationPhoto.fromJson({..._photo(3, 'C'), 'createdAt': null}),
        InspirationPhoto.fromJson({..._photo(4, 'D'), 'createdAt': null}),
      ];
      expect(sortPhotos(photos, PhotoSort.recent).map((p) => p.title), ['B', 'A', 'C', 'D']);
      expect(sortPhotos(photos, PhotoSort.trending).map((p) => p.title), ['A', 'B', 'C', 'D']);
    });

    test('matchesSearch covers title, city, photographer and tags', () {
      final p = InspirationPhoto.fromJson(_photo(2, 'New Saree', city: 'Goa', tags: ['silk']));
      expect(p.matchesSearch('saree'), isTrue);
      expect(p.matchesSearch('goa'), isTrue);
      expect(p.matchesSearch('darsh'), isTrue);
      expect(p.matchesSearch('SILK'), isTrue);
      expect(p.matchesSearch('mehndi'), isFalse);
    });

    test('fetchPhotos sends type, category and city to /photography/filter', () async {
      final api = PhotographyApi(client: server());
      await api.fetchPhotos(typeId: 1, categoryId: 2, city: ' Goa ');
      expect(requests.last.path, '/photography/filter');
      expect(requests.last.queryParameters,
          {'type': '1', 'category': '2', 'city': 'Goa'});
      await api.fetchPhotos();
      expect(requests.last.path, '/photography/photography');
    });

    testWidgets('search filters locally; sheet applies category + city on the server',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: PhotoIdeasView(api: PhotographyApi(client: server()))),
      ));
      await _settle(tester);

      // Default "Recent" order: newest first.
      final newY = tester.getTopLeft(find.text('New Saree')).dy;
      final oldY = tester.getTopLeft(find.text('Old Lehenga')).dy;
      expect(newY <= oldY, isTrue);

      await tester.enterText(find.byType(TextField).first, 'sherwani');
      await tester.pump();
      expect(find.text('Sherwani'), findsOneWidget);
      expect(find.text('Old Lehenga'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.tune_rounded));
      await _settle(tester);
      expect(find.text('Filter photos'), findsOneWidget);
      expect(find.text('Sherwani For Groom'), findsOneWidget);
      // Cities seen in the unfiltered load are offered.
      expect(find.text('Goa'), findsOneWidget);

      await tester.tap(find.text('Wedding Sarees'));
      await tester.pump();
      // The sheet scrolls when it is taller than the space it gets.
      await tester.ensureVisible(find.text('Goa'));
      await tester.tap(find.text('Goa'));
      await tester.pump();
      await tester.ensureVisible(find.text('Apply'));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await _settle(tester);

      expect(requests.last.path, '/photography/filter');
      expect(requests.last.queryParameters['category'], '2');
      expect(requests.last.queryParameters['city'], 'Goa');
      expect(find.text('New Saree'), findsOneWidget);
      expect(find.text('Old Lehenga'), findsNothing);
      // Active filters shown as removable chips.
      expect(find.text('Wedding Sarees'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await _settle(tester);
      expect(requests.last.path, '/photography/photography');
      expect(find.text('Old Lehenga'), findsOneWidget);
    });
  });

  group('Blog category filter', () {
    Map<String, dynamic> blog(int id, String title) => {
          'id': '$id',
          'title': title,
          'shortDescription': 'About $title',
          'image': 'https://cdn.example/b$id.jpg',
          'author': 'Admin',
          'postDate': '2026-09-16T07:56:38.457Z',
        };

    MockClient server() => MockClient((req) async {
          requests.add(req.url);
          final path = req.url.path;
          final q = req.url.queryParameters;
          if (path == '/blog-categories/all') {
            final type = q['type'];
            final data = {
              'browse_by_category': [
                {'id': 3, 'name': 'Wedding Songs and Videos', 'type': 'browse_by_category'},
              ],
              'popular_section': [
                {'id': 9, 'name': 'South Indian wedding', 'type': 'popular_section'},
              ],
              'most_searched': [
                {'id': 25, 'name': 'Bridal Mehendi Designs', 'type': 'most_searched'},
              ],
            }[type];
            return http.Response(jsonEncode({'success': true, 'data': data ?? []}), 200);
          }
          if (path == '/blogs/all') {
            final data = switch (q['categoryId']) {
              null => [blog(16, 'Song Post'), blog(1, 'Mehendi Post')],
              '3' => [blog(16, 'Song Post')],
              '25' => [blog(1, 'Mehendi Post')],
              _ => <Map>[],
            };
            return http.Response(jsonEncode({'success': true, 'data': data}), 200);
          }
          if (path == '/blogs/search') {
            return http.Response(
              jsonEncode({'success': true, 'data': {'results': []}}),
              200,
            );
          }
          return http.Response('{}', 404);
        });

    test('category labels use "&" like the website menu', () {
      final c = BlogCategory.fromJson({'id': 3, 'name': 'Wedding Songs and Videos'});
      expect(c.label, 'Wedding Songs & Videos');
    });

    testWidgets('chips and the topics sheet reload with categoryId + type',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: BlogListView(api: BlogApi(client: server()))),
      ));
      await _settle(tester);
      expect(find.text('Song Post'), findsOneWidget);
      expect(find.text('Mehendi Post'), findsOneWidget);
      expect(
        requests.where((u) =>
            u.path == '/blog-categories/all' && u.queryParameters['status'] == 'active'),
        hasLength(3),
      );

      await tester.ensureVisible(find.text('Wedding Songs & Videos'));
      await tester.pump();
      await tester.tap(find.text('Wedding Songs & Videos'));
      await _settle(tester);
      final last = requests.lastWhere((u) => u.path == '/blogs/all');
      expect(last.queryParameters,
          {'categoryId': '3', 'type': 'browse_by_category'});
      expect(find.text('Song Post'), findsOneWidget);
      expect(find.text('Mehendi Post'), findsNothing);

      // The chip row scrolled right to reach the chip; scroll back.
      await tester.drag(
        find.byWidgetPredicate(
            (w) => w is ListView && w.scrollDirection == Axis.horizontal),
        const Offset(600, 0),
      );
      await tester.pump();
      await tester.tap(find.text('More topics'));
      await _settle(tester);
      expect(find.text('Popular Sections'), findsOneWidget);
      expect(find.text('South Indian wedding'), findsOneWidget);
      await tester.tap(find.text('Bridal Mehendi Designs'));
      await _settle(tester);
      final last2 = requests.lastWhere((u) => u.path == '/blogs/all');
      expect(last2.queryParameters,
          {'categoryId': '25', 'type': 'most_searched'});
      expect(find.text('Mehendi Post'), findsOneWidget);
      expect(find.text('Song Post'), findsNothing);
      // The picked topic shows in the chip row even though it is not a
      // "Browse by Category" chip.
      expect(find.text('Bridal Mehendi Designs'), findsOneWidget);

      await tester.ensureVisible(find.text('All'));
      await tester.pump();
      await tester.tap(find.text('All'));
      await _settle(tester);
      expect(requests.lastWhere((u) => u.path == '/blogs/all').queryParameters, isEmpty);
      expect(find.text('Song Post'), findsOneWidget);
    });
  });

  group('Real weddings filters', () {
    test('realWeddingMatches mirrors the website predicate', () {
      final w = RealWedding.fromJson(_wedding(42, 'Asha & Ravi'));
      expect(w.culture, 'Maharashtrian');
      expect(realWeddingMatches(w), isTrue);
      expect(realWeddingMatches(w, query: 'ravi'), isTrue);
      expect(realWeddingMatches(w, query: 'nash'), isTrue);
      expect(realWeddingMatches(w, query: 'goa'), isFalse);
      expect(realWeddingMatches(w, city: 'nashik'), isTrue);
      expect(realWeddingMatches(w, city: 'Pune'), isFalse);
      expect(realWeddingMatches(w, culture: 'maharashtrian'), isTrue);
      expect(realWeddingMatches(w, culture: 'Tamil'), isFalse);
      expect(realWeddingMatches(w, theme: 'Pocket Friendly Stunners'), isTrue);
      expect(realWeddingMatches(w, theme: 'Classic'), isFalse);

      final draft = RealWedding.fromJson(_wedding(1, 'Draft', status: 'draft'));
      expect(realWeddingMatches(draft), isFalse);
    });

    test('cultures parse from a JSON string or a comma list', () {
      expect(RealWedding.fromJson(_wedding(1, 'x', cultures: '["Tamil","Sindhi"]')).culture,
          'Tamil');
      expect(RealWedding.fromJson(_wedding(1, 'x', cultures: 'Sindhi, Tamil')).cultures,
          ['Sindhi', 'Tamil']);
      expect(RealWedding.fromJson({..._wedding(1, 'x'), 'cultures': null, 'culture': 'Muslim'})
          .culture, 'Muslim');
    });

    MockClient server() => MockClient((req) async {
          requests.add(req.url);
          switch (req.url.path) {
            case '/realwedding/public/':
              return http.Response(
                jsonEncode({
                  'success': true,
                  'weddings': [
                    _wedding(1, 'Nashik Story'),
                    _wedding(2, 'Chennai Story',
                        city: 'Chennai', cultures: ['Tamil'], themes: ['Classic']),
                    _wedding(3, 'Hidden Draft', status: 'draft'),
                  ],
                }),
                200,
              );
            case '/real-wedding-culture/public':
              return http.Response(
                jsonEncode({
                  'cultures': [
                    {'id': 1, 'name': 'Maharashtrian'},
                    {'id': 3, 'name': 'Tamil'},
                  ],
                }),
                200,
              );
            case '/geo/countries/India/cities':
              return http.Response(
                jsonEncode({'cities': ['Agra', 'Chennai', 'Nashik']}),
                200,
              );
          }
          return http.Response('{}', 404);
        });

    testWidgets('search, culture and city filters', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RealWeddingsListView(api: RealWeddingsApi(client: server())),
        ),
      ));
      await _settle(tester);
      expect(find.text('Nashik Story'), findsOneWidget);
      expect(find.text('Chennai Story'), findsOneWidget);
      expect(find.text('Hidden Draft'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'chennai');
      await tester.pump();
      expect(find.text('Nashik Story'), findsNothing);
      expect(find.text('Chennai Story'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pump();
      expect(find.text('Nashik Story'), findsOneWidget);

      await tester.tap(find.text('Culture'));
      await _settle(tester);
      expect(find.text('All Cultures'), findsOneWidget);
      await tester.tap(find.text('Tamil'));
      await _settle(tester);
      expect(find.text('Nashik Story'), findsNothing);
      expect(find.text('Chennai Story'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pump();

      await tester.tap(find.text('City'));
      await _settle(tester);
      // Wedding cities first, then the rest of the India list.
      expect(find.text('Agra'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'nas');
      await tester.pump();
      expect(find.text('Agra'), findsNothing);
      await tester.tap(find.text('Nashik').last);
      await _settle(tester);
      expect(find.text('Nashik Story'), findsOneWidget);
      expect(find.text('Chennai Story'), findsNothing);
    });
  });
}
