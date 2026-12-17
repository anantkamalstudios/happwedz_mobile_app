import 'package:flutter/material.dart';

import '../core/core.dart';
import '../core/services/update_service.dart' show UpdateService;
import '../honeymoon/ui/honeymoon_home_page.dart';
import 'package:happy_wedz/guestlist/guestlist.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../InboxScreen.dart';
import '../RealWedding/share_ur_story.dart';
import '../Wishlist/Wishlistscreen.dart';

import '../authservice.dart';
import '../budget/budget.dart';
import '../einvite1/einvite.dart';
import '../ideas.dart';
import '../main.dart';
import '../movment_plus/bottom_nav_bar.dart';
import '../my_bookings/my_bookings.dart';
import '../packages.dart';
import '../planning.dart';
import '../shaadi_ai/ui/shaadi_ai_screen.dart';
import '../wedding_website/ui/my_wedding_websites_page.dart';
// Matrimonial is hidden from the app for now (menu item below is commented).
// import '../matrimonial/ui/matrimonial_landing_page.dart';
import '../info_pages/info_pages.dart';

class MoreOptionsScreen extends StatefulWidget {
  const MoreOptionsScreen({super.key});

  @override
  State<MoreOptionsScreen> createState() => _MoreOptionsScreenState();
}

class _MoreOptionsScreenState extends State<MoreOptionsScreen> {
  // AUDIT NOTE:
  // `isLoading` was never read or written — this screen is a static menu with
  // nothing to load. Kept intentionally and commented out as requested.
  // Do not remove without confirming with the project owner.
  // bool isLoading = true;


