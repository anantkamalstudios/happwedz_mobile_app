/// The video-invitation editor — port of the website's
/// `video/VideoInviteEditor.jsx` (what `/einvites/editor/:id` shows for a
/// `cardType: "video"` design).
///
/// Same flow as the web: one scene at a time with a live preview, then a
/// Review step, then payment for a paid design, then the video is created on
/// the share screen. Same editing rules too — the couple changes the *text*
/// of each scene's boxes (with the designer's character limits and required
/// fields); positions, fonts, colours and animations stay as designed.
///
/// Saving matches the web:
///   * before the first save (still the design itself) typing is kept on
///     this phone, per design, so leaving doesn't lose it;
///   * the first save copies the design into Your Cards
///     (`POST cards/instances`), later saves update it, and once it is the
///     couple's own copy changes autosave after 1.2 s.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/core.dart';
import '../../../main.dart' show requireAuthentication;
import '../../data/einvite_api.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_page_view.dart';
import '../einvite_payment.dart';
import '../einvite_widgets.dart';
import '../share/einvite_share_screen.dart';

const Duration _kAutosave = Duration(milliseconds: 1200);

String _localKey(String cardId) => 'einvite-video-draft:$cardId';

enum _SaveStatus { local, saving, saved, error }

class EinviteVideoEditorScreen extends StatefulWidget {
  const EinviteVideoEditorScreen({
    super.key,
    required this.cardId,
    this.initialCard,
    this.api,
    this.startAtReview = false,
  });

  final String cardId;

  /// The card when the caller already loaded it (skips a fetch).
  final Map<String, dynamic>? initialCard;
  final EinviteApi? api;

  /// Open on the Review step — "Complete payment" from Your Cards
  /// (the web's `?step=review`).
  final bool startAtReview;

  @override
  State<EinviteVideoEditorScreen> createState() =>
      _EinviteVideoEditorScreenState();
}

class _EinviteVideoEditorScreenState extends State<EinviteVideoEditorScreen> {
  late final EinviteApi _api = widget.api ?? EinviteApi();

  final TextEditingController _name = TextEditingController();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, FocusNode> _focusNodes = {};

  Map<String, dynamic>? _card;
  List<EinvitePage> _pages = const [];
  String _userId = '';
  bool _loading = true;
  String? _error;

  int _sceneIndex = 0;
  String? _focusedFieldId;
  final Map<String, String> _errors = {};
  bool _dirty = false;
  _SaveStatus _saveStatus = _SaveStatus.saved;
  DateTime? _savedAt;
  bool _previewing = false;
  bool _review = false;
  bool _confirmed = false;
  bool _busy = false;

  Timer? _autosave;
  Timer? _tick;
  Future<Map<String, dynamic>?>? _saving;

  bool get _isTemplate => _card?['isTemplate'] == true;
  EinvitePricing get _pricing => EinvitePricing.of(_card);
  bool get _isPaid => _pricing.isPaid;
  bool get _isUnlocked => einviteIsUnlocked(_card);
  EinvitePage get _scene => _pages[_sceneIndex.clamp(0, _pages.length - 1)];

  String? get _videoUrl {
    final video = _card?['video'];
    final url = video is Map ? '${video['videoUrl'] ?? ''}' : '';
    return url.isEmpty ? null : url;
  }

