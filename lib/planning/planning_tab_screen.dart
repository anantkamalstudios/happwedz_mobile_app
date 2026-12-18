import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' show DateFormat;
import 'package:shared_preferences/shared_preferences.dart';

import '../WedChecklist/ChecklistScreen.dart';
import '../authservice.dart';
import '../budget/budget.dart';
import '../core/config/api_config.dart';
import '../core/core.dart';
import '../einvite1/einvite.dart';
import '../guestlist/guestlist.dart';
import '../main.dart' show requireAuthentication;
import '../notifications/push_service.dart';
import '../wedding_website/ui/my_wedding_websites_page.dart';

/// The "Planning" bottom-bar tab (2026-12-14): one place for the tools a
/// couple returns to while planning — Checklist, Budget, Guestlist,
/// E-Invites and Wedding Website. Each tile opens the existing screen; the
/// ones that need an account ask to sign in first with the same messages
/// the More tab used, and a guest who cancels stays here.
///
/// The top card shows the wedding countdown (profile `wedding_date`) and the
/// checklist progress (same endpoint and status rules as the Home summary).
///
/// The older `lib/planning.dart` (WeddingPlanningScreen, hard-coded
/// "Nashik") is a separate legacy page and is not used here.
class PlanningTabScreen extends StatefulWidget {
  const PlanningTabScreen({super.key});

  static final List<PlanningTool> tools = [
    PlanningTool(
      key: 'checklist',
      icon: Icons.checklist_rounded,
      title: 'Checklist',
      subtitle: 'Month-by-month wedding to-dos',
      accent: AppColors.hotPink, // was primary; matches More icons
      signInReason: 'Sign in to build your wedding checklist.',
      builder: (_) => const WeddingTimelinePage(),
    ),
    PlanningTool(
      key: 'budget',
      icon: Icons.account_balance_wallet_outlined,
      title: 'Budget',
      subtitle: 'Plan and track every expense',
      // accent: const Color(0xFF16A34A), // pink like More, 2026-12-14
      signInReason: 'Sign in to plan and track your wedding budget.',
      builder: (_) => BudgetPage(),
    ),
    PlanningTool(
      key: 'guestlist',
      icon: Icons.groups_rounded,
      title: 'Guestlist',
      subtitle: 'Guests, RSVPs and ceremonies',
      // accent: const Color(0xFF7C3AED), // pink like More, 2026-12-14
      signInReason: 'Sign in to build and manage your guest list.',
      builder: (_) => GuestListDashboard(),
    ),
    PlanningTool(
      key: 'einvites',
      icon: Icons.mail_outline,
      title: 'E-Invites',
      subtitle: 'Design and share your invitation',
      // accent: const Color(0xFFF97316), // pink like More, 2026-12-14
      builder: (_) => EInvitationScreen(),
    ),
    PlanningTool(
      key: 'website',
      icon: Icons.language_rounded,
      title: 'Wedding Website',
      subtitle: 'Your story, events and RSVP page',
      // accent: const Color(0xFF2563EB), // pink like More, 2026-12-14
      signInReason: 'Sign in to create and manage your wedding website.',
      builder: (_) => const MyWeddingWebsitesPage(),
    ),
  ];

  @override
  State<PlanningTabScreen> createState() => _PlanningTabScreenState();
}

class _PlanningTabScreenState extends State<PlanningTabScreen> {
  bool _signedIn = false;
  String _firstName = '';
  DateTime? _weddingDate;
  int _done = 0;
  int _total = 0;
  bool _loadingProgress = false;

  @override
  void initState() {
    super.initState();
    AuthSession.instance.addListener(_onAuthChanged);
    _load();
    // Planning is a useful moment to ask for notifications (RSVPs, album).
    PushService.instance.askPermission();
  }

  @override
  void dispose() {
    AuthSession.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() => _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final signedIn = AuthSession.instance.isAuthenticated;
    final name = (prefs.getString('user_name') ?? '').trim();
    final date = DateTime.tryParse(prefs.getString('wedding_date') ?? '');
    if (!mounted) return;
    setState(() {
      _signedIn = signedIn;
      _firstName = name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
      _weddingDate = date;
      if (!signedIn) {
        _done = 0;
        _total = 0;
      }
    });
    if (signedIn) await _loadProgress(prefs);
  }

