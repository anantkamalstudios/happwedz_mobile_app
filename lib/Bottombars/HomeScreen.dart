import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shimmer/shimmer.dart';

import 'package:video_player/video_player.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_wedz/core/config/api_config.dart';
import '../core/core.dart';
import '../core/services/selected_city.dart';
import '../core/services/city_locator.dart';
import '../core/services/response_cache.dart';
import '../core/services/vendor_visibility.dart';
import '../WedChecklist/ChecklistScreen.dart';
import '../planning/planning_tab_screen.dart';
import '../Wishlist/Wishlistscreen.dart';
import '../ai_chat_screen/ai_chat_screen.dart';
import '../budget/budget.dart';
import '../einvite1/einvite.dart';
import '../guestlist/guestlist.dart';
import '../ideas.dart';
import '../authservice.dart';
import '../main.dart';
import '../profile.dart';
import '../vendor/vendordetailsscreen.dart';
import '../vendor/vendor_row.dart' show vendorAbsoluteUrl;
import '../blog/blog_api.dart';
import '../blog/blog_article_page.dart';
import 'Vendor.dart';
// import 'VenuesScreen.dart'; // tab replaced by VendorServicesScreen
// import 'designstudio1.dart'; // Studio tab hidden for now; restore with it.
import 'morescreen.dart';
import '../notifications/notifications_screen.dart';
import '../notifications/push_service.dart';

