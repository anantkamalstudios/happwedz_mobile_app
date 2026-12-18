/// Guest photos (Moments+) — ports the couple's side of
/// `src/components/pages/album/WeddingAlbumDashboard.jsx`, reached on the
/// web from the "Guest photos" button on each card of My Wedding Websites
/// (`/my-wedding-websites/:websiteId/guest-photos`).
///
/// One screen: the space meter and space packs to buy, the QR code guests
/// scan (it opens the website's `/album/:token` page — the guest side stays
/// on the website), the album settings, the photographer's bulk-upload code,
/// and the queue of photos waiting for approval.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/core.dart';
import '../../honeymoon/models/booking_models.dart' show PaymentOrder;
import '../../honeymoon/payment/razorpay_checkout.dart';
import '../data/wedding_album_api.dart';
import '../models/wedding_album_models.dart';
import 'album_qr_export.dart';

class WeddingAlbumDashboardPage extends StatefulWidget {
  const WeddingAlbumDashboardPage({
    super.key,
    required this.websiteId,
    this.websiteName = '',
    this.api,
  });

  final String websiteId;

  /// "Riya & Arjun" — shown under the title; optional.
  final String websiteName;

  /// Injected by tests; the screen makes its own otherwise.
  final WeddingAlbumApi? api;

  @override
  State<WeddingAlbumDashboardPage> createState() => _WeddingAlbumDashboardPageState();
}