  /// Checklist progress, as the Home summary computes it.
  Future<void> _loadProgress(SharedPreferences prefs) async {
    final token = prefs.getString('auth_token') ?? '';
    final userId = prefs.getInt('user_id');
    if (userId == null || token.isEmpty) return;
    setState(() => _loadingProgress = true);
    try {
      final res = await http.get(
        Uri.parse(
          '${ApiConfig.apiBase}/new-checklist/newChecklist/user/$userId',
        ),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return;
      final body = json.decode(res.body);
      final list = body is Map && body['data'] is List
          ? body['data'] as List
          : const [];
      var done = 0;
      for (final item in list) {
        if (item is Map &&
            normalizeChecklistStatus(item['status']?.toString()) ==
                'completed') {
          done++;
        }
      }
      if (!mounted) return;
      setState(() {
        _done = done;
        _total = list.length;
      });
    } catch (e) {
      debugPrint('Planning: checklist progress failed: $e');
    } finally {
      if (mounted) setState(() => _loadingProgress = false);
    }
  }

  Future<void> _open(PlanningTool tool) async {
    final reason = tool.signInReason;
    if (reason != null) {
      final signedIn = await requireAuthentication(context, reason: reason);
      if (!signedIn || !mounted) return; // guest cancelled
    }
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: tool.builder));
    // Tasks, date or sign-in may have changed inside the tool.
    if (mounted) _load();
  }

  Future<void> _signIn() async {
    await requireAuthentication(
      context,
      reason: 'Sign in to start planning your wedding.',
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final tools = PlanningTabScreen.tools;
    final checklist = tools.first;
    final rest = tools.skip(1).toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.lightStatusBar,
      // Same full-page fade and app bar as the More and Vendors tabs.
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: AppColors.headerGradient),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildAppBar(context),
                Expanded(child: _buildBody(checklist, rest)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(PlanningTool checklist, List<PlanningTool> rest) {
    return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _buildGreeting(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                ),
                child: _signedIn ? _buildProgressCard() : _buildGuestCard(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xl,
                  AppSpacing.lg,
                  AppSpacing.xxxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Your planning tools', style: AppText.sectionTitle),
                    const SizedBox(height: 2),
                    Text(
                      'Everything for the big day, in one place',
                      style: AppText.bodySm,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _FeaturedToolCard(
                      tool: checklist,
                      locked: !_signedIn,
                      progressLabel: _signedIn && _total > 0
                          ? '$_done/$_total done'
                          : null,
                      onTap: () => _open(checklist),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    for (var i = 0; i < rest.length; i += 2) ...[
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _ToolTile(
                                tool: rest[i],
                                locked: !_signedIn && rest[i].signInReason != null,
                                onTap: () => _open(rest[i]),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: i + 1 < rest.length
                                  ? _ToolTile(
                                      tool: rest[i + 1],
                                      locked: !_signedIn &&
                                          rest[i + 1].signInReason != null,
                                      onTap: () => _open(rest[i + 1]),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                ),
              ),
            ],
          ),
    );
  }

  // ---------------------------------------------------------------- header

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
                'Planning',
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

  Widget _buildGreeting() {
    final greeting = _signedIn && _firstName.isNotEmpty
        ? 'Hi $_firstName 👋'
        : 'Plan your dream wedding';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            greeting,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.sectionTitle.copyWith(
              color: Colors.white,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _signedIn
                ? "Here's where your wedding plans stand."
                : 'Tasks, budget, guests and invites — sorted.',
            style: AppText.bodySm.copyWith(
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
  }

  // Old header (deep pink block with bubbles), replaced on 2026-12-14 by
  // the More/Vendors full-page fade so the tabs match:
  // Widget _buildHeader(BuildContext context) {
  //   final canPop = ModalRoute.of(context)?.canPop ?? false;
  //   final greeting = _signedIn && _firstName.isNotEmpty
  //       ? 'Hi $_firstName 👋'
  //       : 'Plan your dream wedding';
  //
  //   return Stack(
  //     children: [
  //       // Pink block behind everything except the lower part of the card,
  //       // so the card sits half on the pink and half on the page.
  //       Positioned(
  //         top: 0,
  //         left: 0,
  //         right: 0,
  //         bottom: 56,
  //         child: Container(
  //           decoration: const BoxDecoration(
  //             gradient: LinearGradient(
  //               begin: Alignment.topLeft,
  //               end: Alignment.bottomRight,
  //               colors: [AppColors.hotPink, AppColors.deepPink],
  //             ),
  //             borderRadius: BorderRadius.vertical(
  //               bottom: Radius.circular(28),
  //             ),
  //           ),
  //         ),
  //       ),
  //       // Soft decorative circles on the pink.
  //       Positioned(
  //         top: -40,
  //         right: -30,
  //         child: _bubble(140, 0.12),
  //       ),
  //       Positioned(
  //         top: 70,
  //         left: -36,
  //         child: _bubble(90, 0.08),
  //       ),
  //       SafeArea(
  //         bottom: false,
  //         child: Column(
  //           crossAxisAlignment: CrossAxisAlignment.stretch,
  //           children: [
  //             // Same app bar as the Vendors and More tabs.
  //             SizedBox(
  //               height: kToolbarHeight,
  //               child: Padding(
  //                 padding: const EdgeInsets.symmetric(
  //                   horizontal: AppSpacing.sm,
  //                 ),
  //                 child: Row(
  //                   children: [
  //                     if (canPop)
  //                       const AppBackButton(color: AppColors.textOnPrimary)
  //                     else
  //                       const SizedBox(width: 48),
  //                     Expanded(
  //                       child: Text(
  //                         'Planning',
  //                         textAlign: TextAlign.center,
  //                         maxLines: 1,
  //                         overflow: TextOverflow.ellipsis,
  //                         style: AppText.pageTitle.copyWith(
  //                           color: AppColors.textOnPrimary,
  //                         ),
  //                       ),
  //                     ),
  //                     const SizedBox(width: 48),
  //                   ],
  //                 ),
  //               ),
  //             ),
  //             Padding(
  //               padding: const EdgeInsets.fromLTRB(
  //                 AppSpacing.xl,
  //                 AppSpacing.xs,
  //                 AppSpacing.xl,
  //                 AppSpacing.lg,
  //               ),
  //               child: Column(
  //                 crossAxisAlignment: CrossAxisAlignment.start,
  //                 children: [
  //                   Text(
  //                     greeting,
  //                     maxLines: 1,
  //                     overflow: TextOverflow.ellipsis,
  //                     style: AppText.sectionTitle.copyWith(
  //                       color: Colors.white,
  //                       fontSize: 22,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 4),
  //                   Text(
  //                     _signedIn
  //                         ? "Here's where your wedding plans stand."
  //                         : 'Tasks, budget, guests and invites — sorted.',
  //                     style: AppText.bodySm.copyWith(
  //                       color: Colors.white.withValues(alpha: 0.9),
  //                     ),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //             Padding(
  //               padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
  //               child: _signedIn ? _buildProgressCard() : _buildGuestCard(),
  //             ),
  //           ],
  //         ),
  //       ),
  //     ],
  //   );
  // }
  //
  // Widget _bubble(double size, double alpha) => IgnorePointer(
  //       child: Container(
  //         width: size,
  //         height: size,
  //         decoration: BoxDecoration(
  //           shape: BoxShape.circle,
  //           color: Colors.white.withValues(alpha: alpha),
  //         ),
  //       ),
  //     );

  BoxDecoration get _heroDecoration => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      );

  /// Countdown text for the hero card: big value + small label.
  (String, String) get _countdown {
    final date = _weddingDate;
    if (date == null) return ('—', 'Add your wedding date in Profile');
    final today = DateUtils.dateOnly(DateTime.now());
    final days = DateUtils.dateOnly(date).difference(today).inDays;
    if (days > 0) return ('$days', days == 1 ? 'day to go' : 'days to go');
    if (days == 0) return ('Today!', "It's your wedding day");
    // return (DateFormat('d MMM yyyy').format(date), 'Your wedding day');
    // A past date is usually stale profile data, so ask for the new one.
    return (
      'Date passed',
      '${DateFormat('d MMM yyyy').format(date)} · update it in Profile',
    );
  }

  Widget _buildProgressCard() {
    final (value, label) = _countdown;
    final ratio = _total == 0 ? 0.0 : _done / _total;
    final percent = (ratio * 100).round();

    return Container(
      key: const ValueKey('planning.hero'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: _heroDecoration,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.favorite_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'WEDDING COUNTDOWN',
                      style: AppText.caption.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: AppText.display.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: 30,
                    ),
                  ),
                ),
                Text(label, style: AppText.bodySm),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          // Checklist progress ring.
          SizedBox(
            width: 78,
            height: 78,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: _loadingProgress && _total == 0 ? null : ratio,
                    strokeWidth: 7,
                    strokeCap: StrokeCap.round,
                    backgroundColor: AppColors.pinkSurface,
                    color: AppColors.primary,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$percent%',
                        style: AppText.cardTitle.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      'tasks',
                      style: AppText.caption.copyWith(fontSize: 10),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuestCard() {
    return Container(
      key: const ValueKey('planning.hero'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: _heroDecoration,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.pinkSurface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.event_available_rounded,
              color: AppColors.primary,
              size: 28,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Start planning together', style: AppText.cardTitle),
                const SizedBox(height: 2),
                Text(
                  'Sign in to save your tasks, budget and guests.',
                  style: AppText.bodySm,
                ),
                const SizedBox(height: AppSpacing.sm),
                Pressable(
                  onTap: _signIn,
                  child: Container(
                    key: const ValueKey('planning.signIn'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradientH,
                      borderRadius: AppRadii.rPill,
                    ),
                    child: Text(
                      'Sign in to start',
                      style: AppText.buttonSm.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One tool on the Planning tab.
class PlanningTool {
  const PlanningTool({
    required this.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.builder,
    this.accent = AppColors.hotPink, // was primary; matches More icons
    this.signInReason,
  });

  final String key;
  final IconData icon;
  final String title;
  final String subtitle;
  final WidgetBuilder builder;

  /// The tool's own colour for its icon badge.
  final Color accent;

  /// Shown on the sign-in screen when a guest opens the tool; null when the
  /// tool works without an account.
  final String? signInReason;
}

/// The wide Checklist card at the top of the tools.
class _FeaturedToolCard extends StatelessWidget {
  const _FeaturedToolCard({
    required this.tool,
    required this.locked,
    required this.onTap,
    this.progressLabel,
  });

  final PlanningTool tool;
  final bool locked;
  final String? progressLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      key: ValueKey('planning.${tool.key}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFE3EF), Colors.white],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.14)),
          boxShadow: AppColors.shadowSm,
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Icon(tool.icon, color: Colors.white, size: 28),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          tool.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.cardTitle.copyWith(fontSize: 17),
                        ),
                      ),
                      if (progressLabel != null) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: AppRadii.rPill,
                          ),
                          child: Text(
                            progressLabel!,
                            style: AppText.caption.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(tool.subtitle, style: AppText.bodySm),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _ArrowOrLock(locked: locked, color: tool.accent),
          ],
        ),
      ),
    );
  }
}

/// A half-width tool tile.
class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.tool,
    required this.locked,
    required this.onTap,
  });

  final PlanningTool tool;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      key: ValueKey('planning.${tool.key}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.divider),
          boxShadow: AppColors.shadowSm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: tool.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(tool.icon, color: tool.accent, size: 24),
                ),
                const Spacer(),
                _ArrowOrLock(locked: locked, color: tool.accent),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              tool.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.cardTitle,
            ),
            const SizedBox(height: 2),
            Text(
              tool.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption,
            ),
          ],
        ),
      ),
    );
  }
}