// AUDIT NOTE:
// `HomeScreen` (this class and `_HomeScreenState`, roughly lines 27–950) is an
// OLDER, SUPERSEDED home page. The live dashboard is `WeddingHomePage` further
// down this file — that is what `BottomBars._screens[0]` builds. Nothing
// outside this class ever constructs `HomeScreen`; its only reference is its
// own line-735 self-push.
//
// Because it is dead, the problems inside it do not reach users, but they are
// recorded here so nobody revives it as-is:
//   • every card list ("Popular venues", "Photographer for you", …) is a
//     HARDCODED list — no API call anywhere in the class;
//   • "View all" (line ~462) has an empty body with a `// TODO: navigate`;
//   • it uses `GoogleFonts.getFont('Poltawski Nowy')` and `GoogleFonts.inter`,
//     the only two places in the app that step outside the Poppins system;
//   • `_selectedCity` is fixed to "Nashik", and `_selectedIndex`/`_onItemTapped`
//     are dead (the analyzer's unused_field/unused_element warnings for this
//     file all originate here).
//
// It is NOT commented out because it is ~900 lines with interleaved helpers;
// removing it is a separate, deliberate change for the project owner to make.
// Do not remove without confirming with the project owner.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  String _selectedCity = "Nashik"; // default city

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  // ---- Data (provided by you) ----
  final List<Map<String, String>> categories = [
    {
      'label': 'Wedding Planners',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F16f94e39e234e6b289ab14b5e39c8bf7094fe42bEllipse%202.png?alt=media&token=126f43e7-fd80-4323-8f94-13f102b01688',
    },
    {
      'label': 'Photographer',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F2289effba6425753bdc3f31d0c8ad1733a49f17cEllipse%203.png?alt=media&token=50dae8bf-2c7d-4b69-a847-a88432b235b6',
    },
    {
      'label': 'Venues',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F138e7fc800113229c148bb8e1c42d934b661828bEllipse%204.png?alt=media&token=cdb01134-472d-448c-8530-ae7557a78233',
    },
    {
      'label': 'Bridal makeup',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2Fda0399cee2bfa8d62a8b2df83c21d7abf14fe7c0Ellipse%205.png?alt=media&token=5c7554ea-e064-4a0e-9fac-9fe9a779da08',
    },
    {
      'label': 'All Categories',
      'image':
          'https://storage.googleapis.com/codeless-app.appspot.com/uploads%2Fimages%2F0S6hNdKIozJ1iLSN3vLs%2F74d0bec9-682b-4ea0-8c61-f23d309a3de7.png',
    },
  ];

  final List<Map<String, String>> venueCards = [
    {
      'title': 'Fort Jadhavgadh, Pune',
      'sub': 'Saswad',
      'price': '₹ 2,899 per plate',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F3320dd2b76b74cf8a9f7aae754140bf4d9c7e3a0Rectangle%20266.png?alt=media&token=e95fe0b1-9f12-41d3-b034-384776687509',
    },
    {
      'title': 'Gharkul Lawns',
      'sub': 'Erandwane',
      'price': '₹ 899 per plate',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F0601b946dc3b99b0aa992f4edf934ffc69ee254cRectangle%20266.png?alt=media&token=489fdb30-84e0-4f11-9a27-629eb6f5c2cc',
    },
  ];

  final List<Map<String, String>> photographerCards = [
    {
      'title': 'Fearless Pheras',
      'sub': 'Pune',
      'price': '₹ 55,000 per Day',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F3320dd2b76b74cf8a9f7aae754140bf4d9c7e3a0Rectangle%20266.png?alt=media&token=b58eea4b-0ec1-4562-bdce-af7fd3a2dc96',
    },
    {
      'title': 'Firefly Photography',
      'sub': 'Pune',
      'price': '₹ 55,000 per Day',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F0601b946dc3b99b0aa992f4edf934ffc69ee254cRectangle%20266.png?alt=media&token=28367d39-ef9a-4d56-ada5-d49683b3d515',
    },
  ];

  final List<Map<String, String>> trendingCards = [
    {
      'title': 'Bridal busy we’re crushing on! outfits',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F34ea5a1fe5bd5adb6c68ba2f0e1fa6bcc8470ba0Rectangle%20268.png?alt=media&token=847a1794-95a5-4fb4-961d-e2642efc2a63',
    },
    {
      'title': 'A Beachside Wedding Dipped In Pastels',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F3320dd2b76b74cf8a9f7aae754140bf4d9c7e3a0Rectangle%20266.png?alt=media&token=bd975947-2c06-40c6-8c0b-11482c43b783',
    },
  ];

  final List<Map<String, String>> readCards = [
    {
      'title': 'Bridal busy we’re crushing on! outfits & Accessories',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F34ea5a1fe5bd5adb6c68ba2f0e1fa6bcc8470ba0Rectangle%20266.png?alt=media&token=bd975947-2c06-40c6-8c0b-11482c43b783',
    },
    {
      'title':
          'A Beachside Wedding Dipped In Pastels, Sunshine & A Decade Of Love',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F3320dd2b76b74cf8a9f7aae754140bf4d9c7e3a0Rectangle%20266.png?alt=media&token=cb4544a5-d80b-4d6b-807f-20024e958026',
    },
  ];
  final List<Map<String, String>> _navItems = [
    {"label": "Home", "icon": "assets/icons/home.png"},
    {"label": "Vendors", "icon": "assets/icons/vendor.png"},
    {"label": "Inspiration", "icon": "assets/icons/inspiration.png"},
    {"label": "Shop", "icon": "assets/icons/shop.png"},
    {"label": "Profile", "icon": "assets/icons/profile.png"},
  ];
  // ---- Helpers ----

  // clamp double between min and max (simple utility)
  double clampDouble(double value, double min, double max) =>
      value < min ? min : (value > max ? max : value);

  // Build circular category item (image + label)
  Widget buildCategoryItem(double circleSize, Map<String, String> item) {
    return SizedBox(
      width: circleSize + 20,
      child: Column(
        children: [
          Container(
            width: circleSize,
            height: circleSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(width: 2, color: const Color(0xFFFBAA47)),
              image: DecorationImage(
                image: NetworkImage(item['image']!),
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Flexible(
            child: Text(
              item['label'] ?? '',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // Generic horizontal card used for venues / trending / photographer
  Widget buildCardItemHorizontal(
    Map<String, String> card,
    double cardWidth, {
    double? cardHeightOverride,
  }) {
    final double cardHeight = cardHeightOverride ?? 220;

    return SizedBox(
      width: cardWidth,
      height: cardHeight,
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0x11E83580)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3F000000),
              offset: Offset(0, 4),
              blurRadius: 4,
            ),
          ],
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top image
            SizedBox(
              height: 120,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                ),
                child: NetworkImageWidget(
                  url: card['image'] ?? '',
                  fit: BoxFit.cover,
                ),
              ),
            ),

            // Details
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card['title'] ?? '',
                    style: GoogleFonts.getFont(
                      'Poltawski Nowy',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    card['sub'] ?? '',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: Colors.grey[800],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    card['price'] ?? '',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _smallToolCard({
    required String title,
    required String subtitle,
    required String image,
    required double width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0x11E83580)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Stack(
        children: [
          // 🔹 Main content
          Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: 56, height: 56, child: Image.asset(image)),
              const SizedBox(height: 6),
              Flexible(
                fit: FlexFit.loose,
                child: Text(
                  title,
                  style: GoogleFonts.poppins(fontSize: 11),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: GoogleFonts.poppins(fontSize: 9, color: Colors.grey),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),

          // 🔹 Arrow in top-right corner
          Positioned(
            top: 0,
            right: 0,
            child: Icon(
              Icons.arrow_forward_ios,
              size: 12,
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _readCardHorizontal({
    required String title,
    required String image,
    required double width,
  }) {
    return Container(
      width: width,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3F000000),
            offset: Offset(0, 4),
            blurRadius: 4,
          ),
        ],
        color: Colors.white,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(10),
            ),
            child: NetworkImageWidget(
              url: image,
              width: width * 0.36,
              height: 100,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                title,
                style: GoogleFonts.getFont('Poltawski Nowy', fontSize: 14),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- Build ----
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final circleSize = clampDouble(width * 0.14, 50, 80);
    final height = MediaQuery.of(context).size.height;
    final trendingCardW = clampDouble(width * 0.72, 200, 380);
    final readCardW = clampDouble(width * 0.72, 220, 380);
    final double screenWidth = width;
    final double smallCardW = (screenWidth * 0.62).clamp(180.0, 260.0);
    const double cardH = 220;

    return Scaffold(
      appBar: AppBar(
        title: Text('HappyWeds', style: GoogleFonts.poppins()),
        backgroundColor: const Color(0xFFE83580),
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Category horizontal list (circular images)
              SizedBox(
                height: circleSize + 46,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) =>
                      buildCategoryItem(circleSize, categories[index]),
                ),
              ),
              const SizedBox(height: 16),

              // Tools section
              Text(
                'Wedding Planning tools',
                style: GoogleFonts.getFont('Poltawski Nowy', fontSize: 16),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 120,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _smallToolCard(
                      title: 'Build your Digital E-invites',
                      subtitle: 'Let’s get started',
                      image: 'assets/tool1.png',
                      // 'https://storage.googleapis.com/codeless-app.appspot.com/uploads%2Fimages%2F0S6hNdKIozJ1iLSN3vLs%2F0a9710d1-dcde-45a6-8b5e-35c944279b1f.png',
                      width: 140,
                    ),
                    const SizedBox(width: 12),
                    _smallToolCard(
                      title: 'Your shortlisted vendor',
                      subtitle: 'Browse vendors',
                      image: 'assets/tool2.png',
                      // 'https://storage.googleapis.com/codeless-app.appspot.com/uploads%2Fimages%2F0S6hNdKIozJ1iLSN3vLs%2Fa10c8360-0438-45ee-914b-52837cb3d480.png',
                      width: 140,
                    ),
                    const SizedBox(width: 12),
                    _smallToolCard(
                      title: 'Your Favourite ideas',
                      subtitle: 'Add a favourite',
                      image: 'assets/tool3.png',
                      // 'https://storage.googleapis.com/codeless-app.appspot.com/uploads%2Fimages%2F0S6hNdKIozJ1iLSN3vLs%2F57c23620-f845-42ed-9092-416ab6f7859d.png',
                      width: 140,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Venues heading and 'View all' button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Venues in your city',
                    style: GoogleFonts.getFont('Poltawski Nowy', fontSize: 16),
                  ),
                  TextButton(
                    onPressed: () {},
                    child: Text(
                      'View all',
                      style: GoogleFonts.inter(color: const Color(0xFFA60F93)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Venues horizontal cards
              SizedBox(
                height: cardH,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: venueCards.length,
                  itemBuilder: (context, i) => buildCardItemHorizontal(
                    venueCards[i],
                    smallCardW,
                    cardHeightOverride: cardH,
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Photographer section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Photographer for you',
                    style: GoogleFonts.getFont('Poltawski Nowy', fontSize: 16),
                  ),
                  TextButton(
                    onPressed: () {
                      // TODO: navigate
                    },
                    child: Text(
                      'View all',
                      style: GoogleFonts.inter(color: const Color(0xFFA60F93)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: smallCardW * 0.9,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: photographerCards.length,
                  itemBuilder: (context, i) =>
                      buildCardItemHorizontal(photographerCards[i], smallCardW),
                ),
              ),
              const SizedBox(height: 18),
              // 🔹 Wrap in a Stack so white card overlaps pink card
              Stack(
                clipBehavior: Clip.none,
                children: [
                  // Gradient progress panel (Tasks)
                  Container(
                    width: double.infinity,
                    height: height * 0.20,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: const LinearGradient(
                        colors: [Color(0xFFd8366f), Color(0xFFf97316)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Stack(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "0/73",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: width * 0.07,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                "Task done",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  width: 3,
                                ),
                              ),
                              child: const Center(
                                child: Text(
                                  "0%",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Upcoming tasks white card (overlapping bottom)
                  Positioned(
                    bottom: -80, // 🔹 adjust overlap
                    left: 0,
                    right: 0,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Upcoming tasks",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: const [
                              Icon(Icons.circle, size: 12, color: Colors.pink),
                              SizedBox(width: 10),
                              Text(
                                "Browse and save outfit photos",
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Icon(
                                Icons.circle,
                                size: 12,
                                color: Colors.grey[400],
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                "Research venue options",
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Trending Today
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Trending Today',
                    style: GoogleFonts.getFont('Poltawski Nowy', fontSize: 16),
                  ),
                  Text(
                    '#ivory-lehenga',
                    style: GoogleFonts.getFont(
                      'Poltawski Nowy',
                      color: const Color(0xFFE83580),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: trendingCardW * 0.9,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: trendingCards.length,
                  itemBuilder: (context, i) =>
                      buildCardItemHorizontal(trendingCards[i], trendingCardW),
                ),
              ),
              const SizedBox(height: 18),

              // Promo image w/ text overlay
              Container(
                width: double.infinity,
                height: 140,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  image: const DecorationImage(
                    image: NetworkImage(
                      'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2Fda0399cee2bfa8d62a8b2df83c21d7abf14fe7c0Rectangle%20269.png?alt=media&token=ab82efe7-34cd-404b-9da2-01515f372f47',
                    ),
                    fit: BoxFit.cover,
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  alignment: Alignment.bottomLeft,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: 0.35),
                        Colors.transparent,
                      ],
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'HappyWeds Services',
                        style: GoogleFonts.getFont(
                          'Poltawski Nowy',
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'plan your dream wedding in your budget',
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Two-column ideas section
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: NetworkImageWidget(
                        url:
                            'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F1056d056a37e91a97da6758a70e2dada5d0a4f38Rectangle%20266.png?alt=media&token=36044e03-5eab-492d-8ed5-0e1fbf35dfd0',
                        height: 140,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Wedding ideas',
                          style: GoogleFonts.getFont(
                            'Poltawski Nowy',
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Wedding day bridal portrait',
                          style: GoogleFonts.getFont(
                            'Poltawski Nowy',
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Romantic couple shot',
                          style: GoogleFonts.getFont(
                            'Poltawski Nowy',
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Interesting reads horizontal cards
              Text(
                'Interesting reads',
                style: GoogleFonts.getFont('Poltawski Nowy', fontSize: 16),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 120,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: readCards.length,
                  itemBuilder: (context, i) => _readCardHorizontal(
                    title: readCards[i]['title']!,
                    image: readCards[i]['image']!,
                    width: readCardW,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),

      // ---- Bottom Navigation Bar (custom styled to match design) ----
      bottomNavigationBar: Container(
        height: 83,
        decoration: const BoxDecoration(color: Color(0xFFE83580)),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // Home
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedIndex = 0);
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const HomeScreen()),
                    );
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_selectedIndex == 0)
                        Container(width: 40, height: 2, color: Colors.white),
                      const SizedBox(height: 6),
                      Image.asset(
                        'assets/homeicon.png',
                        width: 24,
                        height: 24,
                        color: _selectedIndex == 0
                            ? Colors.white
                            : Colors.white,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Home',
                        style: GoogleFonts.poppins(
                          color: _selectedIndex == 0
                              ? Colors.white
                              : Colors.white,
                          fontSize: 12,
                          fontWeight: _selectedIndex == 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),

                // Venues
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedIndex = 1);
                    // Navigator.pushReplacement(
                    //   context,
                    //   MaterialPageRoute(builder: (_) => const VenuesScreen()),
                    // );
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_selectedIndex == 1)
                        Container(width: 40, height: 2, color: Colors.white),
                      const SizedBox(height: 6),
                      Image.asset(
                        'assets/venue.png',
                        width: 24,
                        height: 24,
                        color: _selectedIndex == 1
                            ? Colors.white
                            : Colors.white,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Venues',
                        style: GoogleFonts.poppins(
                          color: _selectedIndex == 1
                              ? Colors.white
                              : Colors.white,
                          fontSize: 12,
                          fontWeight: _selectedIndex == 1
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),

                // Spacer for FAB
                const SizedBox(width: 56),

                // Vendors
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedIndex = 2);
                    // Navigator.pushReplacement(
                    //   context,
                    //   MaterialPageRoute(builder: (_) => const VendorsScreen()),
                    // );
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_selectedIndex == 2)
                        Container(width: 40, height: 2, color: Colors.white),
                      const SizedBox(height: 6),
                      Image.asset(
                        'assets/vendor.png',
                        width: 24,
                        height: 24,
                        color: _selectedIndex == 2
                            ? Colors.white
                            : Colors.white,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Vendors',
                        style: GoogleFonts.poppins(
                          color: _selectedIndex == 2
                              ? Colors.white
                              : Colors.white,
                          fontSize: 12,
                          fontWeight: _selectedIndex == 2
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),

                // More
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedIndex = 3);
                    // Navigator.pushReplacement(
                    //   context,
                    //   MaterialPageRoute(builder: (_) => const MoreScreen()),
                    // );
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_selectedIndex == 3)
                        Container(width: 40, height: 2, color: Colors.white),
                      const SizedBox(height: 6),
                      Image.asset(
                        'assets/menuicon.png',
                        width: 24,
                        height: 24,
                        color: _selectedIndex == 3
                            ? Colors.white
                            : Colors.white,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'More',
                        style: GoogleFonts.poppins(
                          color: _selectedIndex == 3
                              ? Colors.white
                              : Colors.white,
                          fontSize: 12,
                          fontWeight: _selectedIndex == 3
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Center floating avatar — opens the Shaadi AI assistant
            // (same destination/API as the gif FAB on WeddingHomePage's
            // search bar: AiChatScreen, backed by
            // shaadiai.happywedz.com/api/user_chat).
            Positioned(
              top: -18,
              left: MediaQuery.of(context).size.width / 2 - 28,
              child: Pressable(
                scale: 0.92,
                onTap: () {
                  Navigator.push(
                    context,
                    AnimatedPageRoute(
                      page: const AiChatScreen(),
                      style: PageTransitionStyle.scaleFade,
                    ),
                  );
                },
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    image: const DecorationImage(
                      image: AssetImage('assets/virtualstudio.jpg'),
                      fit: BoxFit.cover,
                    ),
                    border: Border.all(width: 4, color: Color(0xFFE83580)),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x3F000000),
                        spreadRadius: 0,
                        offset: Offset(0, 4),
                        blurRadius: 4,
                      ),
                    ],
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

class WeddingHomePage extends StatefulWidget {
  const WeddingHomePage({super.key});

  @override
  State<WeddingHomePage> createState() => _WeddingHomePageState();
}

class _WeddingHomePageState extends State<WeddingHomePage> {
  int _selectedIndex = 0;

  // global loading overlay toggled while initial data loads
  bool isLoading = true;

  // search / location
  bool _showSearch = false;
  String? _selectedCountry;
  String? _selectedState;
  String? _selectedCity;
  TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // vendor search (all categories, scoped to the picked city)
  Timer? _searchDebounce;
  List<dynamic> _searchResults = [];
  bool _isSearching = false;
  int _searchTotal = 0;

  /// Incremented per request so a slow response for an older query cannot
  /// overwrite the results of a newer one.
  int _searchRequestId = 0;

  /// Suggestions are a shortlist, not a results page.
  // static const int _searchPageSize = 8;
  /// The website's typeahead asks for 30 (MainSearch.jsx).
  static const int _searchPageSize = 30;

  /// The last search failed (network/HTTP) — shown as an error, not as
  /// "No vendors matched".
  bool _searchFailed = false;

  // city loader
  bool _isLoadingCities = false;
  List<String> _cities = [];

  /// Where [_selectedCity] came from: `auto` (detected from the device) or
  /// `manual` (picked in the city search, including "All cities"). A manual
  /// pick is never overwritten by detection.
  String? _citySource;

  /// True while the device location is being turned into a city.
  bool _detectingCity = false;

  /// Bumped per rail request, so a slow answer for an older city (say the
  /// 7-9 s nationwide list) cannot overwrite the rail for the current one.
  int _venuesRequestId = 0;
  int _photographersRequestId = 0;

  /// No home request may leave its section shimmering forever.
  static const Duration _requestTimeout = Duration(seconds: 25);

  // horizontal categories
  List<VendorCategory> horizontalCategories = [];
  bool isLoadingCategories = true;

  // venues & photographers (raw responses)
  List<dynamic> venues = [];
  List<dynamic> photographers = [];
  bool isLoadingVenues = true;
  bool isLoadingPhotographers = true;

  // real weddings & blogs
  List<dynamic> realWeddings = [];
  List<dynamic> blogPosts = [];
  bool isLoadingRealWeddings = true;
  bool isLoadingBlogPosts = true;

  // ✅ Checklist State Variables
  int completedCount = 0;
  int totalTasks = 0;
  List<HomeChecklistTask> upcomingTasks = [];
  bool checklistLoading = false;

  /// Task ids currently being marked done from the home card, so the row can
  /// show its own spinner without blocking the rest of the card.
  final Set<String> _completingTaskIds = {};

  // Dashboard summary cards — budget/guests/wishlist, same lightweight
  // "fetch just the summary" pattern as the checklist card above, mirroring
  // React's Wedding.jsx dashboard-home tab (src (1)/src).
  double budgetTotal = 0;
  double budgetSpent = 0;
  bool budgetLoading = false;

  int totalGuestsCount = 0;
  int attendingGuestsCount = 0;
  bool guestsLoading = false;

  int wishlistCount = 0;
  bool wishlistLoading = false;

  DateTime? weddingDate;

  /// SharedPreferences key holding the city the user last picked.
  static const String _cityPrefsKey = 'selected_city';

  /// `auto` or `manual` — see [_citySource].
  static const String _citySourcePrefsKey = 'selected_city_source';

  /// Set once the user has refused the location prompt, so the app does not
  /// ask again on every launch. "Use my current location" still asks.
  static const String _locationDeclinedPrefsKey = 'location_prompt_declined';

  @override
  void initState() {
    super.initState();
    _wasSignedIn = AuthSession.instance.isAuthenticated;
    AuthSession.instance.addListener(_onAuthChanged);
    _bootstrap();
    loadStories();
    _loadChecklistSummary();
    _loadBudgetSummary();
    _loadGuestSummary();
    _loadWishlistSummary();
  }

  bool _wasSignedIn = false;

  /// This tab lives in the shell's IndexedStack and is not rebuilt when a
  /// guest signs in from somewhere else, so the personal dashboard reloads
  /// itself. (Logout rebuilds the whole shell, clearing it.)
  void _onAuthChanged() {
    final signedIn = AuthSession.instance.isAuthenticated;
    if (signedIn && !_wasSignedIn && mounted) {
      _loadChecklistSummary();
      _loadBudgetSummary();
      _loadGuestSummary();
      _loadWishlistSummary();
    }
    _wasSignedIn = signedIn;
  }

  /// Opens one of the personal planning tools, asking a guest to sign in
  /// first; refreshes the matching dashboard figure on the way back.
  Future<void> _openPersonal(
    Widget page, {
    required String reason,
    Future<void> Function()? thenReload,
  }) async {
    final signedIn = await requireAuthentication(context, reason: reason);
    if (!signedIn || !mounted) return;
    await Navigator.of(context).push(AnimatedPageRoute(page: page));
    if (thenReload != null) await thenReload();
  }

  /// Restores the saved city *before* the first fetch so the home page opens
  /// on the user's city instead of the nationwide list.
  // Previous start-up, kept for reference:
  // Future<void> _bootstrap() async {
  //   await _restoreSelectedCity();
  //   await _loadInitialData();
  // }

  /// Opens on the saved city (and the cached rails) at once, and — unless
  /// the user picked a city by hand — detects the current city alongside,
  /// switching the city rails over when it differs.
  Future<void> _bootstrap() async {
    final declined = await _restoreSelectedCity();
    final load = _loadInitialData();
    if (_citySource != 'manual') {
      unawaited(_autoDetectCity(prompt: !declined));
    }
    await load;
  }

  /// Restores the saved city and its source. Returns whether the user has
  /// already declined the location prompt.
  Future<bool> _restoreSelectedCity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_cityPrefsKey);
      var source = prefs.getString(_citySourcePrefsKey);
      // A city saved before detection existed was picked by hand.
      if (source == null && saved != null && saved.isNotEmpty) {
        source = 'manual';
      }
      if (mounted) {
        setState(() {
          if (saved != null && saved.isNotEmpty) _selectedCity = saved;
          _citySource = source;
        });
        SelectedCity.set(_selectedCity);
      }
      return prefs.getBool(_locationDeclinedPrefsKey) ?? false;
    } catch (e) {
      debugPrint('Could not restore selected city: $e');
      return false;
    }
  }

  /// Turns the device location into a city and applies it.
  ///
  /// [explicit] is the picker's "Use my current location": it always asks
  /// for permission, overrides a manual pick, and says why when it fails.
  Future<void> _autoDetectCity({
    required bool prompt,
    bool explicit = false,
  }) async {
    if (_detectingCity) return;
    setState(() => _detectingCity = true);
    final result = await CityLocator.detect(prompt: prompt || explicit);
    if (!mounted) return;
    setState(() => _detectingCity = false);

    if (!result.ok) {
      final failure = result.failure!;
      if (failure == CityDetectFailure.denied ||
          failure == CityDetectFailure.deniedForever) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_locationDeclinedPrefsKey, true);
        } catch (_) {}
      }
      if (explicit && mounted) _explainDetectFailure(failure);
      return;
    }

    // A city picked by hand while detection ran wins.
    if (!explicit && _citySource == 'manual') return;

    final city = result.city!;
    final changed = city != _selectedCity;
    setState(() {
      _selectedCity = city;
      _citySource = 'auto';
    });
    SelectedCity.set(city);
    await _persistSelectedCity(city, source: 'auto');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_locationDeclinedPrefsKey);
    } catch (_) {}
    if (changed) await _loadCityScopedSections();
  }

  void _explainDetectFailure(CityDetectFailure failure) {
    final message = switch (failure) {
      CityDetectFailure.serviceOff =>
        'Turn on location services to detect your city.',
      CityDetectFailure.denied =>
        'Location permission is needed to detect your city.',
      CityDetectFailure.deniedForever =>
        'Location is turned off for HappyWedz. Allow it in Settings.',
      CityDetectFailure.noFix || CityDetectFailure.noAddress =>
        "We couldn't detect your city. Please pick it from the list.",
    };
    final canFix =
        failure == CityDetectFailure.serviceOff ||
        failure == CityDetectFailure.deniedForever;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: canFix
            ? SnackBarAction(
                label: 'Settings',
                onPressed: () => CityLocator.openSettings(failure),
              )
            : null,
      ),
    );
  }

  // -------- VENDOR SEARCH --------
  /// Debounces typing so a request goes out once the user pauses rather than
  /// on every keystroke.
  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    _searchDebounce?.cancel();

    final query = value.trim();
    // The website starts searching at 2 characters.
    if (query.length < 2) {
      // Drop any in-flight response for the text that was just cleared.
      _searchRequestId++;
      setState(() {
        _searchResults = [];
        _searchTotal = 0;
        _isSearching = false;
      });
      return;
    }

    _searchDebounce = Timer(
      // const Duration(milliseconds: 400),
      const Duration(milliseconds: 500), // website debounce
      () => _runSearch(query),
    );
  }

  /// Searches every vendor category at once, narrowed to the picked city.
  ///
  /// Note: `image_exists=true` is deliberately NOT sent here. It is right for
  /// the image-first home rails, but it drops most matches — `search=mayur`
  /// returns 33 results without it and 0 with it.
  Future<void> _runSearch(String query) async {
    final requestId = ++_searchRequestId;
    setState(() {
      _isSearching = true;
      _searchFailed = false;
    });

    try {
      final uri = Uri.parse('${ApiConfig.apiBase}/vendor-services').replace(
        queryParameters: {
          'page': '1',
          'limit': '$_searchPageSize',
          'search': query,
          if (_selectedCity != null && _selectedCity!.isNotEmpty)
            'city': _selectedCity!,
        },
      );

      final response = await http.get(
        uri,
        headers: {"Accept": "application/json"},
      );

      // A newer query has been issued since — discard this response.
      if (!mounted || requestId != _searchRequestId) return;

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        // Hidden listings are dropped before the count below, so the "N
        // results" line matches what is actually on screen when the server
        // sends no pagination block.
        final data = visibleVendors(
          (decoded is Map && decoded['data'] is List)
              ? decoded['data'] as List<dynamic>
              : (decoded is List ? decoded : <dynamic>[]),
        );

        int total = data.length;
        if (decoded is Map && decoded['pagination'] is Map) {
          final raw = (decoded['pagination'] as Map)['total'];
          total = (raw is num) ? raw.toInt() : int.tryParse('$raw') ?? total;
        }

        setState(() {
          _searchResults = data;
          _searchTotal = total;
          _isSearching = false;
        });
      } else {
        debugPrint('vendor search error: ${response.statusCode}');
        setState(() {
          _searchResults = [];
          _searchTotal = 0;
          _isSearching = false;
          _searchFailed = true;
        });
      }
    } catch (e) {
      if (!mounted || requestId != _searchRequestId) return;
      debugPrint('vendor search exception: $e');
      setState(() {
        _searchResults = [];
        _searchTotal = 0;
        _isSearching = false;
        _searchFailed = true;
      });
    }
  }

  void _closeSearch() {
    _searchDebounce?.cancel();
    _searchRequestId++;
    setState(() {
      _showSearch = false;
      _searchController.clear();
      _searchQuery = '';
      _searchResults = [];
      _searchTotal = 0;
      _isSearching = false;
    });
  }

  Future<void> _persistSelectedCity(
    String? city, {
    String source = 'manual',
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (city == null || city.isEmpty) {
        await prefs.remove(_cityPrefsKey);
      } else {
        await prefs.setString(_cityPrefsKey, city);
      }
      await prefs.setString(_citySourcePrefsKey, source);
    } catch (e) {
      debugPrint('Could not save selected city: $e');
    }
  }

  Future<void> loadStories() async {
    // The last good list first, so the section is never empty on open.
    final cached = await ResponseCache.read(_storiesKey);
    if (cached != null && mounted && isLoadingBlogPosts) {
      final stories = _parseStories(cached);
      if (stories.isNotEmpty) {
        setState(() {
          blogPosts = stories;
          isLoadingBlogPosts = false;
        });
      }
    }

    final data = await fetchStories();

    // Guarded: the user can leave the home tab while the request is in flight,
    // and setState() on a disposed State throws.
    if (!mounted) return;
    setState(() {
      blogPosts = data;
      isLoadingBlogPosts = false;
    });
  }

  // ---- Data (provided by you) ----
  final List<Map<String, String>> categories = [
    {
      'label': 'Wedding Planners',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F16f94e39e234e6b289ab14b5e39c8bf7094fe42bEllipse%202.png?alt=media&token=126f43e7-fd80-4323-8f94-13f102b01688',
    },
    {
      'label': 'Photographer',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F2289effba6425753bdc3f31d0c8ad1733a49f17cEllipse%203.png?alt=media&token=50dae8bf-2c7d-4b69-a847-a88432b235b6',
    },
    {
      'label': 'Venues',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2F138e7fc800113229c148bb8e1c42d934b661828bEllipse%204.png?alt=media&token=cdb01134-472d-448c-8530-ae7557a78233',
    },
    {
      'label': 'Bridal makeup',
      'image':
          'https://firebasestorage.googleapis.com/v0/b/codeless-app.appspot.com/o/projects%2F0S6hNdKIozJ1iLSN3vLs%2Fda0399cee2bfa8d62a8b2df83c21d7abf14fe7c0Ellipse%205.png?alt=media&token=5c7554ea-e064-4a0e-9fac-9fe9a779da08',
    },
    {
      'label': 'All Categories',
      'image':
          'https://storage.googleapis.com/codeless-app.appspot.com/uploads%2Fimages%2F0S6hNdKIozJ1iLSN3vLs%2F74d0bec9-682b-4ea0-8c61-f23d309a3de7.png',
    },
  ];
  // -------- INITIAL LOADING --------
  Future<void> _loadInitialData() async {
    setState(() => isLoading = true);

    // run in parallel and wait
    await Future.wait([
      fetchHorizontalCategories(),
      // Both rails follow the picked city; passing null keeps the old
      // nationwide behaviour when no city has been chosen yet.
      fetchVenues(city: _selectedCity),
      fetchPhotographers(city: _selectedCity),
      fetchRealWeddings(),
    ]).catchError((e) {
      // individual fetches handle their own errors; this is fallback
      debugPrint('Initial load error: $e');
      return <void>[];
    });

    if (!mounted) return;
    setState(() => isLoading = false);
  }

  // -------- CITIES (for selection) --------
  /// Loads the selectable cities from [LocationService].
  ///
  /// The catalogue covers the whole country (Bengaluru, Chennai, Hyderabad,
  /// Jaipur, Kolkata …), so this asks for every Indian city. It used to be
  /// pinned to `state=Maharashtra`, which made every city outside that one
  /// state impossible to select.
  Future<void> _loadCities() async {
    setState(() => _isLoadingCities = true);

    try {
      final loaded = await LocationService.fetchCities('India');

      final cities =
          loaded
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

      if (!mounted) return;
      setState(() {
        _cities = cities;
        _isLoadingCities = false;
      });
    } catch (e) {
      debugPrint('Error loading cities: $e');
      // Leave the list empty so the next tap retries the API rather than
      // caching a placeholder row the user could "select".
      if (!mounted) return;
      setState(() {
        _cities = [];
        _isLoadingCities = false;
      });
    }
  }

  // ---------- BLOG CATEGORIES ----------
  List<dynamic> blogCategories = [];
  bool isLoadingBlogCategories = true;
  static final String _storiesKey = '${ApiConfig.apiBase}/blogs/all';

  List<Map<String, dynamic>> _parseStories(String body) {
    final decoded = json.decode(body);
    final List<dynamic> dataList =
        (decoded is Map ? decoded['data'] : null) ?? [];
    return dataList.map((item) {
      return <String, dynamic>{
        // 2026-12-17: the id was dropped, so tapping a card opened
        // BlogArticlePage(blogId: '') → GET /blogs/ → 404. postDate is kept
        // too so the article preview (BlogSummary.fromJson) has its date.
        'id': item['id'],
        'postDate': item['postDate'] ?? '',
        'title': item['title'] ?? 'No Title',
        'shortDescription': item['shortDescription'] ?? '',
        'image': item['image']?.toString() ?? '',
        'author': item['author'] ?? '',
        'date': item['postDate'] ?? '',
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> fetchStories() async {
    try {
      final response = await http
          .get(Uri.parse(_storiesKey))
          .timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final stories = _parseStories(response.body);
        unawaited(ResponseCache.write(_storiesKey, response.body));
        return stories;
      } else {
        throw Exception('Failed to load stories');
      }
    } catch (e) {
      debugPrint("fetchBlogPosts error: $e");
      // Keep what is on screen (the cached list) rather than blanking it.
      return blogPosts.whereType<Map<String, dynamic>>().toList();
    }
  }

  // AUDIT FIX (async context): this took a `BuildContext` parameter that
  // shadowed `State.context`, so neither `mounted` check below actually
  // guarded the context being used across the awaits. It now uses the State's
  // own context, which `mounted` genuinely describes.
  Future<void> _showLocationSelection() async {
    if (_cities.isEmpty && !_isLoadingCities) {
      await _loadCities();
    }

    if (!mounted) return;

    if (_cities.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("No cities available.")));
      return;
    }

    final selected = await showSearch<String>(
      context: context,
      delegate: _CitySearchDelegate(_cities, currentCity: _selectedCity),
    );

    // An empty result means the sheet was dismissed — leave the city alone.
    if (!mounted || selected == null || selected.isEmpty) return;

    if (selected == _kCurrentLocationOption) {
      await _autoDetectCity(prompt: true, explicit: true);
      return;
    }

    final city = selected == _kAllCitiesOption ? null : selected;
    // Picking by hand (even the same city) stops detection overriding it.
    final changed = city != _selectedCity;
    setState(() {
      _selectedCity = city;
      _citySource = 'manual';
    });
    SelectedCity.set(city);
    await _persistSelectedCity(city, source: 'manual');
    if (changed) await _loadCityScopedSections();
  }

  /// Re-fetches the two city-aware rails for the current [_selectedCity].
  Future<void> _loadCityScopedSections() async {
    await Future.wait([
      fetchVenues(city: _selectedCity),
      fetchPhotographers(city: _selectedCity),
    ]);
  }

  // -------- HORIZONTAL CATEGORIES --------
  Future<void> fetchHorizontalCategories() async {
    final url = Uri.parse(
      "${ApiConfig.apiBase}/vendor-types/with-subcategories/all",
    );
    // Show the last good list at once; only shimmer when there is none.
    final cached = await ResponseCache.read(url.toString());
    if (!mounted) return;
    if (cached != null && horizontalCategories.isEmpty) {
      try {
        final List<dynamic> data = json.decode(cached);
        setState(() {
          horizontalCategories = data
              .map((e) => VendorCategory.fromJson(e))
              .toList();
          isLoadingCategories = false;
        });
      } catch (_) {}
    }
    if (horizontalCategories.isEmpty) {
      setState(() => isLoadingCategories = true);
    }
    try {
      final response = await http
          .get(url, headers: {"Accept": "application/json"})
          .timeout(_requestTimeout);

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          horizontalCategories = data
              .map((e) => VendorCategory.fromJson(e))
              .toList();
          isLoadingCategories = false;
        });
        unawaited(ResponseCache.write(url.toString(), response.body));
      } else {
        setState(() => isLoadingCategories = false);
        debugPrint("Error fetching categories: ${response.statusCode}");
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoadingCategories = false);
      debugPrint("API Error (categories): $e");
    }
  }

  // -------- VENUES & PHOTOGRAPHERS --------
  /// Rows on the home page are previews, so one small page is enough — the
  /// "View all" button opens the full paginated list.
  static const int _railPageSize = 9;

  /// Builds a `/vendor-services` URL for a home rail.
  ///
  /// AUDIT FIX: `image_exists=true` was meant to keep photo-less listings out
  /// of these image-first rails, but the backend flag it checks is unreliable
  /// — confirmed live: Nashik venues went from 20 results (every one carrying
  /// 5-13 real photos in `media`) down to 1 with this param set, same
  /// unreliability already documented and worked around in the search
  /// function above. Dropped here too; `NetworkImageWidget` (used by every
  /// rail card) already renders a placeholder for a missing image, so the
  /// blank-tile concern this param was added for doesn't actually apply.
  ///
  /// Filters by `vendorType` ("Venues", "Photographers"), as the web does.
  /// It used to send `subCategory=venue` / `subCategory=photographer`, a loose
  /// text match that was both slow (7-9 s) and wrong: "venue" matched only
  /// "Destination Wedding Venues" (832 of 7,689 venues) and "photographer"
  /// matched "Pre Wedding Photographers" instead of the 1,231 photographers.
  Uri _vendorServicesUri({
    required String vendorType,
    String? city,
    int limit = _railPageSize,
  }) {
    return Uri.parse('${ApiConfig.apiBase}/vendor-services').replace(
      queryParameters: {
        // 'subCategory': subCategory,
        'vendorType': vendorType,
        'page': '1',
        'limit': '$limit',
        if (city != null && city.isNotEmpty) 'city': city,
      },
    );
  }

  /// The rows of a `/vendor-services` body (or a bare list), minus any
  /// listing the API marks `status: "hide"`.
  static List<dynamic> _railRows(String body) {
    final decoded = json.decode(body);
    final rows = (decoded is Map && decoded['data'] is List)
        ? decoded['data'] as List<dynamic>
        : (decoded is List ? decoded : <dynamic>[]);
    return visibleVendors(rows);
  }

  Future<void> fetchVenues({String? city, int limit = _railPageSize}) async {
    final requestId = ++_venuesRequestId;
    final url = _vendorServicesUri(
      // subCategory: 'venue',
      vendorType: 'Venues',
      city: city,
      limit: limit,
    );

    // The last good rail for this city, shown at once: the nationwide list
    // takes the server 7-9 s, a city list about 2 s.
    final cached = await ResponseCache.read(url.toString());
    if (!mounted || requestId != _venuesRequestId) return;
    List<dynamic> cachedRows = const [];
    if (cached != null) {
      try {
        cachedRows = _railRows(cached);
      } catch (_) {}
    }
    setState(() {
      if (cachedRows.isNotEmpty) venues = cachedRows;
      isLoadingVenues = cachedRows.isEmpty;
    });

    try {
      final response = await http
          .get(url, headers: {"Accept": "application/json"})
          .timeout(_requestTimeout);
      if (!mounted || requestId != _venuesRequestId) return;

      if (response.statusCode == 200) {
        final data = _railRows(response.body);

        setState(() {
          venues = data;
          isLoadingVenues = false;
        });
        unawaited(ResponseCache.write(url.toString(), response.body));
      } else {
        debugPrint('fetchVenues error: ${response.statusCode}');
        setState(() => isLoadingVenues = false);
      }
    } catch (e) {
      debugPrint('fetchVenues exception: $e');
      if (!mounted || requestId != _venuesRequestId) return;
      setState(() => isLoadingVenues = false);
    }
  }

  Future<void> fetchPhotographers({
    String? city,
    int limit = _railPageSize,
  }) async {
    final requestId = ++_photographersRequestId;
    final url = _vendorServicesUri(
      // subCategory: 'photographer',
      vendorType: 'Photographers',
      city: city,
      limit: limit,
    );

    final cached = await ResponseCache.read(url.toString());
    if (!mounted || requestId != _photographersRequestId) return;
    List<dynamic> cachedRows = const [];
    if (cached != null) {
      try {
        cachedRows = _railRows(cached);
      } catch (_) {}
    }
    setState(() {
      if (cachedRows.isNotEmpty) photographers = cachedRows;
      isLoadingPhotographers = cachedRows.isEmpty;
    });

    try {
      final response = await http
          .get(url, headers: {"Accept": "application/json"})
          .timeout(_requestTimeout);
      if (!mounted || requestId != _photographersRequestId) return;

      if (response.statusCode == 200) {
        final data = _railRows(response.body);

        setState(() {
          photographers = data;
          isLoadingPhotographers = false;
        });
        unawaited(ResponseCache.write(url.toString(), response.body));
      } else {
        debugPrint('fetchPhotographers error: ${response.statusCode}');
        setState(() => isLoadingPhotographers = false);
      }
    } catch (e) {
      debugPrint('fetchPhotographers exception: $e');
      if (!mounted || requestId != _photographersRequestId) return;
      setState(() => isLoadingPhotographers = false);
    }
  }

  // -------- REAL WEDDINGS & BLOGS --------
  static List<dynamic> _weddingRows(String body) {
    final decoded = json.decode(body);
    final raw = decoded is Map
        ? (decoded['weddings'] ?? decoded['data'] ?? const [])
        : decoded;
    return raw is List ? raw : const [];
  }

  Future<void> fetchRealWeddings() async {
    final url = Uri.parse("${ApiConfig.apiBase}/realwedding/public");
    final cached = await ResponseCache.read(url.toString());
    if (!mounted) return;
    if (cached != null && realWeddings.isEmpty) {
      try {
        final rows = _weddingRows(cached);
        if (rows.isNotEmpty) {
          setState(() {
            realWeddings = rows;
            isLoadingRealWeddings = false;
          });
        }
      } catch (_) {}
    }
    if (realWeddings.isEmpty) setState(() => isLoadingRealWeddings = true);
    try {
      final response = await http.get(url).timeout(_requestTimeout);
      if (!mounted) return;

      if (response.statusCode == 200) {
        unawaited(ResponseCache.write(url.toString(), response.body));
        final decoded = json.decode(response.body);
        // `decoded['weddings']` assumed a Map. A bare JSON list — or a list
        // under 'data', the shape every other endpoint on this host uses —
        // threw NoSuchMethodError inside setState, which left the rail
        // shimmering forever instead of showing its empty state.
        final raw = decoded is Map
            ? (decoded['weddings'] ?? decoded['data'] ?? const [])
            : decoded;
        setState(() {
          realWeddings = raw is List ? raw : const [];
          isLoadingRealWeddings = false;
        });
      } else {
        debugPrint('fetchRealWeddings error: ${response.statusCode}');
        setState(() => isLoadingRealWeddings = false);
      }
    } catch (e) {
      debugPrint('fetchRealWeddings exception: $e');
      if (!mounted) return;
      setState(() => isLoadingRealWeddings = false);
    }
  }

  Future<bool> checkUserHasFavourites() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? '';

    if (token.isEmpty) return false;

    final url = Uri.parse('${ApiConfig.apiBase}/wishlist');

    try {
      final response = await http.get(
        url,
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final items = data['data'] ?? [];
        return items.isNotEmpty;
      }
    } catch (e) {
      debugPrint("Error checking favourites: $e");
    }

    return false;
  }

  //  checklist
  Future<void> _loadChecklistSummary() async {
    try {
      if (!mounted) return;
      setState(() => checklistLoading = true);

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';
      final userId = prefs.getInt('user_id');

      if (userId == null || token.isEmpty) return;

      final url = Uri.parse(
        "${ApiConfig.apiBase}/new-checklist/newChecklist/user/$userId",
      );

      final res = await http.get(
        url,
        headers: {
          "Authorization": "Bearer $token",
          "Accept": "application/json",
        },
      );

      if (res.statusCode != 200) return;

      final body = json.decode(res.body);
      final List list = body["data"] ?? [];

      int completed = 0;
      final List<HomeChecklistTask> upcoming = [];

      for (final item in list) {
        if (item is! Map) continue;
        // AUDIT FIX: this compared the raw string against "completed", while
        // the checklist screen normalizes "done" / "in progress" / "Pending"
        // first — so the same row could read Done there and still be counted
        // as pending here. Both screens now share one normalizer.
        final status = normalizeChecklistStatus(item["status"]?.toString());
        final title = item["text"]?.toString() ?? "";
        final id = item["id"];

        if (status == "completed") {
          completed++;
        } else if (title.isNotEmpty && id != null) {
          upcoming.add(HomeChecklistTask(id: id.toString(), title: title));
        }
      }

      if (!mounted) return;
      setState(() {
        totalTasks = list.length;
        completedCount = completed;
        upcomingTasks = upcoming.take(3).toList(); // show max 3
      });
    } catch (e) {
      debugPrint("❌ Checklist summary error: $e");
    } finally {
      // Guarded: `finally` runs on every exit path, including the early
      // returns above, and the screen may already have been disposed.
      if (mounted) setState(() => checklistLoading = false);
    }
  }

  /// Marks a task done straight from the home card — the equivalent of the
  /// website's `UpcomingTask.jsx` checkboxes, which PUT `{status:"completed"}`
  /// without leaving the dashboard.
  ///
  /// Not optimistic: the row shows a spinner until the server confirms, then
  /// the whole summary is re-read. The card shows only three of a possibly
  /// long list, so completing one promotes a different task into view —
  /// there is no correct local edit for that, only a re-read.
  Future<void> _completeChecklistTaskFromHome(HomeChecklistTask task) async {
    if (_completingTaskIds.contains(task.id)) return;

    final signedIn = await requireAuthentication(
      context,
      reason: 'Sign in to update your wedding checklist.',
    );
    if (!signedIn || !mounted) return;

    setState(() => _completingTaskIds.add(task.id));

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(UserPrefs.tokenKey) ?? '';

      final res = await http.put(
        Uri.parse("${ApiConfig.apiBase}/new-checklist/update/${task.id}"),
        headers: {
          if (token.isNotEmpty) "Authorization": "Bearer $token",
          "Accept": "application/json",
          "Content-Type": "application/json",
        },
        body: json.encode({"status": "completed"}),
      );

      if (!mounted) return;

      if (res.statusCode == 200 || res.statusCode == 201) {
        // Re-read from the server rather than patching counters locally, so
        // the card can never drift from what the checklist screen shows.
        await _loadChecklistSummary();
        if (mounted) AppSnackbar.success(context, 'Task marked as completed.');
      } else {
        debugPrint("❌ Home task complete failed: ${res.statusCode}");
        AppSnackbar.error(context, "We couldn't update that task. Please try again.");
      }
    } catch (e) {
      debugPrint("❌ Home task complete error: $e");
      if (mounted) {
        AppSnackbar.error(context, "We couldn't update that task. Please try again.");
      }
    } finally {
      if (mounted) setState(() => _completingTaskIds.remove(task.id));
    }
  }

  // ✅ Dashboard summary: budget — same endpoint BudgetPage itself uses
  // (`lib/budget/budget.dart`'s `GET budgets/user/:id`), just totalled here
  // instead of kept as a full expense list.
  Future<void> _loadBudgetSummary() async {
    try {
      if (!mounted) return;
      setState(() => budgetLoading = true);

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';
      final userId = prefs.getInt('user_id');
      if (userId == null || token.isEmpty) return;

      final res = await http.get(
        Uri.parse('${ApiConfig.apiBase}/budgets/user/$userId'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (res.statusCode != 200) return;

      final body = json.decode(res.body);
      if (body['success'] != true || body['data'] == null) return;
      final List items = body['data'] is List ? body['data'] : [body['data']];

      double estimated = 0;
      double paid = 0;
      for (final item in items) {
        estimated += ((item['estimated_budget'] ?? 0) as num).toDouble();
        paid += ((item['paid_amount'] ?? 0) as num).toDouble();
      }

      if (!mounted) return;
      setState(() {
        budgetTotal = estimated;
        budgetSpent = paid;
      });
    } catch (e) {
      debugPrint('❌ Budget summary error: $e');
    } finally {
      if (mounted) setState(() => budgetLoading = false);
    }
  }

  // ✅ Dashboard summary: guests — same endpoint GuestListDashboard uses
  // (`lib/guestlist/guestlist.dart`'s `GET guestlist/user/:id`).
  Future<void> _loadGuestSummary() async {
    try {
      if (!mounted) return;
      setState(() => guestsLoading = true);

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(UserPrefs.tokenKey) ?? '';
      final userId = prefs.getInt(UserPrefs.userIdKey);
      if (userId == null || token.isEmpty) {
        // AUDIT FIX: this returned without clearing the counters, so after a
        // sign-out (the auth listener re-runs this) the previous account's
        // guest numbers stayed on the dashboard.
        if (mounted) {
          setState(() {
            totalGuestsCount = 0;
            attendingGuestsCount = 0;
          });
        }
        return;
      }

      final res = await http.get(
        Uri.parse('${ApiConfig.apiBase}/guestlist/user/$userId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );
      if (res.statusCode != 200) return;

      final body = json.decode(res.body);
      if (body['success'] != true) return;
      final List list = body['guests'] ?? [];

      if (!mounted) return;
      setState(() {
        totalGuestsCount = list.length;
        // Routed through the same normalizer the guest list uses, so a
        // backend "attending" or "ATTENDING" is not miscounted here while
        // the guest list shows it correctly.
        attendingGuestsCount = list.where((g) {
          if (g is! Map) return false;
          return normalizeGuestOption(
                g['status']?.toString(),
                kGuestStatusOptions,
                'Pending',
              ) ==
              'Attending';
        }).length;
      });
    } catch (e) {
      debugPrint('❌ Guest summary error: $e');
    } finally {
      if (mounted) setState(() => guestsLoading = false);
    }
  }

  // ✅ Dashboard summary: wishlist — same endpoint FavouritesPage uses
  // (`lib/Wishlist/Wishlistscreen.dart`'s `GET wishlist`), just the count —
  // the per-item vendor-detail lookups that screen does aren't needed here.
  Future<void> _loadWishlistSummary() async {
    try {
      if (!mounted) return;
      setState(() => wishlistLoading = true);

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? '';
      if (token.isEmpty) return;

      final res = await http.get(
        Uri.parse('${ApiConfig.apiBase}/wishlist'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (res.statusCode != 200) return;

      final body = json.decode(res.body);
      final List items = body['data'] ?? [];

      if (!mounted) return;
      setState(() => wishlistCount = items.length);
    } catch (e) {
      debugPrint('❌ Wishlist summary error: $e');
    } finally {
      if (mounted) setState(() => wishlistLoading = false);
    }
  }

  // -------- UI BUILD --------

  /// Pull-to-refresh: re-runs exactly the same fetches as the initial load.
  Future<void> _refreshAll() async {
    await Future.wait([
      _loadInitialData(),
      loadStories(),
      _loadChecklistSummary(),
      _loadBudgetSummary(),
      _loadGuestSummary(),
      _loadWishlistSummary(),
    ]);
  }

  // -------- SEARCH SUGGESTIONS --------
  /// Typeahead panel shown under the search field while a query is active.
  Widget _buildSearchSuggestions() {
    Widget body;

    if (_isSearching && _searchResults.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 22),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: AppColors.primary,
            ),
          ),
        ),
      );
    } else if (_searchResults.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 18,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _searchFailed
                    ? "Couldn't search right now. Check your connection and try again."
                    : _searchQuery.trim().length < 2
                    ? 'Type at least 2 characters to search.'
                    : _selectedCity == null
                    ? 'No vendors matched "${_searchQuery.trim()}".'
                    : 'No vendors matched "${_searchQuery.trim()}" '
                          'in $_selectedCity.',
                style: AppText.cardSubtitle,
              ),
            ),
          ],
        ),
      );
    } else {
      // The API reports the full match count; the panel only lists a shortlist.
      final hasMore = _searchTotal > _searchResults.length;

      body = ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        // The panel is capped in height, so it scrolls on its own.
        itemCount: _searchResults.length + (hasMore ? 1 : 0),
        separatorBuilder: (_, __) =>
            const Divider(height: 1, thickness: 1, color: AppColors.divider),
        itemBuilder: (_, i) {
          if (i == _searchResults.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 10,
              ),
              child: Text(
                // Was 'Showing N of $_searchTotal matches': that total is the
                // server's, which counts `status: "hide"` listings this panel
                // drops, so it named a number the list could never reach.
                'Showing the first ${_searchResults.length} matches — '
                'keep typing to narrow it down.',
                style: AppText.caption,
              ),
            );
          }
          return _suggestionTile(_searchResults[i]);
        },
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 330),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: AppRadii.rLg,
          boxShadow: AppColors.shadowMd,
        ),
        clipBehavior: Clip.antiAlias,
        child: body,
      ),
    );
  }

  Widget _suggestionTile(dynamic service) {
    final attributes = (service is Map && service['attributes'] is Map)
        ? service['attributes'] as Map
        : const {};
    final vendor = (service is Map && service['vendor'] is Map)
        ? service['vendor'] as Map
        : const {};
    final subcategory = (service is Map && service['subcategory'] is Map)
        ? service['subcategory'] as Map
        : const {};

    final name =
        (vendor['businessName'] ??
                attributes['vendor_name'] ??
                attributes['name'] ??
                'No Name')
            .toString();
    final city = (attributes['city'] ?? vendor['city'] ?? '').toString();
    final category =
        (subcategory['name'] ??
                attributes['vendor_type'] ??
                (vendor['vendorType'] is Map
                    ? (vendor['vendorType'] as Map)['name']
                    : null) ??
                '')
            .toString();

    // "Photographer · Nashik", skipping whichever half is missing.
    final meta = [category, city].where((s) => s.isNotEmpty).join(' · ');

    return InkWell(
      onTap: () => _openVendor(service),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            NetworkImageWidget(
              url: _serviceImageUrl(service),
              width: 44,
              height: 44,
              memCacheWidth: 120,
              fit: BoxFit.cover,
              radius: 10,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AppText.cardTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (meta.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        meta,
                        style: AppText.cardSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.north_east_rounded,
              size: 16,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  /// Dismisses the search UI and opens the tapped vendor.
  void _openVendor(dynamic service) {
    // FocusScope.of(context).unfocus(); // left the field in the page's focus history, so it refocused (keyboard up) when the next picker/page closed
    FocusManager.instance.primaryFocus?.unfocus();
    _closeSearch();
    Navigator.push(
      context,
      AnimatedPageRoute(page: VendorDetailsScreen(service: service)),
    );
  }

  @override
  void dispose() {
    AuthSession.instance.removeListener(_onAuthChanged);
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Column(
            children: [
              _buildHeader(),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshAll,
                  color: AppColors.primary,
                  backgroundColor: Colors.white,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: AppSpacing.xl),
                        _buildCategorySection(),
                        const SizedBox(height: AppSpacing.sm),
                        _buildPlanningToolsSection(),
                        _buildVenuesSection(),
                        Padding(
                          padding: AppSpacing.page,
                          child: _buildViewAllVenuesButton(context),
                        ),
                        _buildPhotographerSection(),
                        Padding(
                          padding: AppSpacing.page,
                          child: _buildViewAllPhotographersButton(),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        _buildWeddingChecklistSection(
                          completedCount: completedCount,
                          totalTasks: totalTasks,
                          upcomingTasks: upcomingTasks,
                          // 🔥 refresh summary after coming back
                          onTap: () => _openPersonal(
                            const WeddingTimelinePage(),
                            reason: 'Sign in to build your wedding checklist.',
                            thenReload: _loadChecklistSummary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        _buildDashboardSummaryCards(),
                        _buildInterestingReadsSection(),
                        Padding(
                          padding: AppSpacing.page,
                          child: _buildViewAllInterestingReadsButton(),
                        ),
                        _buildRealWeddingsSection(),
                        Padding(
                          padding: AppSpacing.page,
                          child: _buildViewAllRealWeddingsButton(),
                        ),
                        // Clears the floating AI button and the bottom nav.
                        const SizedBox(height: 110),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Floating "Shadi AI" assistant
          Positioned(
            bottom: 20,
            right: 20,
            child: Pressable(
              scale: 0.9,
              onTap: () async {
                // Shaadi AI is for signed-in users.
                final signedIn = await requireAuthentication(
                  context,
                  reason: 'Sign in to chat with Shaadi AI, your wedding planning assistant.',
                );
                if (!signedIn || !mounted) return;
                Navigator.push(
                  context,
                  AnimatedPageRoute(
                    page: const AiChatScreen(),
                    style: PageTransitionStyle.scaleFade,
                  ),
                );
              },
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.4),
                      blurRadius: 25,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/shadiai-unscreen.gif',
                  height: 70,
                  width: 70,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox(
                    height: 70,
                    width: 70,
                    child: Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Shared "View all …" pill used at the end of each section.
  Widget _viewAllButton(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: PremiumButton.outlined(
        label: label,
        trailingIcon: Icons.arrow_forward_rounded,
        size: PremiumButtonSize.medium,
        onPressed: onTap,
      ),
    );
  }

  /// Horizontal media card used by the venue and photographer rails.
  Widget _railCard({
    required String imageUrl,
    required String name,
    required String location,
    required String price,
    required VoidCallback onTap,
    required int index,
  }) {
    return FadeSlideIn.staggered(
      index: index,
      offset: const Offset(0.08, 0),
      child: SizedBox(
        width: 210,
        child: AppCard(
          onTap: onTap,
          padding: EdgeInsets.zero,
          radius: AppRadii.lg,
          shadow: AppColors.shadowSm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              NetworkImageWidget(
                url: imageUrl,
                width: 210,
                height: 128,
                memCacheWidth: 520,
                fit: BoxFit.cover,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      style: AppText.cardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            location,
                            style: AppText.cardSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      price,
                      style: AppText.priceSm,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Wraps a horizontal rail with its loading / empty states.
  Widget _rail({
    required bool loading,
    required bool isEmpty,
    required String emptyTitle,
    required String emptyMessage,
    required double height,
    required List<Widget> children,
  }) {
    if (loading) {
      return Skeletons.cardRail(height: height, itemWidth: 210);
    }
    if (isEmpty) {
      return EmptyState(
        compact: true,
        icon: Icons.storefront_outlined,
        title: emptyTitle,
        message: emptyMessage,
      );
    }
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: AppSpacing.page,
        clipBehavior: Clip.none,
        itemCount: children.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (_, i) => children[i],
      ),
    );
  }

  // floating AI button (unchanged)
  // Positioned(
  //   bottom: 20,
  //   right: 20,
  //   child: GestureDetector(
  //     onTap: () {
  //       Navigator.push(
  //         context,
  //         MaterialPageRoute(builder: (_) => const AiChatScreen()),
  //       );
  //     },
  //     child: AnimatedContainer(
  //       duration: const Duration(milliseconds: 600),
  //       curve: Curves.easeInOut,
  //       decoration: BoxDecoration(
  //         shape: BoxShape.circle,
  //         gradient: const LinearGradient(
  //           colors: [Color(0xFF6A5AE0), Color(0xFFB26BF2)],
  //           begin: Alignment.topLeft,
  //           end: Alignment.bottomRight,
  //         ),
  //         boxShadow: [BoxShadow(color: Colors.pink.withValues(alpha: 0.5), blurRadius: 20, spreadRadius: 5)],
  //       ),
  //       padding: const EdgeInsets.all(18),
  //       // child: const VideoIcon(),
  //       child: SizedBox(
  //         height: 35,
  //         width: 35,
  //         child: Image.asset('assets/shadiai-unscreen.gif'),
  //       ),
  //
  //       // child: const Icon(Icons.auto_awesome, color: Colors.white, size: 32),
  //     ),
  //   ),
  // ),
  // const SizedBox(height: 30),
  // _buildTrendingTodaySection(),
  // const SizedBox(height: 20),
  // _buildViewAllTrendingButton(),
  // const SizedBox(height: 30),
  // _buildHappyWedsServicesSection(),
  // const SizedBox(height: 30),
  // _buildWeddingIdeasSection(),
  // const SizedBox(height: 20),
  // _buildViewAllWeddingIdeasButton(),
  // const SizedBox(height: 30),
  // _buildFeaturedVideoSection(),
  // -------- HEADER & UI helper widgets (kept similar, trimmed where not needed) --------
  // Future<void> fetchBlogPosts() async {
  //   setState(() => isLoadingBlogPosts = true);
  //   try {
  //     final response = await http.get(Uri.parse("https://happywedz.com/api/blog-deatils/all"));
  //     if (response.statusCode == 200) {
  //       final decoded = json.decode(response.body);
  //       // check shape — some APIs return {data: [...] } else root list
  //       final List<dynamic> data = decoded is Map && decoded['data'] is List
  //           ? decoded['data'] as List<dynamic>
  //           : (decoded is List ? decoded : []);
  //       setState(() {
  //         blogPosts = data;
  //         isLoadingBlogPosts = false;
  //       });
  //     } else {
  //       debugPrint('fetchBlogPosts error: ${response.statusCode}');
  //       setState(() => isLoadingBlogPosts = false);
  //     }
  //   } catch (e) {
  //     debugPrint('fetchBlogPosts exception: $e');
  //     setState(() => isLoadingBlogPosts = false);
  //   }
  // }
  // Future<void> fetchBlogCategories() async {
  //   setState(() => isLoadingBlogCategories = true);
  //
  //   try {
  //     final response = await http.get(
  //       Uri.parse("https://happywedz.com/api/blog-categories/all"),
  //       headers: {"Accept": "application/json"},
  //     );
  //
  //     if (response.statusCode == 200) {
  //       final decoded = json.decode(response.body);
  //
  //       final List<dynamic> data =
  //       decoded is Map && decoded['data'] is List
  //           ? decoded['data'] as List<dynamic>
  //           : [];
  //
  //       setState(() {
  //         blogCategories = data;
  //         isLoadingBlogCategories = false;
  //       });
  //     } else {
  //       setState(() => isLoadingBlogCategories = false);
  //     }
  //   } catch (e) {
  //     debugPrint("Blog Categories Error: $e");
  //     setState(() => isLoadingBlogCategories = false);
  //   }
  // }
  Widget _buildHeader() {
    return GradientHeader(
      gradient: AppColors.brandGradient,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Location selector
              Expanded(
                child: Pressable(
                  scale: 0.97,
                  onTap: _showLocationSelection,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Your city',
                        style: AppText.caption.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _getLocationDisplayText(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.sectionTitle.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _headerIcon(
                icon: _showSearch ? Icons.close_rounded : Icons.search_rounded,
                tooltip: _showSearch ? 'Close search' : 'Search',
                onTap: () {
                  if (_showSearch) {
                    _closeSearch();
                  } else {
                    setState(() => _showSearch = true);
                  }
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              // Bell with the unread count (PushService); signed-in only.
              ValueListenableBuilder<int>(
                valueListenable: PushService.instance.unreadCount,
                builder: (context, unread, _) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _headerIcon(
                      icon: Icons.notifications_none_rounded,
                      tooltip: 'Notifications',
                      onTap: () async {
                        final loggedIn = await requireAuthentication(
                          context,
                          reason: 'Sign in to see your notifications.',
                        );
                        if (!mounted || !loggedIn) return;
                        await Navigator.push(
                          context,
                          AnimatedPageRoute(page: const NotificationsScreen()),
                        );
                        PushService.instance.refreshUnread();
                      },
                    ),
                    if (unread > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: IgnorePointer(
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 18),
                            height: 18,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: AppRadii.rPill,
                            ),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: AppText.caption.copyWith(
                                color: AppColors.primary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _headerIcon(
                icon: Icons.person_outline_rounded,
                tooltip: 'Profile',
                onTap: () async {
                  // Profile is a protected screen — a guest is asked to sign
                  // in first and then continues straight to it.
                  final loggedIn = await requireAuthentication(
                    context,
                    reason: 'Sign in to view and edit your profile.',
                  );
                  if (!mounted || !loggedIn) return;

                  Navigator.push(
                    context,
                    AnimatedPageRoute(page: const ProfileSettingsScreen()),
                  );
                },
              ),
            ],
          ),

          // Inline search field, animated open/closed.
          AppExpandable(
            expanded: _showSearch,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onSearchChanged,
                onSubmitted: (value) {
                  // Skip the debounce when the user hits the search key.
                  _searchDebounce?.cancel();
                  final q = value.trim();
                  if (q.isNotEmpty) _runSearch(q);
                },
                style: AppText.body,
                decoration: InputDecoration(
                  // 2026-12-17: the search only covers vendor listings
                  // (/vendor-services), not ideas.
                  hintText: _selectedCity == null
                      // ? 'Search venues, vendors, ideas…'
                      ? 'Search venues and vendors…'
                      : 'Search vendors in $_selectedCity…',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: AppColors.textTertiary,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: const OutlineInputBorder(
                    borderRadius: AppRadii.rPill,
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: const OutlineInputBorder(
                    borderRadius: AppRadii.rPill,
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: AppRadii.rPill,
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),

          // Live suggestions, anchored under the field.
          AppExpandable(
            expanded: _showSearch && _searchQuery.trim().isNotEmpty,
            child: _buildSearchSuggestions(),
          ),
        ],
      ),
    );
  }

  Widget _headerIcon({
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final button = Pressable(
      scale: 0.88,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.22),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  Widget _buildCategorySection() {
    const double avatar = 68;
    const double itemWidth = 76;
    // Height is derived from the content, not guessed, so two-line labels can
    // never overflow the rail.
    // const double railHeight = avatar + 8 + 32;
    // 32px only fits two caption lines at text scale 1.0; at the large phone
    // font (app allows up to 1.2x) "Photographers"/"Planning" overflowed by
    // 2px. Size the label area with the user's text scale instead.
    final double labelLine =
        MediaQuery.textScalerOf(context).scale(AppText.caption.fontSize!) *
            1.25;
    final double railHeight = avatar + AppSpacing.sm + labelLine * 2 + 4;

    if (isLoadingCategories) {
      return SizedBox(
        height: railHeight,
        child: LoadingShimmer(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: AppSpacing.page,
            itemCount: 5,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
            itemBuilder: (_, __) => const SizedBox(
              width: itemWidth,
              child: Column(
                children: [
                  SkeletonBox.circle(size: avatar),
                  SizedBox(height: AppSpacing.sm),
                  SkeletonBox(width: 54, height: 10),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: railHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: horizontalCategories.length + 1, // +1 for "All Categories"
        padding: AppSpacing.page,
        clipBehavior: Clip.none,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final isLast = index == horizontalCategories.length;

          if (isLast) {
            // "All Categories" button
            return FadeSlideIn.staggered(
              index: index,
              offset: const Offset(0.1, 0),
              child: _categoryTile(
                width: itemWidth,
                label: 'All\nCategories',
                onTap: () {
                  Navigator.push(
                    context,
                    AnimatedPageRoute(page: const VendorCategoriesScreen()),
                  );
                },
                avatar: Container(
                  width: avatar,
                  height: avatar,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: AppColors.primary, width: 1.6),
                    boxShadow: AppColors.shadowSm,
                  ),
                  child: const Icon(
                    Icons.grid_view_rounded,
                    color: AppColors.primary,
                    size: 26,
                  ),
                ),
              ),
            );
          }

          final category = horizontalCategories[index];

          // Fix hero image URL
          String imageUrl = '';
          if (category.heroImage.isNotEmpty) {
            // imageUrl = "${ApiConfig.backendBaseUrl}${category.heroImage}";
            // Half the live `hero_image` values are full S3 URLs.
            imageUrl = vendorAbsoluteUrl(category.heroImage);
          }

          return FadeSlideIn.staggered(
            index: index,
            offset: const Offset(0.1, 0),
            child: _categoryTile(
              width: itemWidth,
              label: category.name,
              onTap: () {
                if (category.subcategories.isNotEmpty) {
                  final subcategory = category.subcategories.first;

                  final subcategoryName = subcategory["name"] ?? "";
                  Navigator.push(
                    context,
                    AnimatedPageRoute(
                      // page: VendorServicesScreen(
                      //   subcategoryName: subcategoryName,
                      // ),
                      // The tile is the whole vendor type ("Venues"), not
                      // just its first subcategory — and `vendorType` alone
                      // is the fast, exact query.
                      page: VendorServicesScreen(
                        subcategoryName: category.name,
                        vendorType: category.name,
                        filterBySubcategory: false,
                        initialCity: _selectedCity,
                      ),
                    ),
                  );
                }
              },
              avatar: Container(
                width: avatar,
                height: avatar,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.brandGradient,
                  boxShadow: AppColors.shadowSm,
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  padding: const EdgeInsets.all(2),
                  child: ClipOval(
                    child: NetworkImageWidget(
                      url: imageUrl,
                      width: avatar,
                      height: avatar,
                      memCacheWidth: 180,
                      placeholderIcon: Icons.category_outlined,
                      errorIcon: Icons.category_outlined,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _categoryTile({
    required double width,
    required String label,
    required Widget avatar,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: width,
      child: Pressable(
        scale: 0.93,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            avatar,
            const SizedBox(height: AppSpacing.sm),
            // Text(
            //   label,
            //   textAlign: TextAlign.center,
            //   maxLines: 2,
            //   overflow: TextOverflow.ellipsis,
            //   style: AppText.caption.copyWith(
            //     color: AppColors.textPrimary,
            //     fontWeight: FontWeight.w500,
            //     height: 1.25,
            //   ),
            // ),
            // A single long word ("Photographers") used to break mid-word
            // ("Photograp/hers") at large font; shrink it onto one line instead.
            if (!label.trim().contains(RegExp(r'\s')))
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: AppText.caption.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                  ),
                ),
              )
            else
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Widget _buildCategorySection() {
  //   if (isLoadingCategories) {
  //     return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
  //   }
  //   return SizedBox(
  //     height: 120,
  //     child: ListView.builder(
  //       scrollDirection: Axis.horizontal,
  //       itemCount: horizontalCategories.length + 1,
  //       padding: const EdgeInsets.symmetric(horizontal: 16),
  //       itemBuilder: (context, index) {
  //         final isLast = index == horizontalCategories.length;
  //         if (isLast) {
  //           return Container(
  //             margin: const EdgeInsets.only(right: 0),
  //             child: Column(children: [
  //               InkWell(
  //                 onTap: () {
  //                   // navigate to all categories
  //                    Navigator.push(context, MaterialPageRoute(builder: (context) => VendorCategoriesScreen()));
  //                 },
  //                 borderRadius: BorderRadius.circular(50),
  //                 child: Container(
  //                   width: 70,
  //                   height: 70,
  //                   decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: Colors.pink, width: 2)),
  //                   child: const Icon(Icons.add, color: Colors.pink, size: 30),
  //                 ),
  //               ),
  //               const SizedBox(height: 8),
  //               const Text('All\nCategories', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.black87)),
  //             ]),
  //           );
  //         }
  //
  //         final category = horizontalCategories[index];
  //         final imageUrl = category.heroImage.isNotEmpty ? "https://happywedzbackend.happywedz.com/${category.heroImage}" : '';
  //
  //         return Container(
  //           margin: const EdgeInsets.only(right: 15),
  //           child: Column(children: [
  //             InkWell(
  //               onTap: () {
  //                 if (category.subcategories.isNotEmpty) {
  //                   final subcategoryName = category.subcategories.first.name;
  //                   // Navigator.push to VendorServicesScreen(subcategoryName)
  //                 }
  //               },
  //               borderRadius: BorderRadius.circular(50),
  //               child: Container(
  //                 width: 70,
  //                 height: 70,
  //                 decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.grey[300]),
  //                 child: ClipOval(
  //                   child: imageUrl.isNotEmpty
  //                       ? Image.network(imageUrl, fit: BoxFit.cover, width: 70, height: 70, errorBuilder: (_, __, ___) => const Icon(Icons.image, color: Colors.white))
  //                       : const Icon(Icons.image, color: Colors.white),
  //                 ),
  //               ),
  //             ),
  //             const SizedBox(height: 8),
  //             SizedBox(width: 70, child: Text(category.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.black87))),
  //           ]),
  //         );
  //       },
  //     ),
  //   );
  // }

  Widget _buildPlanningToolsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Wedding Planning Tools',
          subtitle: 'Everything you need, in one place',
          accent: true,
        ),
        Padding(
          padding: AppSpacing.page,
          child: IntrinsicHeight(
            // Keeps the three cards the same height whatever their text length,
            // instead of letting the tallest stretch the row unevenly.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: FadeSlideIn.staggered(
                    index: 0,
                    child: _buildPlanningToolCard(
                      'Build your\nDigital E-invites',
                      'Design & share',
                      AppColors.blushDeep,
                      Icons.insert_invitation_rounded,
                      AppColors.primary,
                      onTap: () {
                        Navigator.push(
                          context,
                          AnimatedPageRoute(page: const EInvitationScreen()),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FadeSlideIn.staggered(
                    index: 1,
                    child: _buildPlanningToolCard(
                      'Your shortlisted\nvendors',
                      'Saved for later',
                      const Color(0xFFFFF3E0),
                      Icons.favorite_rounded,
                      Colors.orange,
                      onTap: () async {
                        bool hasFavourites = await checkUserHasFavourites();

                        if (!mounted) return;
                        if (hasFavourites) {
                          Navigator.push(
                            context,
                            AnimatedPageRoute(page: const FavouritesPage()),
                          );
                        } else {
                          Navigator.push(
                            context,
                            AnimatedPageRoute(page: VendorCategoriesScreen()),
                          );
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FadeSlideIn.staggered(
                    index: 2,
                    child: _buildPlanningToolCard(
                      'Your favourite\nblogs',
                      'Reads you saved',
                      AppColors.pinkSurface,
                      Icons.bookmark_rounded,
                      AppColors.primaryDeep,
                      onTap: () {
                        Navigator.push(
                          context,
                          AnimatedPageRoute(page: Ideas(initialSubTabIndex: 1)),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlanningToolCard(
    String title,
    String subtitle,
    Color bgColor,
    IconData icon,
    Color iconColor, {
    VoidCallback? onTap,
  }) {
    return AppCard(
      onTap: onTap,
      color: bgColor,
      radius: AppRadii.md,
      elevated: false,
      border: Border.all(color: iconColor.withValues(alpha: 0.12)),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: AppRadii.rSm,
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.label.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Pulls the first usable photo out of a `/vendor-services` record.
  ///
  /// The API returns `media` as a **list of absolute URLs** — the venue rail
  /// used to read it as a map (`coverImage` / `gallery`), keys the payload
  /// never contains, so every venue card fell through to a placeholder.
  /// `attributes.Portfolio` is a `|`-separated backup used by some listings.
  String _serviceImageUrl(dynamic service) {
    String normalise(String raw) {
      final url = raw.trim();
      if (url.isEmpty) return '';
      // Some rows store a server-relative path instead of a full URL.
      if (url.startsWith('/uploads/')) {
        return '${ApiConfig.backendBaseUrl}$url';
      }
      return url.startsWith('http') ? url : '';
    }

    if (service is! Map) return '';

    // 1. media: ["https://…", …]
    final media = service['media'];
    if (media is List) {
      for (final item in media) {
        if (item is String) {
          final url = normalise(item);
          if (url.isNotEmpty) return url;
        } else if (item is Map && item['url'] != null) {
          final url = normalise(item['url'].toString());
          if (url.isNotEmpty) return url;
        }
      }
    } else if (media is Map) {
      // Defensive: older/alternate shape.
      final cover = media['coverImage'];
      if (cover != null) {
        final url = normalise(cover.toString());
        if (url.isNotEmpty) return url;
      }
      if (media['gallery'] is List) {
        for (final item in media['gallery'] as List) {
          final raw = item is Map ? item['url']?.toString() : item?.toString();
          final url = normalise(raw ?? '');
          if (url.isNotEmpty) return url;
        }
      }
    }

    // 2. attributes.Portfolio: "url1|url2|url3"
    final attributes = service['attributes'];
    if (attributes is Map) {
      final portfolio = attributes['Portfolio']?.toString() ?? '';
      for (final part in portfolio.split('|')) {
        final url = normalise(part);
        if (url.isNotEmpty) return url;
      }
    }

    // No usable photo — _railCard renders its own placeholder.
    return '';
  }

  Widget _buildVenuesSection() {
    final cards = <Widget>[];
    for (var i = 0; i < venues.length; i++) {
      final venue = venues[i];
      final vendor = (venue is Map && venue['vendor'] is Map)
          ? venue['vendor'] as Map<String, dynamic>
          : <String, dynamic>{};
      final attributes = (venue is Map && venue['attributes'] is Map)
          ? venue['attributes'] as Map<String, dynamic>
          : <String, dynamic>{};

      final String imageUrl = _serviceImageUrl(venue);

      final String name =
          (vendor['businessName'] ??
                  attributes['vendor_name'] ??
                  attributes['name'] ??
                  "No Name")
              .toString();
      final String location =
          (attributes['city'] ??
                  attributes['address'] ??
                  vendor['city'] ??
                  'Unknown Location')
              .toString();
      String price = "--";
      final veg = attributes['veg_price']?.toString() ?? "";
      final nonVeg = attributes['non_veg_price']?.toString() ?? "";
      if (veg.isNotEmpty || nonVeg.isNotEmpty) {
        if (veg.isNotEmpty && nonVeg.isNotEmpty) {
          // price = "₹$veg - ₹$nonVeg";
          // These are the veg and non-veg plate rates, not a range: shown as
          // "₹656 - ₹550" the card read like a backwards range. "Starting
          // from" takes the lower of the two.
          final v = num.tryParse(veg.replaceAll(RegExp(r'[^0-9.]'), ''));
          final n = num.tryParse(nonVeg.replaceAll(RegExp(r'[^0-9.]'), ''));
          price = (v != null && n != null)
              ? "₹${v <= n ? veg : nonVeg}"
              : "₹$veg";
        } else {
          price = "₹${veg.isNotEmpty ? veg : nonVeg}";
        }
        price = "Starting from $price";
      }

      cards.add(
        _railCard(
          index: i,
          imageUrl: imageUrl,
          name: name,
          location: location,
          price: price,
          onTap: () {
            Navigator.push(
              context,
              AnimatedPageRoute(page: VendorDetailsScreen(service: venue)),
            );
          },
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: _selectedCity != null
              ? 'Venues in $_selectedCity'
              : 'Venues in your city',
          subtitle: 'Handpicked spaces for your celebration',
          accent: true,
        ),
        _rail(
          loading: isLoadingVenues,
          isEmpty: venues.isEmpty,
          emptyTitle: 'No venues found',
          emptyMessage: 'Try changing your city or check back soon.',
          height: 246,
          children: cards,
        ),
      ],
    );
  }

  Widget _buildViewAllVenuesButton(BuildContext context) {
    return _viewAllButton('View all Venues', () {
      Navigator.push(
        context,
        AnimatedPageRoute(
          page: VendorServicesScreen(
            // subcategoryName: "venues", // 👈 pass category name
            subcategoryName: 'Venues',
            vendorType: 'Venues',
            filterBySubcategory: false,
            initialCity: _selectedCity, // carry the home page's city over
          ),
        ),
      );
    });
  }

  Widget _buildPhotographerSection() {
    final cards = <Widget>[];
    for (var i = 0; i < photographers.length; i++) {
      final photo = photographers[i];
      final vendor = (photo is Map && photo['vendor'] is Map)
          ? photo['vendor'] as Map<String, dynamic>
          : {};

      final attributes = (photo is Map && photo['attributes'] is Map)
          ? photo['attributes'] as Map<String, dynamic>
          : {};

      final String imageUrl = _serviceImageUrl(photo);

      final String name =
          (vendor['businessName'] ??
                  attributes['vendor_name'] ??
                  attributes['name'] ??
                  "No Name")
              .toString();
      final String location =
          (attributes['city'] ??
                  attributes['address'] ??
                  vendor['city'] ??
                  'Unknown Location')
              .toString();
      String price = "--";
      final startPrice = attributes['PriceRange']?.toString() ?? "";
      if (startPrice.isNotEmpty) price = "Price Range ₹$startPrice";

      cards.add(
        _railCard(
          index: i,
          imageUrl: imageUrl,
          name: name,
          location: location,
          price: price,
          onTap: () {
            Navigator.push(
              context,
              AnimatedPageRoute(page: VendorDetailsScreen(service: photo)),
            );
          },
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: _selectedCity != null
              ? 'Photographers in $_selectedCity'
              : 'Photographers for you',
          subtitle: 'Storytellers who capture every moment',
          accent: true,
        ),
        _rail(
          loading: isLoadingPhotographers,
          isEmpty: photographers.isEmpty,
          emptyTitle: 'No photographers found',
          emptyMessage: 'Try changing your city or check back soon.',
          height: 246,
          children: cards,
        ),
      ],
    );
  }

  Widget _buildViewAllPhotographersButton() {
    return _viewAllButton('View all Photographers', () {
      Navigator.push(
        context,
        AnimatedPageRoute(
          page: VendorServicesScreen(
            // subcategoryName: "photographer", // 👈 pass category name
            subcategoryName: 'Photographers',
            vendorType: 'Photographers',
            filterBySubcategory: false,
            initialCity: _selectedCity, // carry the home page's city over
          ),
        ),
      );
    });
  }

  Widget _buildWeddingChecklistSection({
    required int completedCount,
    required int totalTasks,
    required List<HomeChecklistTask> upcomingTasks,
    required VoidCallback onTap,
  }) {
    final progress = totalTasks == 0 ? 0.0 : completedCount / totalTasks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Wedding Checklist',
          subtitle: 'Stay on top of every task',
          accent: true,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.md,
          ),
        ),
        Padding(
          padding: AppSpacing.page,
          child: AppCard(
            onTap: onTap,
            padding: EdgeInsets.zero,
            radius: AppRadii.lg,
            shadow: AppColors.shadowMd,
            gradient: const LinearGradient(
              colors: [AppColors.primary, Color(0xFFFF6B35)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -20,
                  right: -20,
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -10,
                  right: 30,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                checklistLoading
                                    ? const SizedBox(
                                        height: 34,
                                        width: 90,
                                        child: LoadingShimmer(
                                          child: SkeletonBox(
                                            width: 90,
                                            height: 26,
                                            radius: AppRadii.sm,
                                          ),
                                        ),
                                      )
                                    : Text(
                                        '$completedCount/$totalTasks',
                                        style: AppText.display.copyWith(
                                          color: Colors.white,
                                        ),
                                      ),
                                Text(
                                  'Tasks done',
                                  style: AppText.bodyStrong.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.25),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Progress bar
                      ClipRRect(
                        borderRadius: AppRadii.rPill,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
                          duration: AppMotion.slow,
                          curve: AppMotion.standard,
                          builder: (context, value, _) =>
                              LinearProgressIndicator(
                                value: value,
                                minHeight: 6,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.28,
                                ),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: AppRadii.rSm,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Upcoming tasks', style: AppText.label),
                            const SizedBox(height: AppSpacing.sm),
                            if (upcomingTasks.isEmpty)
                              Text(
                                checklistLoading
                                    ? 'Loading your checklist…'
                                    : 'Nothing pending — you are all caught up!',
                                style: AppText.caption,
                              )
                            else
                              // Each row is tappable to mark the task done in
                              // place, matching the website's UpcomingTask
                              // checkboxes. The card's own onTap (open the
                              // full checklist) stays available everywhere
                              // else on the card.
                              ...upcomingTasks.map((task) {
                                final busy = _completingTaskIds.contains(
                                  task.id,
                                );
                                return InkWell(
                                  onTap: busy
                                      ? null
                                      : () => _completeChecklistTaskFromHome(
                                          task,
                                        ),
                                  borderRadius: AppRadii.rSm,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: busy
                                              ? const Padding(
                                                  padding: EdgeInsets.all(2),
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : Icon(
                                                  Icons
                                                      .radio_button_unchecked,
                                                  size: 18,
                                                  color: AppColors.primary,
                                                ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: Text(
                                            task.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppText.bodySm.copyWith(
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Budget / guests / wishlist summary cards, next to the checklist card
  /// above. Ports React's `Wedding.jsx` dashboard-home tab (src (1)/src) as a
  /// row of tappable summaries over the app's existing screens, rather than a
  /// separate "dashboard" route — each card just opens the real screen.
  ///
  /// Deliberately not ported from the source: its own Budget card there is
  /// never actually fetched (state initialised, never loaded — always shows
  /// ₹0), and its "Service Hired: 0 of 25" stat is a hardcoded literal, not
  /// data. Real computed values are used here instead.
  Widget _buildDashboardSummaryCards() {
    final remaining = (budgetTotal - budgetSpent).clamp(0, double.infinity);
    return Padding(
      padding: AppSpacing.page,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _DashboardSummaryCard(
                icon: Icons.account_balance_wallet_outlined,
                iconColor: const Color(0xFF2E7D32),
                label: 'Budget left',
                loading: budgetLoading,
                value: '₹${remaining.toStringAsFixed(0)}',
                caption: budgetTotal > 0
                    ? 'of ₹${budgetTotal.toStringAsFixed(0)}'
                    : 'Set your budget',
                onTap: () => _openPersonal(
                  const BudgetPage(),
                  reason: 'Sign in to plan and track your wedding budget.',
                  thenReload: _loadBudgetSummary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: _DashboardSummaryCard(
                icon: Icons.people_outline,
                iconColor: const Color(0xFF1565C0),
                label: 'Guests',
                loading: guestsLoading,
                value: '$attendingGuestsCount',
                caption: 'of $totalGuestsCount attending',
                onTap: () => _openPersonal(
                  const GuestListDashboard(),
                  reason: 'Sign in to build and manage your guest list.',
                  thenReload: _loadGuestSummary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: _DashboardSummaryCard(
                icon: Icons.favorite_outline,
                iconColor: const Color(0xFFC2185B),
                label: 'Wishlist',
                loading: wishlistLoading,
                value: '$wishlistCount',
                caption: wishlistCount == 1 ? 'vendor saved' : 'vendors saved',
                onTap: () => _openPersonal(
                  const FavouritesPage(),
                  reason: 'Sign in to see the vendors you have saved.',
                  thenReload: _loadWishlistSummary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrendingTodaySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Trending Today',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            Text(
              'Trendy themes',
              style: TextStyle(fontSize: 14, color: Colors.grey[600]),
            ),
          ],
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildTrendingCard('assets/1.webp', Colors.pink[50]!),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildTrendingCard('assets/12.webp', Colors.orange[50]!),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTrendingCard(String imagePath, Color bgColor) {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: imagePath.startsWith("http")
            ? NetworkImageWidget(
                url: imagePath,
                fit: BoxFit.cover,
                width: double.infinity,
              )
            : Image.asset(
                imagePath,
                fit: BoxFit.cover,
                width: double.infinity,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.broken_image,
                  color: Colors.grey,
                  size: 40,
                ),
              ),
      ),
    );
  }

  Widget _buildViewAllTrendingButton() {
    return InkWell(
      onTap: () {},
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.pink),
          borderRadius: BorderRadius.circular(25),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'View all trending today',
              style: TextStyle(
                color: Colors.pink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(width: 5),
            Icon(Icons.arrow_forward_ios, color: Colors.pink, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildHappyWedsServicesSection() {
    return InkWell(
      onTap: () {},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'HappyWeds Services',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 15),
          Container(
            width: double.infinity,
            height: 120,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    height: double.infinity,
                    color: Colors.brown[200],
                    child: const Center(
                      child: Icon(Icons.image, color: Colors.brown, size: 40),
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: 0.3),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.3),
                      ],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                  child: const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Myshrä',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Find your perfect match in seconds',
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildServiceCard(
                  'Couple Services',
                  'Book your perfect shoot',
                  'assets/25.webp',
                  Colors.green[100]!,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildServiceCard(
                  'Couple Services',
                  'Book your perfect shoot',
                  'assets/26.webp',
                  Colors.orange[100]!,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildServiceCard(
    String title,
    String subtitle,
    String imagePath,
    Color bgColor,
  ) {
    return Container(
      height: 100,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              height: double.infinity,
              color: bgColor,
              child: Image.asset(imagePath, fit: BoxFit.cover),
            ),
          ),
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                colors: [
                  Colors.black.withValues(alpha: 0.4),
                  Colors.transparent,
                ],
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
              ),
            ),
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeddingIdeasSection() {
    return InkWell(
      onTap: () {},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Wedding Ideas',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                child: _buildWeddingIdeaCard(
                  'Wedding day bridal portrait',
                  'assets/23.webp',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildWeddingIdeaCard(
                  'Romantic couple shot',
                  'assets/24.webp',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeddingIdeaCard(String title, String imagePath) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 140,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              child: Image.asset(
                imagePath,
                fit: BoxFit.cover,
                width: double.infinity,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewAllWeddingIdeasButton() {
    return InkWell(
      onTap: () {},
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.pink),
          borderRadius: BorderRadius.circular(25),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'View all Wedding ideas',
              style: TextStyle(
                color: Colors.pink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(width: 5),
            Icon(Icons.arrow_forward_ios, color: Colors.pink, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildFeaturedVideoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Featured video',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 15),
        Container(
          width: double.infinity,
          height: 180,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  height: double.infinity,
                  color: Colors.green[200],
                  child: const Center(
                    child: Icon(Icons.image, color: Colors.green, size: 50),
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                height: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.black.withValues(alpha: 0.3),
                ),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow,
                      color: Colors.pink,
                      size: 30,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------- INTERESTING READS (blogs) --------
  // Widget _buildInterestingReadsSection() {
  //   return Column(
  //     crossAxisAlignment: CrossAxisAlignment.start,
  //     children: [
  //       const Text(
  //         'Interesting reads',
  //         style: TextStyle(
  //             fontSize: 18,
  //             fontWeight: FontWeight.bold,
  //             color: Colors.black87),
  //       ),
  //       const SizedBox(height: 15),
  //
  //       isLoadingBlogPosts
  //           ? const Center(child: CircularProgressIndicator())
  //           : blogPosts.isEmpty
  //           ? const Text('No blog posts found')
  //           : Column(
  //         children: [
  //           SingleChildScrollView(
  //             scrollDirection: Axis.horizontal,
  //             child: Row(
  //               children: blogPosts.take(5).map<Widget>((post) {
  //                 final title = post['name'] ?? 'No title';
  //                 final imageUrl = (post['image'] != null &&
  //                     post['image'].toString().isNotEmpty)
  //                     ? post['image'].toString()
  //                     : 'https://via.placeholder.com/300x200';
  //
  //                 return Container(
  //                   height: 120,
  //                   width: 160,
  //                   margin: const EdgeInsets.only(right: 12),
  //                   decoration: BoxDecoration(
  //                       borderRadius: BorderRadius.circular(8)),
  //                   child: ClipRRect(
  //                     borderRadius: BorderRadius.circular(8),
  //                     child: Stack(
  //                       children: [
  //                         Image.network(
  //                           imageUrl,
  //                           fit: BoxFit.cover,
  //                           width: double.infinity,
  //                           height: double.infinity,
  //                           errorBuilder: (_, __, ___) =>
  //                               Container(color: Colors.grey[300]),
  //                         ),
  //                         Container(
  //                           padding: const EdgeInsets.all(8),
  //                           alignment: Alignment.bottomLeft,
  //                           decoration: BoxDecoration(
  //                             gradient: LinearGradient(
  //                               colors: [
  //                                 Colors.black.withValues(alpha: 0.4),
  //                                 Colors.transparent
  //                               ],
  //                               begin: Alignment.bottomCenter,
  //                               end: Alignment.topCenter,
  //                             ),
  //                           ),
  //                           child: Text(
  //                             title,
  //                             style: const TextStyle(
  //                                 color: Colors.white, fontSize: 12),
  //                             maxLines: 2,
  //                             overflow: TextOverflow.ellipsis,
  //                           ),
  //                         ),
  //                       ],
  //                     ),
  //                   ),
  //                 );
  //               }).toList(),
  //             ),
  //           ),
  //           //
  //           // const SizedBox(height: 8),
  //           //
  //           // // ✅ NO 'post' HERE
  //           // Text(
  //           //   blogPosts.isNotEmpty
  //           //       ? (blogPosts.first['description'] ?? '')
  //           //       : '',
  //           //   style: const TextStyle(
  //           //       fontSize: 14,
  //           //       color: Colors.black87,
  //           //       height: 1.4),
  //           // ),
  //           //
  //           // const SizedBox(height: 16),
  //           //
  //           // InkWell(
  //           //   onTap: () {},
  //           //   child: Container(
  //           //     width: double.infinity,
  //           //     padding:
  //           //     const EdgeInsets.symmetric(vertical: 12),
  //           //     decoration: BoxDecoration(
  //           //         border:
  //           //         Border.all(color: Color(0xFFE91E63)),
  //           //         borderRadius: BorderRadius.circular(25)),
  //           //     child: const Text(
  //           //       'View all interesting reads >',
  //           //       textAlign: TextAlign.center,
  //           //       style: TextStyle(
  //           //           color: Color(0xFFE91E63),
  //           //           fontSize: 14,
  //           //           fontWeight: FontWeight.w500),
  //           //     ),
  //           //   ),
  //           // )
  //         ],
  //       ),
  //     ],
  //   );
  // }
  Widget _buildInterestingReadsSection() {
    // The title/excerpt boxes were fixed at 38/34px, which clipped the second
    // excerpt line at the large phone font. Grow them with the text scale.
    // Android 14+ scales small fonts more than large ones, so scale the font
    // size (not the box height) and multiply by line height × lines.
    final ts = MediaQuery.textScalerOf(context);
    double twoLines(TextStyle st) =>
        ts.scale(st.fontSize!) * (st.height ?? 1.2) * 2 + 1;
    final double titleBoxH = math.max(38, twoLines(AppText.cardTitle));
    final double descBoxH = math.max(34, twoLines(AppText.cardSubtitle));
    final double captionGrow =
        (ts.scale(AppText.caption.fontSize!) - AppText.caption.fontSize!) *
            (AppText.caption.height ?? 1.2);
    final double railExtra =
        (titleBoxH - 38) + (descBoxH - 34) + math.max(0, captionGrow);
    final cards = <Widget>[];
    for (var index = 0; index < blogPosts.length; index++) {
      final post = blogPosts[index];
      final img = post['image'] ?? "";
      final title = post['title'] ?? "";
      final shortDesc = post['shortDescription'] ?? "";
      final author = post['author'] ?? "";
      final date = post['date']?.toString().split("T").first ?? "";

      cards.add(
        FadeSlideIn.staggered(
          index: index,
          offset: const Offset(0.08, 0),
          child: SizedBox(
            width: 264,
            child: AppCard(
              padding: EdgeInsets.zero,
              radius: AppRadii.lg,
              shadow: AppColors.shadowSm,
              onTap: () {
                Navigator.push(
                  context,
                  // AnimatedPageRoute(
                  //   page: BlogDetailPage(
                  //     title: post['title'] ?? '',
                  //     date: post['postDate']?.toString().split("T").first ?? '',
                  //     author: post['author'] ?? '',
                  //     image: post['image'] ?? '',
                  //     content: post['shortDescription'] ?? '',
                  //     category: post['category']?['name'] ?? '',
                  //   ),
                  // ),
                  // The full article from /blogs/:id, like the website's
                  // teaser → /blog/:id (the old page showed only the excerpt).
                  AnimatedPageRoute(
                    page: BlogArticlePage(
                      blogId: '${post['id'] ?? ''}',
                      preview: BlogSummary.fromJson(post),
                    ),
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  NetworkImageWidget(
                    url: img,
                    width: 264,
                    height: 132,
                    memCacheWidth: 640,
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          // height: 38,
                          height: titleBoxH,
                          child: Text(
                            title,
                            style: AppText.cardTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          // height: 34,
                          height: descBoxH,
                          child: Text(
                            shortDesc,
                            style: AppText.cardSubtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        const Divider(height: 1),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.caption.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(date, style: AppText.caption),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Interesting Reads',
          subtitle: 'Ideas, tips and real stories',
          accent: true,
        ),
        _rail(
          loading: isLoadingBlogPosts,
          isEmpty: blogPosts.isEmpty,
          emptyTitle: 'No stories yet',
          emptyMessage: 'New reads are published regularly — check back soon.',
          // height: 282,
          height: 282 + railExtra,
          children: cards,
        ),
      ],
    );
  }

  Widget _buildViewAllInterestingReadsButton() {
    return _viewAllButton('View all Interesting reads', () {
      Navigator.push(
        context,
        AnimatedPageRoute(page: Ideas(initialSubTabIndex: 1)),
      );
    });
  }

  // -------- REAL WEDDINGS --------
  // Widget _buildRealWeddingsSection() {
  //   return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
  //     const Text('Real weddings we love', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
  //     const SizedBox(height: 16),
  //     isLoadingRealWeddings
  //         ? const Center(child: CircularProgressIndicator())
  //         : realWeddings.isEmpty
  //         ? const Text("No real weddings found")
  //         : SingleChildScrollView(
  //       scrollDirection: Axis.horizontal,
  //       child: Row(children: realWeddings.map<Widget>((wedding) {
  //         final cover = (wedding is Map) ? (wedding['cover_photo'] ?? '') : '';
  //         final title = (wedding is Map) ? (wedding['title'] ?? 'No title') : wedding.toString();
  //         final imageUrl = cover.toString().isNotEmpty ? cover.toString() : 'https://via.placeholder.com/300x200';
  //         final city = (wedding is Map) ? (wedding['city'] ?? '') : '';
  //         return Container(
  //           width: 200,
  //           margin: const EdgeInsets.only(right: 12),
  //           child: InkWell(
  //             onTap: () {
  //               // open wedding details screen
  //             },
  //             child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
  //               ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(imageUrl, height: 120, width: 200, fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) => Container(height: 120, width: 200, color: Colors.grey[300], child: const Icon(Icons.image)))),
  //               const SizedBox(height: 8),
  //               Text(title.toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
  //               const SizedBox(height: 4),
  //               Text(city.toString(), style: const TextStyle(fontSize: 12, color: Colors.grey), maxLines: 1, overflow: TextOverflow.ellipsis),
  //             ]),
  //           ),
  //         );
  //       }).toList()),
  //     ),
  //   ]);
  // }
  Widget _buildRealWeddingsSection() {
    final cards = <Widget>[];
    for (var index = 0; index < realWeddings.length; index++) {
      final wedding = realWeddings[index];
      final String imageUrl = wedding['cover_photo'] ?? "";
      final String title = wedding['title'] ?? "";
      final String city = wedding['city'] ?? "";
      final String date = wedding['wedding_date'] ?? "";

      cards.add(
        FadeSlideIn.staggered(
          index: index,
          offset: const Offset(0.08, 0),
          child: SizedBox(
            width: 200,
            child: AppCard(
              padding: EdgeInsets.zero,
              radius: AppRadii.lg,
              shadow: AppColors.shadowMd,
              onTap: () {
                Navigator.push(
                  context,
                  AnimatedPageRoute(
                    page: RealWeddingDetailPage(
                      wedding: RealWedding.fromJson(wedding),
                    ),
                  ),
                );
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Wedding cover image + readability scrim
                  NetworkImageWidget(
                    url: imageUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 520,
                    scrim: true,
                    placeholderIcon: Icons.photo_camera_back_outlined,
                  ),

                  // Text bottom area
                  Positioned(
                    bottom: AppSpacing.md,
                    left: AppSpacing.md,
                    right: AppSpacing.md,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: AppText.cardTitle.copyWith(
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 12,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                city,
                                style: AppText.caption.copyWith(
                                  color: Colors.white70,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (date.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            date,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption.copyWith(
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Real Weddings We Love',
          subtitle: 'Inspiration from couples like you',
          accent: true,
        ),
        _rail(
          loading: isLoadingRealWeddings,
          isEmpty: realWeddings.isEmpty,
          emptyTitle: 'No real weddings yet',
          emptyMessage: 'Beautiful stories are on their way.',
          height: 230,
          children: cards,
        ),
      ],
    );
  }

  Widget _buildViewAllRealWeddingsButton() {
    return _viewAllButton('View all Real Weddings', () {
      Navigator.push(
        context,
        AnimatedPageRoute(page: Ideas(initialSubTabIndex: 2)),
      );
    });
  }

  // Helper
  String _getLocationDisplayText() {
    if (_selectedCity != null) return _selectedCity!;
    if (_detectingCity) return 'Detecting location…';
    if (_selectedState != null) return _selectedState!;
    if (_selectedCountry != null) return _selectedCountry!;
    return "Select Location";
  }
}

/// Sentinel row that clears the city filter and shows results from everywhere.
const String _kAllCitiesOption = 'All cities (India)';

/// Sentinel row that detects the city from the device's location.
const String _kCurrentLocationOption = 'Use my current location';

// Simple SearchDelegate for city selection
class _CitySearchDelegate extends SearchDelegate<String> {
  final List<String> cities;

  /// City currently in effect, ticked in the list so the user can see it.
  final String? currentCity;

  /// The full list runs to a few thousand entries; showing all of them before
  /// the user has typed anything is noise, so the idle list is capped.
  static const int _idleLimit = 40;

  _CitySearchDelegate(this.cities, {this.currentCity})
    : super(searchFieldLabel: 'Search city');

  /// SearchDelegate builds its own theme and styles the field from
  /// `textTheme.titleLarge`, so the typed text picks up whatever colour the
  /// ambient theme happens to supply — which rendered white on the white
  /// search bar. Pin the brand pink here instead of inheriting it.
  @override
  ThemeData appBarTheme(BuildContext context) {
    final base = super.appBarTheme(context);
    final queryStyle = AppText.sectionTitle.copyWith(color: AppColors.primary);

    return base.copyWith(
      textTheme: base.textTheme.copyWith(titleLarge: queryStyle),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: Colors.white,
        titleTextStyle: queryStyle,
        iconTheme: const IconThemeData(color: AppColors.primary, size: 22),
        actionsIconTheme: const IconThemeData(
          color: AppColors.primary,
          size: 22,
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        hintStyle: AppText.body.copyWith(
          color: AppColors.primary.withValues(alpha: 0.45),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionColor: AppColors.primary.withValues(alpha: 0.2),
        selectionHandleColor: AppColors.primary,
      ),
    );
  }

  List<String> _matches() {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return cities.take(_idleLimit).toList();

    // Prefix matches first — typing "pun" should surface Pune above
    // "Rajapunnapuram".
    final starts = <String>[];
    final contains = <String>[];
    for (final c in cities) {
      final lower = c.toLowerCase();
      if (lower.startsWith(q)) {
        starts.add(c);
      } else if (lower.contains(q)) {
        contains.add(c);
      }
    }
    return [...starts, ...contains];
  }

  Widget _buildList(BuildContext context) {
    final matches = _matches();

    if (matches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('No city matches "$query".', textAlign: TextAlign.center),
        ),
      );
    }

    // "Use my current location" and "All cities" always sit at the top, so
    // detection can be re-run and the filter undone.
    // final rows = <String>[_kAllCitiesOption, ...matches];
    final rows = <String>[
      _kCurrentLocationOption,
      _kAllCitiesOption,
      ...matches,
    ];

    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (_, i) {
        final value = rows[i];
        final isAll = value == _kAllCitiesOption;
        final isHere = value == _kCurrentLocationOption;
        final selected = isHere
            ? false
            : isAll
            ? currentCity == null
            : value == currentCity;

        return ListTile(
          leading: Icon(
            isHere
                ? Icons.my_location_rounded
                : isAll
                ? Icons.public_rounded
                : Icons.location_city_rounded,
            size: 20,
            color: AppColors.primary,
          ),
          title: Text(
            value,
            style: AppText.body.copyWith(
              color: selected ? AppColors.primary : AppColors.textPrimary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          trailing: selected
              ? const Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: AppColors.primary,
                )
              : null,
          onTap: () => close(context, value),
        );
      },
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) => [
    IconButton(icon: const Icon(Icons.clear), onPressed: () => query = ''),
  ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back),
    // Empty result == cancelled; the caller keeps the existing city.
    onPressed: () => close(context, ''),
  );

  @override
  Widget buildResults(BuildContext context) => _buildList(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildList(context);
}

// Placeholder VendorCategory model - replace with your actual model
class VendorCategory {
  final String name;
  final String heroImage;
  final List<dynamic> subcategories;

  VendorCategory({
    required this.name,
    required this.heroImage,
    required this.subcategories,
  });

  factory VendorCategory.fromJson(Map<String, dynamic> json) {
    return VendorCategory(
      name: json['name'] ?? '',
      heroImage: json['hero_image'] ?? '',
      subcategories: json['subcategories'] ?? [],
    );
  }
}

// class _CitySearchDelegate extends SearchDelegate<String> {
//   final List<String> cities;
//
//   _CitySearchDelegate(this.cities) : super(searchFieldLabel: "Search City");
//
//   @override
//   List<Widget>? buildActions(BuildContext context) {
//     return [
//       if (query.isNotEmpty)
//         IconButton(
//           icon: const Icon(Icons.clear),
//           onPressed: () => query = '',
//         ),
//     ];
//   }
//
//   @override
//   Widget? buildLeading(BuildContext context) {
//     return IconButton(
//       icon: const Icon(Icons.arrow_back),
//       onPressed: () => close(context, ''),
//     );
//   }
//
//   @override
//   Widget buildResults(BuildContext context) {
//     final results = cities
//         .where((city) => city.toLowerCase().contains(query.toLowerCase()))
//         .toList();
//
//     return ListView.builder(
//       itemCount: results.length,
//       itemBuilder: (_, i) => ListTile(
//         title: Text(results[i]),
//         onTap: () => close(context, results[i]),
//       ),
//     );
//   }
//
//   @override
//   Widget buildSuggestions(BuildContext context) {
//     final suggestions = cities
//         .where((city) => city.toLowerCase().contains(query.toLowerCase()))
//         .toList();
//
//     return ListView.builder(
//       itemCount: suggestions.length,
//       itemBuilder: (_, i) => ListTile(
//         title: Text(suggestions[i]),
//         onTap: () => close(context, suggestions[i]),
//       ),
//     );
//   }
// }

class BottomBars extends StatefulWidget {
  const BottomBars({super.key});

  @override
  State<BottomBars> createState() => _BottomBarsState();
}

class _BottomBarsState extends State<BottomBars> {
  int _selectedIndex = 0;

  // "Home" buttons on inner screens (AppTabs.goHome) land here.
  @override
  void initState() {
    super.initState();
    AppTabs.requests.addListener(_onTabRequest);
  }

  @override
  void dispose() {
    AppTabs.requests.removeListener(_onTabRequest);
    super.dispose();
  }

  void _onTabRequest() {
    final tab = AppTabs.requests.value;
    if (tab < 0 || tab >= _screens.length || !mounted) return;
    setState(() => _selectedIndex = tab);
  }

  // All screens for bottom nav
  final List<Widget> _screens = [
    const WeddingHomePage(),
    // const VenuesScreen(),
    // The Venues tab is the shared listing now — the website uses one
    // listing (MainSection/SubSection) for venues and vendors. The old
    // VenuesScreen had an unreachable filter sheet, dead Call/WhatsApp
    // buttons, a page-size bug and ignored the chosen city.
    const VendorServicesScreen(
      subcategoryName: 'Venues',
      vendorType: 'Venues',
      filterBySubcategory: false,
      embedded: true,
    ),
    // Studio tab hidden for now (2026-12-14, not in use yet; keep for later).
    // Re-enable together with its _NavItem below — the two lists must stay
    // the same length and order.
    // VirtualTryOnScreennnnnnn(),
    // Planning tab (2026-12-14) takes the middle slot Studio used.
    const PlanningTabScreen(),
    const VendorCategoriesScreen(),
    MoreOptionsScreen(),
    // VenueDetailsScreen()
    // const MoreScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _screens),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  static const List<_NavItem> _navItems = [
    _NavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    _NavItem(
      icon: Icons.location_on_outlined,
      activeIcon: Icons.location_on_rounded,
      label: 'Venues',
    ),
    // Studio tab hidden for now (2026-12-14); see _screens above.
    // _NavItem(
    //   icon: Icons.auto_awesome_outlined,
    //   activeIcon: Icons.auto_awesome,
    //   label: 'Studio',
    //   isCenter: true,
    // ),
    _NavItem(
      icon: Icons.event_note_outlined,
      activeIcon: Icons.event_note_rounded,
      label: 'Planning',
    ),
    _NavItem(
      icon: Icons.people_outline_rounded,
      activeIcon: Icons.people_rounded,
      label: 'Vendors',
    ),
    _NavItem(
      icon: Icons.menu_rounded,
      activeIcon: Icons.menu_open_rounded,
      label: 'More',
    ),
  ];

  Widget _buildBottomNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          // The centre item is the tallest: 42 (raised circle) + 3 + label +
          // 3 + 2.5 (indicator). At the default text scale that comes to
          // 64.5, so 64 overflowed by half a pixel — 70 leaves headroom.
          height: 70,
          child: Row(
            children: List.generate(_navItems.length, (index) {
              final item = _navItems[index];
              final selected = _selectedIndex == index;

              return Expanded(
                child: Semantics(
                  selected: selected,
                  button: true,
                  label: item.label,
                  child: InkWell(
                    onTap: () => _onItemTapped(index),
                    splashColor: Colors.white24,
                    highlightColor: Colors.white10,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (item.isCenter)
                          // Raised centre action keeps the Design Studio
                          // prominent, as before.
                          AnimatedScale(
                            scale: selected ? 1.06 : 1,
                            duration: AppMotion.fast,
                            curve: AppMotion.standard,
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: AppColors.shadowSm,
                              ),
                              padding: const EdgeInsets.all(2),
                              child: ClipOval(
                                child: Image.asset(
                                  'assets/tryimg.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.auto_awesome,
                                    color: AppColors.primary,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          AnimatedSwitcher(
                            duration: AppMotion.fast,
                            child: Icon(
                              selected ? item.activeIcon : item.icon,
                              key: ValueKey(selected),
                              size: 23,
                              color: selected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.66),
                            ),
                          ),
                        const SizedBox(height: 3),
                        // Flexible so a large system text scale shrinks the
                        // label instead of overflowing the bar.
                        Flexible(
                          child: AnimatedDefaultTextStyle(
                            duration: AppMotion.fast,
                            style: AppText.caption.copyWith(
                              fontSize: 10.5,
                              color: selected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.66),
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        // Active indicator
                        AnimatedContainer(
                          duration: AppMotion.fast,
                          curve: AppMotion.standard,
                          margin: const EdgeInsets.only(top: 3),
                          height: 2.5,
                          width: selected ? 18 : 0,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.isCenter = false,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isCenter;
}

class LocationService {
  // GET .../countries/cities/q?country=India
  // -> {"error": false, "msg": "cities in India retrieved", "data": [...]}
  //
  // NOTE: the `www.` host 404s on this API — only the apex domain serves it,
  // which is why this call never returned anything before.
  static Future<List<String>> fetchCities(String country) async {
    final uri = Uri.https(
      'countriesnow.space',
      '/api/v0.1/countries/cities/q',
      {'country': country},
    );

    final response = await http.get(
      uri,
      headers: {"Accept": "application/json"},
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['error'] == false) {
        return List<String>.from(data['data']); // returns list of city names
      } else {
        throw Exception(data['msg'] ?? "Failed to fetch cities");
      }
    } else {
      throw Exception("HTTP Error: ${response.statusCode}");
    }
  }
}

class CategoryItemsScreen extends StatefulWidget {
  final VendorCategory category;

  const CategoryItemsScreen({Key? key, required this.category})
    : super(key: key);

  @override
  State<CategoryItemsScreen> createState() => _CategoryItemsScreenState();
}

class _CategoryItemsScreenState extends State<CategoryItemsScreen> {
  List<dynamic> _services = [];
  bool _loading = false;

  Future<void> fetchServices(String subcategoryName) async {
    setState(() => _loading = true);
    try {
      final url =
          "${ApiConfig.apiBase}/vendor-services?subCategory=${Uri.encodeComponent(subcategoryName)}";
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = visibleVendors(json.decode(response.body));
        setState(() {
          _services = data;
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF69B4), Color(0xFFFFB6C1), Colors.white],
            stops: [0.0, 0.3, 0.6],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // AppBar style header
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios,
                        color: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        category.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),

              // Subcategory selector
              SizedBox(
                height: 60,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: category.subcategories.length,
                  itemBuilder: (context, index) {
                    final sub = category.subcategories[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.pink,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(25),
                          ),
                        ),
                        onPressed: () => fetchServices(sub.name),
                        child: Text(
                          sub.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.pink),
                      )
                    : _services.isEmpty
                    ? const Center(
                        child: Text("Select a subcategory to view vendors"),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _services.length,
                        itemBuilder: (context, index) {
                          final item = _services[index];
                          final image = item['hero_image'] != null
                              ? "${ApiConfig.baseUrl}${item['hero_image']}"
                              : "https://via.placeholder.com/400x300?text=No+Image";

                          return Container(
                            margin: const EdgeInsets.only(bottom: 20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.1),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(12),
                                  ),
                                  child: NetworkImageWidget(
                                    url: image,
                                    height: 200,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(12.0),
                                  child: Text(
                                    item['name'] ?? 'No name',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VideoIcon extends StatefulWidget {
  const VideoIcon({super.key});

  @override
  State<VideoIcon> createState() => _VideoIconState();
}

class _VideoIconState extends State<VideoIcon> {
  late VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset('assets/shadiai.mp4')
      ..initialize().then((_) {
        _controller.setLooping(true);
        _controller.play();
        setState(() {});
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      width: 40,
      child: _controller.value.isInitialized
          ? VideoPlayer(_controller)
          : const SizedBox(),
    );
  }
}

class HomeShimmerOverlay extends StatelessWidget {
  const HomeShimmerOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Colors.white.withValues(alpha: 0.95),
      child: SafeArea(
        child: Shimmer.fromColors(
          baseColor: Colors.grey.shade300,
          highlightColor: Colors.grey.shade100,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                /// 🔹 Header placeholder
                Container(
                  height: 60,
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),

                const SizedBox(height: 24),

                /// 🔹 Category cards
                Row(
                  children: List.generate(3, (index) {
                    return Expanded(
                      child: Container(
                        height: 90,
                        margin: EdgeInsets.only(right: index == 2 ? 0 : 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    );
                  }),
                ),

                const SizedBox(height: 30),

                /// 🔹 Section title
                Container(height: 16, width: 180, color: Colors.white),

                const SizedBox(height: 16),

                /// 🔹 Horizontal list shimmer
                SizedBox(
                  height: 160,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemBuilder: (_, __) => Container(
                      width: 140,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    separatorBuilder: (_, __) => const SizedBox(width: 16),
                    itemCount: 4,
                  ),
                ),

                const SizedBox(height: 30),

                /// 🔹 Large card
                Container(
                  height: 200,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),

                const SizedBox(height: 60),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One tappable summary tile used by [_HomeScreenState._buildDashboardSummaryCards].
class _DashboardSummaryCard extends StatelessWidget {
  const _DashboardSummaryCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.caption,
    required this.loading,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String caption;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      radius: AppRadii.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: AppSpacing.sm),
          loading
              ? const SizedBox(
                  height: 20,
                  width: 60,
                  child: LoadingShimmer(
                    child: SkeletonBox(
                      width: 60,
                      height: 16,
                      radius: AppRadii.sm,
                    ),
                  ),
                )
              : Text(
                  value,
                  style: AppText.bodyStrong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          Text(
            label,
            style: AppText.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            caption,
            style: AppText.caption.copyWith(color: AppColors.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// Future<List<Map<String, dynamic>>> fetchStories() async {
//   final response = await http.get(Uri.parse('https://happywedz.com/api/blog-categories/all'));
// print(response);
//   if (response.statusCode == 200) {
//     final Map<String, dynamic> decodedJson = json.decode(response.body);
//     final List<dynamic> dataList = decodedJson['data'];
//     return dataList.cast<Map<String, dynamic>>().toList();
//   } else {
//     throw Exception('Failed to load stories');
//   }
//
// }