class _WeddingAlbumDashboardPageState extends State<WeddingAlbumDashboardPage>
    with WidgetsBindingObserver {
  /// The web polls every 15 s so photos arriving during the reception show
  /// up without a reload.
  static const Duration _pollEvery = Duration(seconds: 15);

  late final WeddingAlbumApi _api = widget.api ?? WeddingAlbumApi();

  WeddingAlbum? _album;
  bool _loading = true;
  String _loadError = '';

  /// Which control is saving: `isOpen`, `showOnWebsite`, `allowDownload`,
  /// `moderationMode`, `link` or `code` — same keys as the web.
  String _saving = '';

  /// The photographer code, once issued or revealed.
  String _freshCode = '';

  AlbumMediaStatus _queueStatus = AlbumMediaStatus.pending;
  List<AlbumMedia> _media = const [];
  int _pendingCount = 0;
  int _approvedCount = 0;
  bool _mediaLoading = true;
  final Set<String> _busyIds = <String>{};

  List<AlbumSpacePack> _packs = const [];
  String _buyingPack = '';
  String _spaceNotice = '';

  Timer? _poll;
  bool _appActive = true;
  bool _pollInFlight = false;

  /// Bumped by every load and every change. The 15 s refresh drops its
  /// answer when this moved while it was in flight, so an older read can't
  /// overwrite a newer one (e.g. put back a QR code that was just replaced).
  int _epoch = 0;

  /// A payment verify still in flight; the HTTP client is not closed under
  /// it when the screen goes away (review fix, 2026-12-11).
  Future<void>? _pendingVerify;

  String get _id => widget.websiteId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAlbum();
    _loadMedia();
    _loadPacks();
    _poll = Timer.periodic(_pollEvery, (_) => _tick());
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    // _api.dispose();
    // Only the client this screen made, and not under a payment verify.
    if (widget.api == null) {
      final pending = _pendingVerify;
      if (pending == null) {
        _api.dispose();
      } else {
        pending.whenComplete(_api.dispose);
      }
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The web skips polling for a background tab; same for a backgrounded app.
    _appActive = state == AppLifecycleState.resumed;
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  Future<void> _loadAlbum() async {
    _epoch++;
    setState(() => _loadError = '');
    try {
      final album = await _api.fetchAlbum(_id);
      if (!mounted) return;
      setState(() => _album = album);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// [quiet] keeps the current grid on screen while it reloads (after an
  /// approve/remove), so the couple doesn't lose their place in the list.
  Future<void> _loadMedia({bool quiet = false}) async {
    _epoch++;
    final status = _queueStatus;
    // setState(() => _mediaLoading = true);
    if (!quiet || _media.isEmpty) setState(() => _mediaLoading = true);
    try {
      final page = await _api.fetchMedia(_id, status: status);
      if (!mounted || status != _queueStatus) return;
      _applyMedia(page);
    } catch (e) {
      if (!mounted || status != _queueStatus) return;
      setState(() {
        _media = const [];
        _loadError = '$e';
      });
    } finally {
      if (mounted && status == _queueStatus) setState(() => _mediaLoading = false);
    }
  }

  void _applyMedia(AlbumMediaPage page) {
    setState(() {
      _media = page.media;
      _pendingCount = page.pendingCount;
      _approvedCount = page.approvedCount;
    });
  }

  Future<void> _loadPacks() async {
    try {
      final packs = await _api.fetchSpacePacks(_id);
      if (mounted) setState(() => _packs = packs);
    } catch (_) {
      // The album works without them; only the buy buttons go missing.
      if (mounted) setState(() => _packs = const []);
    }
  }

  /// Quiet refresh: no spinner, and a failed poll changes nothing on screen.
  Future<void> _tick() async {
    if (!mounted || !_appActive || _pollInFlight || _album == null) return;
    // Not while a change is being saved; its own reload follows.
    if (_saving.isNotEmpty || _busyIds.isNotEmpty || _buyingPack.isNotEmpty) return;
    // Not while another screen (e.g. Razorpay checkout) is on top.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _pollInFlight = true;
    final status = _queueStatus;
    final epoch = _epoch;
    try {
      final results = await Future.wait([
        _api.fetchMedia(_id, status: status),
        _api.fetchAlbum(_id),
      ]);
      if (!mounted || epoch != _epoch) return;
      if (status == _queueStatus && !_mediaLoading) {
        _applyMedia(results[0] as AlbumMediaPage);
      }
      // The space meter moves as photos land.
      setState(() => _album = results[1] as WeddingAlbum);
    } catch (_) {
      // The next one will do.
    } finally {
      _pollInFlight = false;
    }
  }

  Future<void> _refreshAll() => Future.wait([_loadAlbum(), _loadMedia(), _loadPacks()]);

  // ---------------------------------------------------------------------------
  // Space packs — Razorpay, following buyPack() in the web dashboard
  // ---------------------------------------------------------------------------

  Future<void> _buyPack(AlbumSpacePack pack) async {
    _epoch++;
    setState(() {
      _spaceNotice = '';
      _buyingPack = pack.key;
    });
    try {
      final checkout = await _api.checkoutSpacePack(_id, pack);
      if (!mounted) return;
      final title = checkout.name.isEmpty ? 'HappyWedz' : checkout.name;
      final outcome = await RazorpayCheckout.open(
        context,
        order: PaymentOrder(
          orderId: checkout.orderId,
          keyId: checkout.keyId,
          amountInPaise: checkout.amount,
          currency: checkout.currency,
          description: checkout.description,
        ),
        title: title,
        description: checkout.description,
        prefill: (
          name: checkout.prefillName,
          email: checkout.prefillEmail,
          contact: checkout.prefillContact,
        ),
        // The web leaves Razorpay's own retry on.
        allowRetry: true,
      );
      // The verify must run even if the screen was closed meanwhile: money
      // may already have been taken.
      // if (!mounted) return;
      if (outcome is! RazorpaySuccess && !mounted) return;

      switch (outcome) {
        case RazorpaySuccess(:final result):
          String message;
          try {
            final verify = _api.verifySpacePayment(
              _id,
              orderId: result.orderId,
              paymentId: result.paymentId,
              signature: result.signature,
            );
            _pendingVerify = verify.then((_) {}, onError: (_) {});
            message = await verify;
          } catch (e) {
            // Razorpay's webhook still confirms a real payment.
            throw WeddingAlbumApiException(
              '$e If money was taken, the space will be added shortly.',
            );
          }
          if (!mounted) return;
          setState(() {
            _spaceNotice = message.isNotEmpty
                ? message
                : '${formatAlbumGb(pack.storageGb)} GB added to your album.';
          });
          await _loadAlbum();
        case RazorpayFailure(:final message):
          setState(() => _spaceNotice = message);
        case RazorpayDismissed():
          break;
      }
    } catch (e) {
      if (mounted) setState(() => _spaceNotice = '$e');
    } finally {
      if (mounted) setState(() => _buyingPack = '');
    }
  }

  // ---------------------------------------------------------------------------
  // Settings, link, photographer code
  // ---------------------------------------------------------------------------

  Future<void> _patchSettings(Map<String, dynamic> patch, String label) async {
    // One change at a time: overlapping saves could land out of order and
    // leave a switch showing what the server no longer has.
    if (_saving.isNotEmpty) return;
    _epoch++;
    setState(() => _saving = label);
    try {
      final album = await _api.updateSettings(_id, patch);
      if (!mounted) return;
      if (album != null) {
        setState(() => _album = album);
      } else {
        await _loadAlbum();
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = '');
    }
  }

  Future<void> _createLink({required bool replace}) async {
    if (replace) {
      final confirmed = await ConfirmPopup.show(
        context,
        title: 'Make a new QR code?',
        message: 'Anything already printed with the old code will stop working. '
            'Photos already uploaded are kept.',
        confirmLabel: 'Make new',
        icon: Icons.qr_code_2_rounded,
        danger: true,
      );
      if (!confirmed || !mounted) return;
    }
    _epoch++;
    setState(() => _saving = 'link');
    try {
      await _api.createLink(_id, replace: replace);
      await _loadAlbum();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = '');
    }
  }

  Future<void> _issueCode() async {
    if (_album?.photographerCodeSet == true) {
      final confirmed = await ConfirmPopup.show(
        context,
        title: 'Issue a new code?',
        message: 'The code you gave your photographer will stop working straight away.',
        confirmLabel: 'Issue new',
        icon: Icons.key_rounded,
      );
      if (!confirmed || !mounted) return;
    }
    _epoch++;
    setState(() => _saving = 'code');
    try {
      final code = await _api.issuePhotographerCode(_id);
      if (!mounted) return;
      setState(() => _freshCode = code);
      await _loadAlbum();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = '');
    }
  }

  Future<void> _revealCode() async {
    setState(() => _saving = 'code');
    try {
      final code = await _api.revealPhotographerCode(_id);
      if (mounted) setState(() => _freshCode = code);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = '');
    }
  }

  Future<void> _clearCode() async {
    _epoch++;
    setState(() => _saving = 'code');
    try {
      await _api.clearPhotographerCode(_id);
      if (!mounted) return;
      setState(() => _freshCode = '');
      await _loadAlbum();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = '');
    }
  }

  // ---------------------------------------------------------------------------
  // Moderation
  // ---------------------------------------------------------------------------

  Future<void> _moderate(List<AlbumMedia> items, {required bool approve}) async {
    if (items.isEmpty) return;
    if (!approve) {
      final confirmed = await ConfirmPopup.show(
        context,
        title: items.length == 1 ? 'Remove this photo?' : 'Remove ${items.length} photos?',
        message: 'The file is deleted, so you are not charged for the space it was '
            'using. This cannot be undone.',
        confirmLabel: 'Remove',
        icon: Icons.delete_outline_rounded,
        danger: true,
      );
      if (!confirmed || !mounted) return;
    }
    final keys = items.map((m) => m.key).toList();
    _epoch++;
    setState(() => _busyIds.addAll(keys));
    try {
      final message = await _api.moderateMedia(_id, items: items, approve: approve);
      // Space moves when a photo is removed, so the meter is re-read too.
      // await Future.wait([_loadMedia(), _loadAlbum()]);
      await Future.wait([_loadMedia(quiet: true), _loadAlbum()]);
      if (mounted && message.isNotEmpty) AppSnackbar.success(context, message);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, '$e');
    } finally {
      if (mounted) setState(() => _busyIds.removeAll(keys));
    }
  }

  void _switchTab(AlbumMediaStatus status) {
    if (status == _queueStatus) return;
    setState(() => _queueStatus = status);
    _loadMedia();
  }

  // ---------------------------------------------------------------------------
  // QR actions
  // ---------------------------------------------------------------------------

  Future<void> _copy(String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) AppSnackbar.success(context, done);
  }

  Future<void> _shareQr(String url) async {
    try {
      await shareAlbumQr(url);
    } catch (e) {
      debugPrint('[WeddingAlbum] share QR failed: $e');
      if (mounted) AppSnackbar.error(context, 'The QR code could not be shared. Please try again.');
    }
  }

  Future<void> _printQr(String url) async {
    try {
      await printAlbumQr(url);
    } catch (e) {
      debugPrint('[WeddingAlbum] print QR failed: $e');
      if (mounted) AppSnackbar.error(context, 'The QR code could not be printed. Please try again.');
    }
  }

  void _viewPhoto(AlbumMedia item) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: NetworkImageWidget(url: item.url, fit: BoxFit.contain),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final album = _album;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const AppTopBar(title: 'Guest Photos'),
      body: _loading
          ? const AppLoader()
          : album == null
              // No album means the load itself failed — a website that is
              // not this couple's, a 401, or no connection. Say so rather
              // than drawing a dashboard of empty switches.
              ? ErrorState(
                  title: 'We could not open this album',
                  message: _loadError.isEmpty ? 'Please try again in a moment.' : _loadError,
                  onRetry: () {
                    setState(() => _loading = true);
                    _refreshAll();
                  },
                )
              : RefreshIndicator(
                  onRefresh: _refreshAll,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      _header(),
                      if (_loadError.isNotEmpty) _errorBanner(),
                      if (album.space != null) _spaceCard(album.space!),
                      _qrCard(album),
                      _settingsCard(album.settings),
                      _photographerCard(album),
                      _photosCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.websiteName.isNotEmpty) ...[
            Text(
              widget.websiteName,
              style: AppText.cardTitle.copyWith(color: AppColors.primary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Text(
            'Print the code below and your guests can add their photos to your '
            'website by scanning it. No app, no account.',
            style: AppText.bodySm,
          ),
        ],
      ),
    );
  }

  Widget _errorBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: AppRadii.rMd,
        border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: AppColors.errorDark),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(_loadError, style: AppText.bodySm.copyWith(color: AppColors.errorDark)),
          ),
          const SizedBox(width: AppSpacing.sm),
          _linkButton('Try again', _refreshAll),
        ],
      ),
    );
  }

  // --- Space -----------------------------------------------------------------

  Widget _spaceCard(AlbumSpace space) {
    final nearlyFull = space.percentUsed >= 90;
    return _section(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            Text('Space', style: AppText.sectionTitle),
            Text(space.usageLabel, style: AppText.bodySm),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: AppRadii.rPill,
          child: LinearProgressIndicator(
            value: space.fraction,
            minHeight: 12,
            backgroundColor: const Color(0xFFF0ECEC),
            valueColor: AlwaysStoppedAnimation<Color>(
              nearlyFull ? AppColors.error : AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          space.isFull
              ? 'Your album is full, so new photos are being refused rather than '
                  'added. Removing photos you do not want frees the space back up.'
              : 'About ${space.remainingLabel} left. You are never charged for a '
                  'photo you remove.',
          style: AppText.bodySm,
        ),
        if (_packs.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Need more room? Space you buy is yours for good - it never expires.',
            style: AppText.label.copyWith(color: const Color(0xFF4A1035)),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = AppSpacing.sm;
              final cols = constraints.maxWidth >= 420 ? 3 : 2;
              final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final pack in _packs)
                    SizedBox(width: width, child: _packTile(pack)),
                ],
              );
            },
          ),
          if (space.purchasedGb > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Your space: ${formatAlbumGb(space.freeGb)} GB free + '
              '${formatAlbumGb(space.purchasedGb)} GB bought = '
              '${formatAlbumGb(space.freeGb + space.purchasedGb)} GB.',
              style: AppText.bodySm,
            ),
          ],
        ],
        if (_spaceNotice.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(_spaceNotice, style: AppText.bodyStrong),
        ],
      ],
    );
  }

  Widget _packTile(AlbumSpacePack pack) {
    final opening = _buyingPack == pack.key;
    final disabled = _buyingPack.isNotEmpty;
    return Opacity(
      opacity: disabled && !opening ? 0.6 : 1,
      child: Pressable(
        onTap: disabled ? null : () => _buyPack(pack),
        enabled: !disabled,
        borderRadius: AppRadii.rMd,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.md),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7FB),
            borderRadius: AppRadii.rMd,
            border: Border.all(color: opening ? AppColors.primary : const Color(0xFFF3C6DC)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '+${formatAlbumGb(pack.storageGb)} GB',
                style: AppText.sectionTitle.copyWith(color: AppColors.primary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                opening ? 'Opening…' : '₹${_inr(pack.price)}',
                style: AppText.label.copyWith(color: const Color(0xFF4A1035)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- QR ----------------------------------------------------------------------

  Widget _qrCard(WeddingAlbum album) {
    final link = album.link;
    final savingLink = _saving == 'link';
    if (link == null) {
      return _section(
        children: [
          Text('Your QR code', style: AppText.sectionTitle),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'You do not have a code yet. Create one and it never changes unless you '
            'replace it, so it is safe to print on your invitations.',
            style: AppText.bodySm,
          ),
          const SizedBox(height: AppSpacing.md),
          PremiumButton(
            label: savingLink ? 'Creating…' : 'Create my QR code',
            icon: Icons.qr_code_2_rounded,
            isLoading: savingLink,
            onPressed: savingLink ? null : () => _createLink(replace: false),
          ),
        ],
      );
    }

    return _section(
      children: [
        Text('Your QR code', style: AppText.sectionTitle),
        const SizedBox(height: AppSpacing.md),
        Center(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.maxWidth.clamp(120.0, 240.0);
              return Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: AppRadii.rMd,
                  border: Border.all(color: const Color(0xFFEFE9E9)),
                ),
                child: QrImageView(
                  data: link.url,
                  size: size,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  backgroundColor: Colors.white,
                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: albumQrInk),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: albumQrInk,
                  ),
                  semanticsLabel: 'Album QR code',
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _chip(Icons.ios_share_rounded, 'Save / share', () => _shareQr(link.url), filled: true),
            _chip(Icons.print_outlined, 'Print', () => _printQr(link.url)),
            _chip(Icons.copy_rounded, 'Copy link', () => _copy(link.url, 'Album link copied.')),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SelectableText(link.url, style: AppText.caption),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Scanned ${link.viewCount} time${link.viewCount == 1 ? '' : 's'}, '
          '${link.uploadCount} photo${link.uploadCount == 1 ? '' : 's'} uploaded.',
          style: AppText.bodySm,
        ),
        const SizedBox(height: AppSpacing.xs),
        Align(
          alignment: Alignment.centerLeft,
          child: _linkButton(
            'Make a new code',
            savingLink ? null : () => _createLink(replace: true),
            icon: Icons.refresh_rounded,
            color: AppColors.errorDark,
          ),
        ),
      ],
    );
  }

  // --- Settings --------------------------------------------------------------

  Widget _settingsCard(AlbumSettings settings) {
    return _section(
      children: [
        Text('Settings', style: AppText.sectionTitle),
        const SizedBox(height: AppSpacing.xs),
        _switchRow(
          label: 'Collecting photos',
          hint: 'Turn this off to stop new photos without changing your printed code.',
          value: settings.isOpen,
          busy: _saving == 'isOpen',
          onChanged: (v) => _patchSettings({'isOpen': v}, 'isOpen'),
        ),
        _switchRow(
          label: 'Show guest photos on my website',
          hint: 'Off keeps the album collecting, but only you can see it.',
          value: settings.showOnWebsite,
          busy: _saving == 'showOnWebsite',
          onChanged: (v) => _patchSettings({'showOnWebsite': v}, 'showOnWebsite'),
        ),
        _switchRow(
          label: 'Let people download photos',
          hint: 'Off hides the download button. Anyone who can see a photo can still '
              'screenshot it.',
          value: settings.allowDownload,
          busy: _saving == 'allowDownload',
          onChanged: (v) => _patchSettings({'allowDownload': v}, 'allowDownload'),
        ),
        const Divider(height: AppSpacing.xl, color: AppColors.divider),
        Text('New photos', style: AppText.bodyStrong),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _choice(
              'Appear straight away',
              selected: settings.moderationMode == 'auto',
              onTap: () => _patchSettings({'moderationMode': 'auto'}, 'moderationMode'),
            ),
            _choice(
              'Wait for my approval',
              selected: settings.moderationMode == 'review',
              onTap: () => _patchSettings({'moderationMode': 'review'}, 'moderationMode'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _switchRow({
    required String label,
    required String hint,
    required bool value,
    required bool busy,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.bodyStrong),
                const SizedBox(height: AppSpacing.xxs),
                Text(hint, style: AppText.caption),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Switch(
            value: value,
            activeTrackColor: AppColors.primary,
            onChanged: busy ? null : onChanged,
          ),
        ],
      ),
    );
  }

  Widget _choice(String label, {required bool selected, required VoidCallback onTap}) {
    final busy = _saving == 'moderationMode';
    return Pressable(
      onTap: busy ? null : onTap,
      enabled: !busy,
      borderRadius: AppRadii.rSm,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF0F5) : Colors.white,
          borderRadius: AppRadii.rSm,
          border: Border.all(color: selected ? AppColors.primary : const Color(0xFFE3DCDC)),
        ),
        child: Text(
          label,
          style: AppText.label.copyWith(
            color: selected ? AppColors.primary : AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // --- Photographer ----------------------------------------------------------

  Widget _photographerCard(WeddingAlbum album) {
    final busy = _saving == 'code';
    final codeSet = album.photographerCodeSet;
    return _section(
      children: [
        Row(
          children: [
            const Icon(Icons.key_rounded, size: 18, color: AppColors.textDark),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text('Your photographer', style: AppText.sectionTitle)),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Your photographer scans the same code as everyone else, then types this to '
          'upload full-size photos in bulk. Nobody else can.',
          style: AppText.bodySm,
        ),
        const SizedBox(height: AppSpacing.md),
        if (_freshCode.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E8),
              borderRadius: AppRadii.rMd,
              border: Border.all(color: const Color(0xFFF3DCA6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  children: [
                    SelectableText(
                      _freshCode,
                      style: AppText.displaySm.copyWith(letterSpacing: 4),
                    ),
                    _linkButton(
                      'Copy',
                      () => _copy(_freshCode, 'Code copied.'),
                      icon: Icons.copy_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Give this to your photographer. It stays here, so you can come back '
                  'for it - issue a new one only if you want the old one to stop working.',
                  style: AppText.bodySm,
                ),
              ],
            ),
          )
        else
          Text(
            codeSet
                ? 'A code is set. Show it whenever you need to read it out.'
                : 'No code set, so nobody has bulk upload.',
            style: AppText.bodySm,
          ),
        const SizedBox(height: AppSpacing.md),
        if (busy)
          const AppLoader(size: 20, padding: EdgeInsets.zero)
        else
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (codeSet && _freshCode.isEmpty)
                _chip(Icons.visibility_outlined, 'Show my code', _revealCode, filled: true),
              _chip(
                Icons.key_rounded,
                codeSet ? 'Issue a new code' : 'Create a code',
                _issueCode,
                filled: !codeSet,
              ),
              if (codeSet)
                _chip(Icons.delete_outline_rounded, 'Turn off', _clearCode, color: AppColors.error),
            ],
          ),
      ],
    );
  }

  // --- Photos ----------------------------------------------------------------

  Widget _photosCard() {
    final tabs = <(AlbumMediaStatus, String)>[
      (AlbumMediaStatus.pending, 'Waiting ($_pendingCount)'),
      (AlbumMediaStatus.approved, 'In the album ($_approvedCount)'),
      (AlbumMediaStatus.rejected, 'Removed'),
    ];

    return _section(
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            Text('Photos', style: AppText.sectionTitle),
            if (_pendingCount > 0)
              AppBadge(
                label: '$_pendingCount waiting',
                background: AppColors.primary,
                foreground: Colors.white,
                compact: true,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.xs + 2,
          runSpacing: AppSpacing.xs + 2,
          children: [
            for (final (status, label) in tabs)
              Pressable(
                onTap: () => _switchTab(status),
                borderRadius: AppRadii.rPill,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs + 3,
                  ),
                  decoration: BoxDecoration(
                    color: _queueStatus == status ? const Color(0xFF2D2D2D) : const Color(0xFFF4EFEF),
                    borderRadius: AppRadii.rPill,
                  ),
                  child: Text(
                    label,
                    style: AppText.labelSm.copyWith(
                      color: _queueStatus == status ? Colors.white : AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (_queueStatus == AlbumMediaStatus.pending && _media.length > 1 && !_mediaLoading) ...[
          const SizedBox(height: AppSpacing.md),
          PremiumButton(
            label: 'Approve all ${_media.length} on this page',
            icon: Icons.check_rounded,
            size: PremiumButtonSize.medium,
            enabled: _busyIds.isEmpty,
            onPressed: _busyIds.isEmpty ? () => _moderate(_media, approve: true) : null,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (_mediaLoading)
          Text('Loading photos…', style: AppText.bodySm)
        else if (_media.isEmpty)
          Text(
            switch (_queueStatus) {
              AlbumMediaStatus.pending =>
                'Nothing waiting. Photos your guests add will appear here for you to approve.',
              AlbumMediaStatus.approved => 'No photos in your album yet.',
              AlbumMediaStatus.rejected => 'You have not removed any photos.',
            },
            style: AppText.bodySm,
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = AppSpacing.md;
              final cols = (constraints.maxWidth / 150).floor().clamp(2, 5);
              final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final item in _media)
                    SizedBox(width: width, child: _mediaTile(item)),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _mediaTile(AlbumMedia item) {
    final busy = _busyIds.contains(item.key);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFAF7F7),
        borderRadius: AppRadii.rMd,
        border: Border.all(color: const Color(0xFFF0EAEA)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: item.fileDeleted || item.url.isEmpty
                ? Container(
                    color: const Color(0xFFF2EDED),
                    alignment: Alignment.center,
                    child: Text('Removed', style: AppText.caption),
                  )
                : GestureDetector(
                    onTap: () => _viewPhoto(item),
                    child: NetworkImageWidget(url: item.url, memCacheWidth: 400),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, 0),
            child: Text(
              // '${item.uploaderLabel} · ${item.fileSizeMb.toStringAsFixed(1)} MB',
              // A small phone photo read "0.0 MB"; under 1 MB it shows KB.
              '${item.uploaderLabel} · ${item.fileSizeMb >= 1 ? '${item.fileSizeMb.toStringAsFixed(1)} MB' : '${(item.fileSizeMb * 1024).ceil()} KB'}',
              style: AppText.caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!item.fileDeleted)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: busy
                  ? const SizedBox(
                      height: 34,
                      child: AppLoader(size: 18, padding: EdgeInsets.zero),
                    )
                  : Row(
                      children: [
                        if (!item.isApproved) ...[
                          Expanded(
                            child: _tileButton(
                              Icons.check_rounded,
                              'Approve this photo',
                              const Color(0xFFD4EDDA),
                              const Color(0xFF155724),
                              () => _moderate([item], approve: true),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs + 2),
                        ],
                        Expanded(
                          child: _tileButton(
                            Icons.close_rounded,
                            'Remove this photo',
                            const Color(0xFFF8D7DA),
                            const Color(0xFF721C24),
                            () => _moderate([item], approve: false),
                          ),
                        ),
                      ],
                    ),
            )
          else
            const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }

  Widget _tileButton(IconData icon, String tooltip, Color bg, Color fg, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        borderRadius: AppRadii.rSm,
        child: Container(
          height: 34,
          decoration: BoxDecoration(color: bg, borderRadius: AppRadii.rSm),
          child: Icon(icon, size: 18, color: fg),
        ),
      ),
    );
  }

  // --- Shared bits -----------------------------------------------------------

  Widget _section({required List<Widget> children}) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  /// Same pill as the action chips on My Wedding Websites.
  Widget _chip(
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color? color,
    bool filled = false,
  }) {
    final c = color ?? AppColors.primary;
    return Pressable(
      onTap: onTap,
      borderRadius: AppRadii.rPill,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: filled ? c : c.withValues(alpha: 0.10),
          borderRadius: AppRadii.rPill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: filled ? Colors.white : c),
            const SizedBox(width: AppSpacing.xxs),
            Flexible(
              child: Text(
                label,
                style: AppText.labelSm.copyWith(color: filled ? Colors.white : c),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _linkButton(String label, VoidCallback? onTap, {IconData? icon, Color? color}) {
    final c = color ?? AppColors.primary;
    return Pressable(
      onTap: onTap,
      enabled: onTap != null,
      borderRadius: AppRadii.rSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: onTap == null ? AppColors.textTertiary : c),
              const SizedBox(width: AppSpacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                style: AppText.label.copyWith(
                  color: onTap == null ? AppColors.textTertiary : c,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// `Number(price).toLocaleString("en-IN")` — 1,00,000 grouping.
  static String _inr(double value) {
    final whole = value.truncate();
    final hasFraction = value != whole;
    var digits = whole.abs().toString();
    String grouped;
    if (digits.length <= 3) {
      grouped = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      var rest = digits.substring(0, digits.length - 3);
      final parts = <String>[];
      while (rest.length > 2) {
        parts.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) parts.insert(0, rest);
      grouped = '${parts.join(',')},$last3';
    }
    final sign = whole < 0 ? '-' : '';
    if (!hasFraction) return '$sign$grouped';
    final fraction = value.abs().toStringAsFixed(2).split('.').last;
    return '$sign$grouped.$fraction';
  }
}