/// Small round badge: an arrow, or a lock when a guest must sign in first.
class _ArrowOrLock extends StatelessWidget {
  const _ArrowOrLock({required this.locked, required this.color});

  final bool locked;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        shape: BoxShape.circle,
      ),
      child: Icon(
        locked ? Icons.lock_outline_rounded : Icons.arrow_forward_rounded,
        size: 15,
        color: color,
      ),
    );
  }
}

// First version of the tile (plain list row), replaced by the card layout
// above on 2026-12-14:
// class _PlanningTile extends StatelessWidget {
//   const _PlanningTile({required this.tool, required this.onTap});
//
//   final PlanningTool tool;
//   final VoidCallback onTap;
//
//   @override
//   Widget build(BuildContext context) {
//     return AppCard(
//       key: ValueKey('planning.${tool.key}'),
//       onTap: onTap,
//       margin: const EdgeInsets.only(bottom: AppSpacing.md),
//       padding: const EdgeInsets.symmetric(
//         horizontal: AppSpacing.xl,
//         vertical: AppSpacing.lg,
//       ),
//       child: Row(
//         children: [
//           Container(
//             padding: const EdgeInsets.all(AppSpacing.sm + 2),
//             decoration: BoxDecoration(
//               color: AppColors.hotPink.withValues(alpha: 0.10),
//               borderRadius: AppRadii.rMd,
//             ),
//             child: Icon(tool.icon, color: AppColors.hotPink, size: 21),
//           ),
//           const SizedBox(width: AppSpacing.md),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Text(tool.title, style: AppText.bodyLg),
//                 const SizedBox(height: 2),
//                 Text(
//                   tool.subtitle,
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: AppText.caption,
//                 ),
//               ],
//             ),
//           ),
//           const Icon(
//             Icons.chevron_right_rounded,
//             color: AppColors.textTertiary,
//             size: 20,
//           ),
//         ],
//       ),
//     );
//   }
// }
