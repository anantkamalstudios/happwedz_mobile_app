import 'package:flutter_test/flutter_test.dart';
import 'package:happy_wedz/vendor/vendor_listing_utils.dart';

void main() {
  group('vendorWebShareUrl (web GridView handleCardClick)', () {
    test('non-venue → /vendors/<subcategory>/<city>/<row slug>', () {
      final url = vendorWebShareUrl(
        {
          'slug': 'aicatch-films-hyderabad-94401',
          'attributes': {
            'URL': 'https://www.happywedz.com/profile/AiCatch-Films-1544045',
          },
          'subcategory': {'name': 'Photographers'},
        },
        isVenue: false,
        city: 'Hyderabad',
      );
      expect(
        url,
        'https://www.happywedz.com/vendors/photographers/hyderabad/'
        'aicatch-films-hyderabad-94401',
      );
    });

    test('venue → /wedding-venues/<main city>/<slug>', () {
      final url = vendorWebShareUrl(
        {'slug': 'nikhil-banquet-hall-nashik-12'},
        isVenue: true,
        city: 'Gangapur Road, Nashik',
      );
      expect(
        url,
        'https://www.happywedz.com/wedding-venues/nashik/nikhil-banquet-hall-nashik-12',
      );
    });

    test('no row slug → slug from the name; no city → "all"', () {
      final url = vendorWebShareUrl(
        {
          'attributes': {'vendor_name': 'Feelings Beauty Spa & Salon'},
          'subcategory': {'name': 'Bridal Makeup'},
        },
        isVenue: false,
      );
      expect(
        url,
        'https://www.happywedz.com/vendors/bridal-makeup/all/feelings-beauty-spa-salon',
      );
    });

    test('nothing to build a slug from → empty', () {
      expect(vendorWebShareUrl(const {}, isVenue: false), '');
    });
  });
}