  /// Tiles that open the signed-in user's own data. A guest tapping one is
  /// asked to sign in first and then lands on the screen they picked.
  /// Everything else in this menu is public.
  static const Map<String, String> _protectedTiles = {
    'Shaadi AI': 'Sign in to chat with Shaadi AI, your wedding planning assistant.',
    'Budget': 'Sign in to plan and track your wedding budget.',
    'Wedding Website': 'Sign in to create and manage your wedding website.',
    'Guestlist': 'Sign in to build and manage your guest list.',
    'Wishlist': 'Sign in to see the vendors you have saved.',
    'Inbox': 'Sign in to see your conversations with vendors.',
    'My Bookings': 'Sign in to see your bookings.',
    'Real Wedding': 'Sign in to share your wedding story.',
  };

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the user signs in or out so the last tile always matches
    // the current state (Log out ⇄ Sign in).
    return AnimatedBuilder(
      animation: AuthSession.instance,
      builder: (context, _) => _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final signedIn = AuthSession.instance.isAuthenticated;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.headerGradient),
        child: SafeArea(
          child: Column(
            children: [
              // Top App Bar
               _buildAppBar(context),
              // Menu Items
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  child: ListView(
                    padding: const EdgeInsets.only(top: 30, bottom: 20),
                    children: [
                      // Previous order (Shaadi AI, Shop, Honeymoon, Budget, Moments+,
                      // E-Invites, Wedding Website, Guestlist, Ideas, Wishlist, Inbox,
                      // My Bookings) with repeated / mismatched icons:
                      // _buildMenuItem(
                      //   icon: Icons.auto_awesome,
                      //   title: 'Shaadi AI',
                      //   onTap: () => _handleMenuTap(context, 'Shaadi AI'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.shop_2,
                      //   title: 'Shop',
                      //   onTap: () => _handleMenuTap(context, 'Store'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.card_travel_rounded,
                      //   title: 'Honeymoon',
                      //   onTap: () => _handleMenuTap(context, 'Honeymoon'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.shopping_bag,
                      //   title: 'Budget',
                      //   onTap: () => _handleMenuTap(context, 'Budget'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.shopping_bag,
                      //   title: 'Moments+',
                      //   onTap: () => _handleMenuTap(context, 'Movment Plus'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.mail_outline,
                      //   title: 'E-Invites',
                      //   onTap: () => _handleMenuTap(context, 'E-Invites'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.language_rounded,
                      //   title: 'Wedding Website',
                      //   onTap: () => _handleMenuTap(context, 'Wedding Website'),
                      // ),
                      // Matrimonial: not offered in the app for now.
                      // _buildMenuItem(
                      //   icon: Icons.favorite_border,
                      //   title: 'Matrimonial',
                      //   onTap: () => _handleMenuTap(context, 'Matrimonial'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.person,
                      //   title: 'Guestlist',
                      //   onTap: () => _handleMenuTap(context, 'Guestlist')
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.info_outline,
                      //   title: 'Ideas',
                      //   onTap: () => _handleMenuTap(context, 'Ideas'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.favorite,
                      //   title: 'Wishlist',
                      //   onTap: () => _handleMenuTap(context, 'Wishlist'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.favorite,
                      //   title: 'Real Wedding',
                      //   onTap: () => _handleMenuTap(context, 'Real Wedding'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.inbox,
                      //   title: 'Inbox',
                      //   onTap: () => _handleMenuTap(context, 'Inbox'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.rate_review_outlined,
                      //   title: 'My Bookings',
                      //   onTap: () => _handleMenuTap(context, 'My Bookings'),
                      // ),
                      // Reordered (2026-12-14) to follow planning: account first, then
                      // planning tools, inspiration, and after-wedding extras. Each item
                      // now has its own icon (Budget and Moments+ shared a shopping bag).
                      // — My account —
                      _buildMenuItem(
                        icon: Icons.receipt_long_rounded,
                        title: 'My Bookings',
                        onTap: () => _handleMenuTap(context, 'My Bookings'),
                      ),
                      _buildMenuItem(
                        icon: Icons.favorite_rounded,
                        title: 'Wishlist',
                        onTap: () => _handleMenuTap(context, 'Wishlist'),
                      ),
                      // _buildMenuItem(
                      //   icon: Icons.chat_bubble_outline_rounded,
                      //   title: 'Inbox',
                      //   onTap: () => _handleMenuTap(context, 'Inbox'),
                      // ),
                      // 2026-12-17: shown as "Messages" (same as the screen title) with a
                      // filled two-bubble chat icon like the other rows. The tap key stays
                      // 'Inbox'.
                      _buildMenuItem(
                        icon: Icons.forum_rounded,
                        title: 'Messages',
                        onTap: () => _handleMenuTap(context, 'Inbox'),
                      ),
                      // Planning tools moved to the Planning tab (2026-12-14); hidden here
                      // so they are not listed twice.
                      // — Planning tools —
                      // _buildMenuItem(
                      //   icon: Icons.account_balance_wallet_outlined,
                      //   title: 'Budget',
                      //   onTap: () => _handleMenuTap(context, 'Budget'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.groups_rounded,
                      //   title: 'Guestlist',
                      //   onTap: () => _handleMenuTap(context, 'Guestlist'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.mail_outline,
                      //   title: 'E-Invites',
                      //   onTap: () => _handleMenuTap(context, 'E-Invites'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.language_rounded,
                      //   title: 'Wedding Website',
                      //   onTap: () => _handleMenuTap(context, 'Wedding Website'),
                      // ),
                      // — Inspiration —
                      _buildMenuItem(
                        icon: Icons.lightbulb_outline_rounded,
                        title: 'Ideas',
                        onTap: () => _handleMenuTap(context, 'Ideas'),
                      ),
                      _buildMenuItem(
                        icon: Icons.auto_awesome,
                        title: 'Shaadi AI',
                        onTap: () => _handleMenuTap(context, 'Shaadi AI'),
                      ),
                      // — After the wedding / extras —
                      _buildMenuItem(
                        icon: Icons.photo_library_outlined,
                        title: 'Moments+',
                        onTap: () => _handleMenuTap(context, 'Movment Plus'),
                      ),
                      _buildMenuItem(
                        icon: Icons.flight_takeoff_rounded,
                        title: 'Honeymoon',
                        onTap: () => _handleMenuTap(context, 'Honeymoon'),
                      ),
                      _buildMenuItem(
                        icon: Icons.shopping_bag_outlined,
                        title: 'Shop',
                        onTap: () => _handleMenuTap(context, 'Store'),
                      ),
                      // _buildMenuItem(
                      //   icon: Icons.rate_review_outlined,
                      //   title: 'Planning',
                      //   onTap: () => _handleMenuTap(context, 'Planning'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.rate_review_outlined,
                      //   title: 'Packages',
                      //   onTap: () => _handleMenuTap(context, 'Packages'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.rate_review_outlined,
                      //   title: 'Rate on Play Store',
                      //   onTap: () => _handleMenuTap(context, 'Rate on Play Store'),
                      // ),
                      // _buildMenuItem(
                      //   icon: Icons.help_outline,
                      //   title: 'Help & Support',
                      //   onTap: () => _handleMenuTap(context, 'Help & Support'),
                      // ),
                      // The website footer's company & legal links, in its
                      // order: About HappyWedz, Careers, Contact Us, Privacy
                      // Policy, Terms & Condition, Cancellation Policy.
                      for (final page in InfoPage.values)
                        _buildMenuItem(
                          icon: page.icon,
                          title: page.title,
                          onTap: () => page.open(context),
                        ),
                      _buildMenuItem(
                        icon: Icons.share,
                        title: 'Share App',
                        onTap: () => _handleMenuTap(context, 'Share App'),
                      ),


                      if (signedIn)
                        _buildMenuItem(
                          icon: Icons.logout,
                          title: 'Log out',
                          onTap: _handleLogout,
                          isLast: true,
                        )
                      else
                        _buildMenuItem(
                          icon: Icons.login_rounded,
                          title: 'Sign in / Sign up',
                          onTap: () => requireAuthentication(context),
                          isLast: true,
                        ),
                    ],
                  ),
                ),
              ),
              // floating AI button (unchanged)

            ],
          ),
        ),
      ),
    );
  }

  // Widget _buildAppBar(BuildContext context) {
  //   return Padding(
  //     padding: const EdgeInsets.symmetric(
  //       horizontal: AppSpacing.xl,
  //       vertical: AppSpacing.lg,
  //     ),
  //     child: Row(
  //       crossAxisAlignment: CrossAxisAlignment.center,
  //       mainAxisAlignment: MainAxisAlignment.center,
  //       children: [
  //         // GestureDetector(
  //         //   onTap: () => Navigator.pop(context),
  //         //   child: Container(
  //         //     padding: const EdgeInsets.all(8),
  //         //     decoration: BoxDecoration(
  //         //       color: Colors.white.withValues(alpha: 0.2),
  //         //       borderRadius: BorderRadius.circular(8),
  //         //     ),
  //         //     child: const Icon(
  //         //       Icons.arrow_back_ios,
  //         //       color: Colors.white,
  //         //       size: 18,
  //         //     ),
  //         //   ),
  //         // ),
  //         // const SizedBox(width: 15),
  //         // const Text(
  //         //   'Nashik',
  //         //   style: TextStyle(
  //         //     color: Colors.white,
  //         //     fontSize: 16,
  //         //     fontWeight: FontWeight.w500,
  //         //   ),
  //         // ),
  //         // const Spacer(),
  //         // Text(
  //         //   'More Options',
  //         //   style: AppText.pageTitle.copyWith(color: AppColors.textOnPrimary),
  //         // ),
  //         // Client report (2026-12-11): More had no way back to Home except
  //         // the bottom bar.
  //         const HomeIconButton(color: AppColors.textOnPrimary),
  //         Expanded(
  //           child: Text(
  //             'More Options',
  //             textAlign: TextAlign.center,
  //             maxLines: 1,
  //             overflow: TextOverflow.ellipsis,
  //             style: AppText.pageTitle.copyWith(color: AppColors.textOnPrimary),
  //           ),
  //         ),
  //         const SizedBox(width: 48),
  //       ],
  //     ),
  //   );
  // }

  // Same app bar as the Vendors tab: toolbar height, centred title, and no
  // Home icon (removed on request — the bottom bar's Home tab is right
  // there). A back button shows only if this screen is ever pushed.
  Widget _buildAppBar(BuildContext context) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    return SizedBox(
      height: kToolbarHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        child: Row(
          children: [
            if (canPop)
              const AppBackButton(color: AppColors.textOnPrimary)
            else
              const SizedBox(width: 48),
            Expanded(
              child: Text(
                'More Options',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.pageTitle.copyWith(
                  color: AppColors.textOnPrimary,
                ),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool isLast = false,
  }) {
    return AppCard(
      onTap: onTap,
      margin: EdgeInsets.only(bottom: isLast ? 0 : AppSpacing.md),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.lg,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            decoration: BoxDecoration(
              color: AppColors.hotPink.withValues(alpha: 0.10),
              borderRadius: AppRadii.rMd,
            ),
            child: Icon(icon, color: AppColors.hotPink, size: 21),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(title, style: AppText.bodyLg)),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textTertiary,
            size: 20,
          ),
        ],
      ),
    );
  }

  void _handleMenuTap(BuildContext context, String menuTitle) async {
    final reason = _protectedTiles[menuTitle];
    if (reason != null) {
      final signedIn = await requireAuthentication(context, reason: reason);
      if (!signedIn || !mounted) return; // cancelled → stay here as a guest
      context = this.context;
    }

    switch (menuTitle) {
      case 'Shaadi AI':
        Navigator.push(
          context,
          AnimatedPageRoute(
            page: const ShaadiAiScreen(),
            style: PageTransitionStyle.slideRight,
          ),
        );
        break;
    case 'Store':
          // The store is a separate app on its own domain, not a route in
        // this one — same reasoning as the ShaadiAI product-card links.
          final storeUri = Uri.parse('https://store.happywedz.com/');
       try {
             if (!await launchUrl(storeUri, mode: LaunchMode.externalApplication)) {
             debugPrint('Could not open the store: launchUrl returned false');
              }
         } catch (e) {
          debugPrint('Could not open the store: $e');
         }
       break;
    case 'Honeymoon':
        Navigator.push(
          context,
          AnimatedPageRoute(
            page: const HoneymoonHomePage(),
            style: PageTransitionStyle.slideRight,
          ),
        );
        break;
      case 'Movment Plus':
        Navigator.push(context, MaterialPageRoute(builder: (_) => CustomBottomBar()));
        break;
      case 'E-Invites':
        Navigator.push(context, MaterialPageRoute(builder: (_) => EInvitationScreen()));
        break;
      case 'Wedding Website':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const MyWeddingWebsitesPage()));
        break;
      // case 'Matrimonial':
      //   Navigator.push(context, MaterialPageRoute(builder: (_) => const MatrimonialLandingPage()));
      //   break;
        case 'Budget':
        Navigator.push(context, MaterialPageRoute(builder: (_) => BudgetPage()));
        break;
        case 'Ideas':
        Navigator.push(context, MaterialPageRoute(builder: (_) => Ideas()));
        break;
        case 'My Bookings':
          Navigator.push(context, MaterialPageRoute(builder: (_) => MyBookingsScreen()));
        break;
        case 'Packages':
        Navigator.push(context, MaterialPageRoute(builder: (_) => PackagesScreen()));
        break;
      case 'Inbox':
        Navigator.push(context, MaterialPageRoute(builder: (_) => Inboxscreen()));
        break;
      case 'Guestlist':
        Navigator.push(context, MaterialPageRoute(builder: (_) => GuestListDashboard()));
        break;

      case 'Planning':
        Navigator.push(context, MaterialPageRoute(builder: (_) => WeddingPlanningScreen()));
        break;
      case 'Wishlist':
        Navigator.push(context, MaterialPageRoute(builder: (_) => FavouritesPage()));
      break;
      // case 'Write a Review':
      //   Navigator.push(
      //     context,
      //     MaterialPageRoute(builder: (_) => RecommendVendorScreen(vendorId: 75077.toString())),
      //   );
      //   break;



      case 'Real Wedding':
        // Sign-in is handled above through [_protectedTiles].
        Navigator.push(
          this.context,
          MaterialPageRoute(builder: (_) => ShareWeddingStory()),
        );
        break;

      case 'Share App':
        _shareApp();
        break;


      case 'Rate on Play Store':
        final rate = await ConfirmPopup.show(
          context,
          title: 'Rate HappyWedz',
          message: 'Would you like to rate this app on the Play Store?',
          confirmLabel: 'Rate Now',
          icon: Icons.star_rounded,
        );
        if (rate) _openPlayStore();
        break;



    // case 'Matrimony':
      //   Navigator.push(context, MaterialPageRoute(builder: (_) => MatrimonyScreen()));
      //   break;
      // // Add more cases...
    }
  }

  /// AUDIT FIX: both actions below shipped with the template placeholder
  /// `com.yourcompany.yourapp`, so "Share App" sent friends a Play Store link
  /// to a listing that does not exist and "Rate on Play Store" opened the same
  /// dead page. This is the real application id — it matches
  /// `applicationId = "com.happy.happy_wedz"` in android/app/build.gradle.kts.
  static const String _packageName = 'com.happy.happy_wedz';

  static Uri get _playStoreUri => Uri.parse(
        'https://play.google.com/store/apps/details?id=$_packageName',
      );

  Future<void> _openPlayStore() async {
    // Prefer the Play Store app, fall back to the web listing — the same
    // pattern the sign-in screen uses for the vendor app.
    final market = Uri.parse('market://details?id=$_packageName');
    try {
      if (await canLaunchUrl(market) &&
          await launchUrl(market, mode: LaunchMode.externalApplication)) {
        return;
      }
      if (await launchUrl(_playStoreUri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (e) {
      debugPrint('Could not open the Play Store listing: $e');
    }
    if (mounted) AppSnackbar.error(context, 'Could not open the Play Store.');
  }

  /// Store link for the platform the app runs on: App Store on iPhone/iPad,
  /// Play Store everywhere else.
  static String get shareAppUrl => UpdateService.shareUrl(_packageName);

  void _shareApp() {
    // AUDIT FIX (deprecation): `Share.share` is deprecated in share_plus 12.
    SharePlus.instance.share(
      ShareParams(
        // text: "Hey! Check out this amazing app: $_playStoreUri",
        // Was Play Store only, so iPhone users shared an Android link.
        text: "Hey! Check out this amazing app: $shareAppUrl",
        subject: "HappyWedz App",
      ),
    );
  }

  // AUDIT FIX (async context): this took a `BuildContext` parameter that
  // shadowed `State.context`, so the `mounted` check below could not be tied to
  // it and the awaits were crossed with an unverified context. Using the
  // State's own context makes each `mounted` guard meaningful.
  Future<void> _handleLogout() async {
    final confirmed = await ConfirmPopup.show(
      context,
      title: 'Log out?',
      message:
          'You can keep browsing as a guest. Sign in again any time to access '
          'your bookings and saved plans.',
      confirmLabel: 'Log out',
      icon: Icons.logout_rounded,
      danger: true,
    );
    if (!confirmed || !mounted) return;

    // Clears the stored session and the Google/Firebase providers, then
    // unwinds the stack so AuthGate can show the login screen.
    await signOutToLogin(context);

    if (!mounted) return;
    AppSnackbar.success(context, 'You have been logged out.');
  }
}