  @override
  void initState() {
    super.initState();
    _review = widget.startAtReview;
    _load();
    // Keeps "Saved 2m ago" fresh.
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _saveStatus == _SaveStatus.saved) setState(() {});
    });
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _tick?.cancel();
    _name.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final userId = await _api.currentUserId();
      final card = widget.initialCard ?? await _api.getCard(widget.cardId);
      final owner = '${card['ownerUserId'] ?? ''}';
      if (card['isTemplate'] == false &&
          owner.isNotEmpty &&
          userId.isNotEmpty &&
          owner != userId) {
        throw EinviteApiException(
          'This invitation belongs to another account.',
        );
      }
      final pages = getCardPages(card);
      if (pages.isEmpty)
        throw EinviteApiException('This invitation has no scenes.');
      if (card['isTemplate'] == true)
        await _restoreLocal('${card['id']}', pages);

      if (!mounted) return;
      _bind(pages);
      setState(() {
        _userId = userId;
        _card = card;
        _pages = pages;
        _name.text = '${card['name'] ?? ''}';
        _saveStatus = card['isTemplate'] == true
            ? _SaveStatus.local
            : _SaveStatus.saved;
        _loading = false;
      });
    } on EinviteApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// Only text is restored; the layout always comes from the server.
  Future<void> _restoreLocal(String cardId, List<EinvitePage> pages) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localKey(cardId));
      if (raw == null) return;
      final saved = jsonDecode(raw);
      final savedPages = saved is Map ? saved['pages'] : null;
      if (savedPages is! List) return;
      for (final page in pages) {
        final sp = savedPages.whereType<Map>().firstWhere(
          (p) => p['id'] == page.id,
          orElse: () => const {},
        );
        final fields = sp['fields'];
        if (fields is! List) continue;
        for (final field in page.fields) {
          final sf = fields.whereType<Map>().firstWhere(
            (f) => f['id'] == field.id,
            orElse: () => const {},
          );
          if (sf['defaultText'] is String) {
            field.defaultText = sf['defaultText'] as String;
          }
        }
      }
    } catch (e) {
      debugPrint('[VideoEditor] local draft unreadable: $e');
    }
  }

  Future<void> _writeLocal(String cardId, {bool clear = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (clear) {
        await prefs.remove(_localKey(cardId));
        return;
      }
      await prefs.setString(
        _localKey(cardId),
        jsonEncode({
          'pages': [
            for (final p in _pages)
              {
                'id': p.id,
                'fields': [
                  for (final f in p.fields)
                    {'id': f.id, 'defaultText': f.defaultText},
                ],
              },
          ],
        }),
      );
    } catch (_) {
      // Storage unavailable: nothing to keep.
    }
  }

  void _bind(List<EinvitePage> pages) {
    for (final page in pages) {
      for (final field in page.fields) {
        _controllers[field.id]?.dispose();
        _controllers[field.id] = TextEditingController(text: field.defaultText);
        _focusNodes[field.id]?.dispose();
        final node = FocusNode();
        node.addListener(() {
          if (node.hasFocus && mounted && _focusedFieldId != field.id) {
            setState(() => _focusedFieldId = field.id);
          }
        });
        _focusNodes[field.id] = node;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Saving
  // ---------------------------------------------------------------------------

  void _markDirty() {
    _dirty = true;
    final card = _card;
    if (card == null) return;
    if (_isTemplate) {
      _writeLocal('${card['id']}');
      return;
    }
    _autosave?.cancel();
    _autosave = Timer(_kAutosave, () => _save(quiet: true));
  }

  /// Saves to the server; the design itself is first copied into Your Cards.
  Future<Map<String, dynamic>?> _save({bool quiet = false}) {
    final running = _saving;
    if (running != null) return running;
    final run = _doSave(quiet: quiet);
    _saving = run;
    return run.whenComplete(() => _saving = null);
  }

  Future<Map<String, dynamic>?> _doSave({required bool quiet}) async {
    final card = _card;
    if (card == null) return null;

    if (_userId.isEmpty) {
      final signedIn = await requireAuthentication(
        context,
        reason: 'Sign in to save your video invitation.',
      );
      if (!signedIn || !mounted) return null;
      _userId = await _api.currentUserId();
      if (!mounted || _userId.isEmpty) return null;
    }

    setState(() => _saveStatus = _SaveStatus.saving);
    try {
      final name = _name.text.trim().isEmpty
          ? '${card['name'] ?? ''}'
          : _name.text.trim();
      Map<String, dynamic> saved;
      if (_isTemplate) {
        saved = await _api.createInstance(
          name: name,
          pages: _pages,
          originalTemplateId: '${card['id']}',
          ownerUserId: _userId,
        );
        await _writeLocal('${card['id']}', clear: true);
      } else {
        saved = await _api.updateInstance(
          '${card['id']}',
          name: name,
          pages: _pages,
        );
        saved['id'] ??= card['id'];
      }
      if (!mounted) return saved;
      setState(() {
        _card = saved;
        _dirty = false;
        _saveStatus = _SaveStatus.saved;
        _savedAt = DateTime.now();
      });
      if (!quiet) AppSnackbar.success(context, 'Draft saved');
      return saved;
    } on EinviteApiException catch (e) {
      if (!mounted) return null;
      setState(() => _saveStatus = _SaveStatus.error);
      if (!quiet) AppSnackbar.error(context, e.message);
      return null;
    }
  }

  String get _saveLabel {
    switch (_saveStatus) {
      case _SaveStatus.local:
        return 'Not saved yet';
      case _SaveStatus.saving:
        return 'Saving…';
      case _SaveStatus.error:
        return "Couldn't save — retrying when you type";
      case _SaveStatus.saved:
        final at = _savedAt;
        if (at == null) return 'All changes saved';
        final seconds = DateTime.now().difference(at).inSeconds;
        final ago = seconds < 10
            ? 'just now'
            : seconds < 60
            ? '${seconds}s ago'
            : '${(seconds / 60).round()}m ago';
        return 'Saved ✓ $ago';
    }
  }

  // ---------------------------------------------------------------------------
  // Editing
  // ---------------------------------------------------------------------------

  void _updateText(EinviteField field, String text) {
    setState(() {
      field.defaultText = text;
      _errors.remove(field.id);
    });
    _markDirty();
  }

  void _focusField(EinviteField field) {
    setState(() => _focusedFieldId = field.id);
    _focusNodes[field.id]?.requestFocus();
  }

  void _showScene(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _sceneIndex = index;
      _focusedFieldId = null;
      _previewing = false;
    });
  }

  /// Required boxes left empty, per scene.
  List<List<String>> get _missing => [
    for (final page in _pages)
      [
        for (final f in page.fields)
          if (f.required && f.defaultText.trim().isEmpty) f.id,
      ],
  ];

  bool _validateScene(int index) {
    final missing = _missing[index];
    if (missing.isEmpty) return true;
    setState(() {
      _errors
        ..clear()
        ..addAll({for (final id in missing) id: 'This is required'});
    });
    AppSnackbar.error(context, 'Please fill in all required fields');
    _focusNodes[missing.first]?.requestFocus();
    return false;
  }

  Future<void> _next() async {
    if (!_validateScene(_sceneIndex)) return;
    if (_isTemplate || _dirty) await _save(quiet: true);
    if (!mounted) return;
    if (_sceneIndex < _pages.length - 1) {
      _showScene(_sceneIndex + 1);
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _review = true);
    }
  }

  Future<void> _finish() async {
    final firstMissing = _missing.indexWhere((ids) => ids.isNotEmpty);
    if (firstMissing != -1) {
      setState(() => _review = false);
      _showScene(firstMissing);
      _validateScene(firstMissing);
      return;
    }
    if (!_confirmed) {
      AppSnackbar.error(context, 'Please confirm your details first');
      return;
    }
    setState(() => _busy = true);
    try {
      final saved = (_isTemplate || _dirty) ? await _save(quiet: true) : _card;
      if (saved == null || saved['id'] == null || !mounted) return;
      if (_isPaid && saved['isUnlocked'] != true) {
        final order = await payForInvitation(
          context,
          api: _api,
          cardId: '${saved['id']}',
        );
        if (order == null || !mounted) return; // closed the payment window
        saved['isUnlocked'] = true;
      }
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => EinviteShareScreen(
            cardId: '${saved['id']}',
            api: widget.api,
            autoStartRender: true,
          ),
        ),
      );
    } on EinviteApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onBack() async {
    if (_review && !widget.startAtReview) {
      setState(() => _review = false);
      return;
    }
    // An unsaved change to the couple's own copy is saved on the way out,
    // as autosave would have done; a design's typing is already on the phone.
    if (_dirty && !_isTemplate) {
      _autosave?.cancel();
      await _save(quiet: true);
    }
    if (mounted) Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          // backgroundColor: AppColors.surface,
          // Moments+ style pink bar.
          backgroundColor: Colors.transparent,
          flexibleSpace: const BrandAppBarBackground(),
          foregroundColor: Colors.white,
          elevation: 0,
          leading: BackButton(onPressed: _onBack),
          title: Text(
            _review ? 'Review your video' : 'Edit video invitation',
            style: AppText.pageTitle.copyWith(color: Colors.white),
          ),
        ),
        body: _loading
            ? const AppLoader()
            : _error != null
            ? ErrorState(
                title: "Can't open this invitation",
                message: _error,
                onRetry: _load,
              )
            : (_review ? _buildReview() : _buildDetails()),
      ),
    );
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Invitation name',
            counterText: '',
          ),
          onChanged: (_) => _markDirty(),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          _saveLabel,
          style: AppText.caption.copyWith(
            color: _saveStatus == _SaveStatus.error
                ? AppColors.error
                : AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        EinviteStepHeader(
          current: _review ? 3 : 2,
          isPaid: _isPaid && !_isUnlocked,
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }

  Widget _buildDetails() {
    final scene = _scene;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxxl,
      ),
      children: [
        _header(),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: ClipRRect(
              borderRadius: AppRadii.rMd,
              child: EinvitePageView(
                key: ValueKey('scene-${scene.id}-$_previewing'),
                page: scene,
                selectedFieldId: _previewing ? null : _focusedFieldId,
                onFieldTap: _previewing ? null : _focusField,
                videoUrl: _previewing ? _videoUrl : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_videoUrl != null)
          Center(
            child: EinviteChipButton(
              label: _previewing ? 'Back to editing' : 'Play video preview',
              icon: _previewing
                  ? Icons.edit_outlined
                  : Icons.play_arrow_rounded,
              onPressed: () => setState(() => _previewing = !_previewing),
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        EinvitePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Scene ${_sceneIndex + 1} of ${_pages.length}',
                      style: AppText.overline,
                    ),
                  ),
                  for (var i = 0; i < _pages.length; i++)
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(left: 4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == _sceneIndex
                            ? AppColors.primary
                            : i < _sceneIndex
                            ? AppColors.primaryLight
                            : AppColors.divider,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                einvitePageTitle(scene, _sceneIndex),
                style: AppText.sectionTitle,
              ),
              const SizedBox(height: AppSpacing.md),
              if (scene.fields.isEmpty)
                Text(
                  'This scene has no text to change.',
                  style: AppText.caption,
                ),
              for (final field in scene.fields) _fieldInput(field),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: PremiumButton(
                      label: 'Save Draft',
                      variant: PremiumButtonVariant.outlined,
                      size: PremiumButtonSize.small,
                      enabled: _saveStatus != _SaveStatus.saving,
                      onPressed: () => _save(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: PremiumButton(
                      label: 'Previous',
                      variant: PremiumButtonVariant.outlined,
                      size: PremiumButtonSize.small,
                      enabled: _sceneIndex > 0,
                      onPressed: () => _showScene(_sceneIndex - 1),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: PremiumButton(
                      label: _sceneIndex < _pages.length - 1
                          ? 'Next'
                          : 'Review',
                      size: PremiumButtonSize.small,
                      onPressed: _next,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Tap any text on the preview to jump to it. Your video is made '
                'from exactly what you see.',
                style: AppText.caption,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _fieldInput(EinviteField field) {
    final limit = field.characterLimit;
    final length = field.defaultText.length;
    final multiline = field.defaultText.contains('\n') || (limit ?? 1000) > 80;
    final error = _errors[field.id];
    Color counterColor = AppColors.textSecondary;
    if (limit != null) {
      if (length >= limit) {
        counterColor = AppColors.error;
      } else if (length >= limit * 0.8) {
        counterColor = AppColors.warning;
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              text: field.label,
              children: [
                if (field.required)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: AppColors.error),
                  ),
              ],
            ),
            style: AppText.labelSm.copyWith(
              color: field.id == _focusedFieldId
                  ? AppColors.primary
                  : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _controllers[field.id],
            focusNode: _focusNodes[field.id],
            maxLength: limit ?? 1000,
            minLines: multiline
                ? '\n'.allMatches(field.defaultText).length.clamp(1, 4) + 1
                : 1,
            maxLines: multiline ? 5 : 1,
            keyboardType: multiline
                ? TextInputType.multiline
                : TextInputType.text,
            decoration: InputDecoration(
              isDense: true,
              counterText: '',
              errorText: error,
            ),
            onChanged: (text) => _updateText(field, text),
          ),
          if (limit != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                '${(limit - length).clamp(0, limit)} characters left',
                textAlign: TextAlign.end,
                style: AppText.caption.copyWith(color: counterColor),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReview() {
    final needsPayment = _isPaid && !_isUnlocked;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxxl,
      ),
      children: [
        _header(),
        EinvitePanel(
          title: 'Your entered details',
          child: Column(
            children: [for (var i = 0; i < _pages.length; i++) _reviewScene(i)],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        EinvitePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.schedule_rounded, size: 16),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Your video is created instantly'
                      '${needsPayment ? ' after payment' : ''}.',
                      style: AppText.bodySm,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              ..._priceRows(),
              const SizedBox(height: AppSpacing.sm),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _confirmed,
                onChanged: (v) => setState(() => _confirmed = v ?? false),
                title: Text(
                  "I've checked all my details (names, date, venue).",
                  style: AppText.bodySm,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              PremiumButton(
                label: _busy
                    ? 'Please wait…'
                    : needsPayment
                    ? 'Proceed to Pay ${einviteRupees(_pricing.price)}'
                    : 'Create my video',
                isLoading: _busy,
                enabled: !_busy,
                onPressed: _finish,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: () => setState(() => _review = false),
                child: const Text('← Back to details'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _priceRows() {
    final p = _pricing;
    Widget row(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.body)),
          value,
        ],
      ),
    );
    if (!p.isPaid) {
      return [
        row(
          'Video invite',
          Text(
            'FREE',
            style: AppText.bodyStrong.copyWith(color: AppColors.successDark),
          ),
        ),
      ];
    }
    return [
      if (p.hasDiscount)
        row(
          'MRP',
          Text(
            einviteRupees(p.mrp),
            style: AppText.body.copyWith(
              decoration: TextDecoration.lineThrough,
            ),
          ),
        ),
      if (p.hasDiscount)
        row(
          'Discount (${p.discountPercent.round()}% off)',
          Text(
            '− ${einviteRupees(p.mrp! - p.price)}',
            style: AppText.body.copyWith(color: AppColors.successDark),
          ),
        ),
      row(
        'Total',
        Text(
          _isUnlocked ? 'Paid ✓' : einviteRupees(p.price),
          style: AppText.bodyStrong,
        ),
      ),
    ];
  }

  Widget _reviewScene(int index) {
    final page = _pages[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: ClipRRect(
              borderRadius: AppRadii.rXs,
              child: IgnorePointer(child: EinvitePageView(page: page)),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        einvitePageTitle(page, index),
                        style: AppText.bodyStrong,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() => _review = false);
                        _showScene(index);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 14),
                      label: const Text('Edit'),
                    ),
                  ],
                ),
                for (final field in page.fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(field.label, style: AppText.caption),
                        Text(
                          field.defaultText.trim().isNotEmpty
                              ? field.defaultText.trim()
                              : field.required
                              ? 'Required — please fill in'
                              : '—',
                          style: AppText.bodySm.copyWith(
                            color:
                                field.defaultText.trim().isEmpty &&
                                    field.required
                                ? AppColors.error
                                : AppColors.textPrimary,
                          ),
                        ),
                      ],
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
