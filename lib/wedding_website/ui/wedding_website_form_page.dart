/// Create/edit form — ports `src/components/pages/WeddingWebsiteForm.jsx`.
///
/// One screen with plain sections and image pickers, since the source's
/// drag-drop editor, rich text and image cropper have no mobile equivalent
/// (see MIGRATION_NOTES.md's Wedding Websites section). The exact field
/// names sent to the API are unchanged — see `buildFormData` in the source
/// and `WeddingWebsiteApi._buildMultipartParts`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/core.dart';
import '../data/wedding_website_api.dart';
import '../models/wedding_website_models.dart';

class WeddingWebsiteFormPage extends StatefulWidget {
  const WeddingWebsiteFormPage({super.key, required this.template, this.editId, this.api});

  final WeddingWebsiteTemplate template;

  /// Injected in tests; the page makes (and closes) its own otherwise.
  final WeddingWebsiteApi? api;

  /// When set, this screen edits an existing record instead of creating one.
  final String? editId;

  @override
  State<WeddingWebsiteFormPage> createState() => _WeddingWebsiteFormPageState();
}

class _WeddingWebsiteFormPageState extends State<WeddingWebsiteFormPage> {
  // final _api = WeddingWebsiteApi();
  late final WeddingWebsiteApi _api = widget.api ?? WeddingWebsiteApi();
  final _picker = ImagePicker();
  final _dateFormat = DateFormat('yyyy-MM-dd');
  final _timeFormat = DateFormat('HH:mm');

  bool _initializing = true;
  bool _saving = false;
  Object? _loadError;

  late WeddingWebsiteTemplate _template = widget.template;
  final _weddingDate = TextEditingController();

  final _brideName = TextEditingController();
  final _brideDesc = TextEditingController();
  DraftImage _brideImage = const DraftImage();

  final _groomName = TextEditingController();
  final _groomDesc = TextEditingController();
  DraftImage _groomImage = const DraftImage();

  final List<DraftImage> _sliderImages = [];
  final List<DraftImage> _galleryImages = [];

  final List<_LoveStoryItem> _loveStory = [];
  final List<_PartyItem> _weddingParty = [];
  final List<_WhenWhereItem> _whenWhere = [];

  // bool get _isEdit => widget.editId != null;
  /// The record being edited: [WeddingWebsiteFormPage.editId], the
  /// couple's existing website on this template (found on open, as the web
  /// does), or the one a draft save just created.
  late String? _existingId = widget.editId;
  bool get _isEdit => _existingId != null;

  /// Whether the record is live. Needed so a draft save can warn before it
  /// takes a published website offline.
  bool _isPublished = true;

  /// What the form held when it was last loaded or saved; anything else is
  /// unsaved work (see [_hasUnsavedChanges]).
  String _baseline = '';

  /// Set when leaving on purpose, so the back guard lets the pop through.
  bool _leaving = false;

  /// Something was saved during this visit, so the list should reload.
  bool _savedSomething = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.dispose();
    _weddingDate.dispose();
    _brideName.dispose();
    _brideDesc.dispose();
    _groomName.dispose();
    _groomDesc.dispose();
    for (final e in _loveStory) {
      e.dispose();
    }
    for (final e in _weddingParty) {
      e.dispose();
    }
    for (final e in _whenWhere) {
      e.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    // A retry from the error screen starts over (it used to leave the error
    // up even after the reload worked).
    if (_loadError != null || !_initializing) {
      setState(() {
        _loadError = null;
        _initializing = true;
      });
    }
    // if (!_isEdit) {
    //   setState(() => _initializing = false);
    //   return;
    // }
    if (!_isEdit) {
      await _loadExistingForTemplate();
      return;
    }
    try {
      final detail = await _api.fetchWebsite(_existingId!);
      if (!mounted) return;
      _fill(detail);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _initializing = false;
      });
    }
  }

  /// The web's "auto-detect existing website by template": a couple has one
  /// website per template, and creating a second is refused by the server.
  /// Opening it here means "Create" edits the one they already have instead
  /// of failing on save (client report: "creation is not happening").
  Future<void> _loadExistingForTemplate() async {
    try {
      final list = await _api.fetchMyWebsites();
      final match = list.where((w) => w.templateId.toLowerCase() == _template.id).firstOrNull;
      if (match != null && match.id.isNotEmpty) {
        final detail = await _api.fetchWebsite(match.id);
        if (!mounted) return;
        _existingId = match.id;
        _fill(detail);
        AppSnackbar.info(context, 'You already have a ${_template.label} website, so it is open for editing.');
        return;
      }
    } catch (e) {
      debugPrint('[WeddingWebsiteForm] existing website lookup failed: $e');
      // REVIEW FIX (2026-12-11): an empty form here could later be saved
      // over the couple's existing website (create → 400 existingId →
      // update). The web warns that typing may not reach their website; the
      // app stops on a retryable error instead of opening an empty form.
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _initializing = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _initializing = false;
      _baseline = _signature();
    });
  }

  void _fill(WeddingWebsiteDetail detail) {
    final draft = WeddingWebsiteDraft.fromDetail(detail);
    setState(() {
      // `data.isPublished !== false` on the web: a record that does not
      // say is treated as live, so a back-press never auto-saves it as a
      // draft (which would take it offline).
      _isPublished = detail.isPublishedOrUnknown;
      _template = draft.template;
      _weddingDate.text = draft.weddingDate;
      _brideName.text = draft.brideName;
      _brideDesc.text = draft.brideDescription;
      _brideImage = draft.brideImage;
      _groomName.text = draft.groomName;
      _groomDesc.text = draft.groomDescription;
      _groomImage = draft.groomImage;
      _sliderImages
        ..clear()
        ..addAll(draft.sliderImages);
      _galleryImages
        ..clear()
        ..addAll(draft.galleryImages);
      _loveStory
        ..clear()
        ..addAll(draft.loveStory.map(_LoveStoryItem.from));
      _weddingParty
        ..clear()
        ..addAll(draft.weddingParty.map(_PartyItem.from));
      _whenWhere
        ..clear()
        ..addAll(draft.whenWhere.map(_WhenWhereItem.from));
      _initializing = false;
    });
    _baseline = _signature();
  }

  /// Everything the couple can change, as one comparable string.
  String _signature() {
    String img(DraftImage i) => i.file?.path ?? i.existingUrl ?? '';
    return jsonEncode([
      _template.id,
      _weddingDate.text,
      _brideName.text,
      _brideDesc.text,
      img(_brideImage),
      _groomName.text,
      _groomDesc.text,
      img(_groomImage),
      _sliderImages.map(img).toList(),
      _galleryImages.map(img).toList(),
      [
        for (final e in _loveStory) [e.title.text, e.date.text, e.description.text, img(e.image)],
      ],
      [
        for (final e in _weddingParty) [e.name.text, e.relation.text, img(e.image)],
      ],
      [
        for (final e in _whenWhere)
          [e.title.text, e.location.text, e.dressCode.text, e.date.text, e.time.text, e.description.text, img(e.image)],
      ],
    ]);
  }

  bool get _hasUnsavedChanges => !_initializing && _loadError == null && _signature() != _baseline;

  // ---------------------------------------------------------------------------
  // Pickers
  // ---------------------------------------------------------------------------

  // Future<File?> _pickOne() async {
  //   final x = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
  //   return x == null ? null : File(x.path);
  // }
  //
  // Future<List<File>> _pickMany() async {
  //   final xs = await _picker.pickMultiImage(imageQuality: 85);
  //   return xs.map((x) => File(x.path)).toList();
  // }

  // CLIENT FIX (2026-12-11, "Love Story / Wedding Party photo not working"):
  // the server accepts only JPG/PNG/WEBP, and one file it rejects fails the
  // WHOLE save. Checked here, by name, the way the web's `photoProblem` does,
  // so a bad photo is refused with a reason instead of sinking the save.
  static const _photoExtensions = ['.jpg', '.jpeg', '.png', '.webp'];

  String? _photoProblem(XFile x) {
    final name = (x.name.isNotEmpty ? x.name : x.path).toLowerCase();
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot);
    if (_photoExtensions.contains(ext)) return null;
    if (ext == '.heic' || ext == '.heif') {
      return "This is an iPhone HEIC photo, which we can't accept yet. Please choose a JPG or PNG.";
    }
    return "That file isn't a JPG, PNG or WEBP, so we can't use it.";
  }

  Future<File?> _pickOne() async {
    final x = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (x == null) return null;
    final problem = _photoProblem(x);
    if (problem != null) {
      if (mounted) AppSnackbar.error(context, problem);
      return null;
    }
    return File(x.path);
  }

  Future<List<File>> _pickMany() async {
    final xs = await _picker.pickMultiImage(imageQuality: 85);
    final ok = <File>[];
    String? problem;
    for (final x in xs) {
      final p = _photoProblem(x);
      if (p == null) {
        ok.add(File(x.path));
      } else {
        problem ??= p;
      }
    }
    if (problem != null && mounted) {
      AppSnackbar.error(context, ok.isEmpty ? problem : 'Some photos were skipped. $problem');
    }
    return ok;
  }

  Future<void> _pickWeddingDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_weddingDate.text) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) setState(() => _weddingDate.text = _dateFormat.format(picked));
  }

  // Future<void> _pickEntryDate(TextEditingController controller) async {
  //   final now = DateTime.now();
  //   final initial = DateTime.tryParse(controller.text) ?? now;
  //   final picked = await showDatePicker(
  //     context: context,
  //     initialDate: initial,
  //     firstDate: DateTime(now.year - 10),
  //     lastDate: DateTime(now.year + 10),
  //   );
  //   if (picked != null) setState(() => controller.text = _dateFormat.format(picked));
  // }
  // 2026-12-17: love-story dates ("we met in 2012") could not go back more
  // than 10 years, and an older saved date made the picker assert. Allow
  // 1950 onwards and keep the opening date inside the range.
  Future<void> _pickEntryDate(TextEditingController controller) async {
    final now = DateTime.now();
    final first = DateTime(1950);
    final last = DateTime(now.year + 10, 12, 31);
    var initial = DateTime.tryParse(controller.text) ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) setState(() => controller.text = _dateFormat.format(picked));
  }

  /// The saved "HH:mm" (or "h:mm AM/PM") time, or now if there is none.
  TimeOfDay _savedTime(String text) {
    final m = RegExp(r'^\s*(\d{1,2}):(\d{2})\s*([AaPp][Mm])?\s*$').firstMatch(text);
    if (m == null) return TimeOfDay.now();
    var hour = int.parse(m.group(1)!);
    final minute = int.parse(m.group(2)!);
    final period = m.group(3)?.toLowerCase();
    if (period == 'pm' && hour < 12) hour += 12;
    if (period == 'am' && hour == 12) hour = 0;
    if (hour > 23 || minute > 59) return TimeOfDay.now();
    return TimeOfDay(hour: hour, minute: minute);
  }

  Future<void> _pickEntryTime(TextEditingController controller) async {
    // final picked = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    // 2026-12-17: open on the time already saved, not always on "now".
    final picked = await showTimePicker(
      context: context,
      initialTime: _savedTime(controller.text),
    );
    if (picked != null) {
      final now = DateTime.now();
      final dt = DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
      setState(() => controller.text = _timeFormat.format(dt));
    }
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  WeddingWebsiteDraft _currentDraft() => WeddingWebsiteDraft(
    template: _template,
    weddingDate: _weddingDate.text.trim(),
    brideName: _brideName.text.trim(),
    brideDescription: _brideDesc.text.trim(),
    brideImage: _brideImage,
    groomName: _groomName.text.trim(),
    groomDescription: _groomDesc.text.trim(),
    groomImage: _groomImage,
    sliderImages: List.of(_sliderImages),
    galleryImages: List.of(_galleryImages),
    loveStory: _loveStory.map((e) => e.toDraft()).toList(),
    weddingParty: _weddingParty.map((e) => e.toDraft()).toList(),
    whenWhere: _whenWhere.map((e) => e.toDraft()).toList(),
  );

  /// The web's `missingRequired`: date and both names, named in one line.
  List<String> _missingRequired() => [
    if (_weddingDate.text.trim().isEmpty) 'your wedding date',
    if (_brideName.text.trim().isEmpty) "the bride's name",
    if (_groomName.text.trim().isEmpty) "the groom's name",
  ];

  /// Saves the form. A create the server refuses because this couple already
  /// has a website on the template is retried as an update of that website
  /// (`createErr.existingId` on the web), so the couple's work is not lost.
  /// Returns the record's published state after the save.
  Future<bool> _save({required bool asDraft}) async {
    final existing = _existingId;
    if (existing != null) {
      final published = await _api.updateWebsite(existing, _currentDraft(), asDraft: asDraft);
      // return asDraft ? false : (published ?? _isPublished);
      if (asDraft) return false;
      // REVIEW FIX (2026-12-11): an update never publishes, so "Save &
      // Publish" on a draft left it offline while saying it was saved.
      if (published == false || (published == null && !_isPublished)) {
        await _api.publishWebsite(existing);
      }
      return true;
    }
    try {
      final id = await _api.createWebsite(_currentDraft(), asDraft: asDraft);
      if (id.isNotEmpty) _existingId = id;
      return !asDraft;
    } on WeddingWebsiteApiException catch (e) {
      final id = e.existingId;
      if (id == null || id.isEmpty) rethrow;
      // REVIEW FIX (2026-12-11): a draft save (back press or "Save draft")
      // must never write over a website the form did not load — it would
      // blank it and take it offline without a word. Only the explicit
      // "Create Website" press takes the web's update-instead path.
      if (asDraft) {
        throw WeddingWebsiteApiException(
          'You already have a ${_template.label} website. Open it from My Wedding '
          'Websites to edit it, so nothing on it is overwritten.',
          statusCode: e.statusCode,
        );
      }
      // final published = await _api.updateWebsite(id, _currentDraft(), asDraft: asDraft);
      // _existingId = id;
      // // Updating never publishes; take the state from the server.
      // return published ?? !asDraft;
      final published = await _api.updateWebsite(id, _currentDraft());
      _existingId = id;
      // Updating never publishes; take the state from the server.
      return published ?? true;
    }
  }

  String _messageFor(Object e) => e is WeddingWebsiteApiException ? e.message : AppErrorMessage.bodyFor(e);

  Future<void> _showSaveError(Object e, {String title = 'Your wedding website was not saved'}) {
    // A dialog, not a snackbar: the server's message is the only thing that
    // says what to fix, and it used to vanish (web: "No timer").
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(_messageFor(e)),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
  }

  Future<void> _submit({bool asDraft = false}) async {
    if (_saving) return;
    // FocusScope.of(context).unfocus(); // left the field in the page's focus history, so it refocused (keyboard up) when the next picker/page closed
    FocusManager.instance.primaryFocus?.unfocus();
    // if (_weddingDate.text.trim().isEmpty) {
    //   AppSnackbar.warning(context, 'Please choose a wedding date.');
    //   return;
    // }
    if (asDraft && _existingId != null && _isPublished) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Take the website offline?'),
          content: const Text('Guests who already have your link will not be able to open it until you publish again.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep it live')),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Yes, save as draft')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    if (!asDraft) {
      final missing = _missingRequired();
      if (missing.isNotEmpty) {
        final list = missing.length == 1
            ? missing.first
            : '${missing.sublist(0, missing.length - 1).join(', ')} and ${missing.last}';
        AppSnackbar.warning(
          context,
          'Please add $list ${_isEdit ? 'before saving your changes.' : 'before creating the website.'}',
        );
        return;
      }
    }

    final wasEdit = _isEdit;
    setState(() => _saving = true);
    try {
      final published = await _save(asDraft: asDraft);
      _isPublished = published;
      _savedSomething = true;
      _baseline = _signature();
      if (!mounted) return;
      AppSnackbar.success(
        context,
        asDraft
            ? 'Saved as a draft. It is not visible to guests until you publish it.'
            : wasEdit
            ? 'Wedding website updated successfully!'
            : 'Wedding website created successfully!',
      );
      _leave();
    } catch (e) {
      if (mounted) await _showSaveError(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _leave() {
    if (!mounted) return;
    setState(() => _leaving = true);
    Navigator.of(context).pop(_savedSomething);
  }

  /// CLIENT FIX (2026-12-11, "draft not saved on back"): the web's
  /// `handleBack`. A new website or a draft is saved as a draft on the way
  /// out; a live website asks whether to save, discard or keep editing.
  Future<void> _handleBack() async {
    if (_saving) return;
    if (!_hasUnsavedChanges) {
      _leave();
      return;
    }
    // FocusScope.of(context).unfocus(); // left the field in the page's focus history, so it refocused (keyboard up) when the next picker/page closed
    FocusManager.instance.primaryFocus?.unfocus();

    if (_existingId == null || !_isPublished) {
      setState(() => _saving = true);
      try {
        await _save(asDraft: true);
        _isPublished = false;
        _savedSomething = true;
        _baseline = _signature();
        if (!mounted) return;
        AppSnackbar.success(context, 'Saved as a draft');
        _leave();
      } catch (e) {
        if (!mounted) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Could not save draft'),
            content: Text(_messageFor(e)),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Leave without saving')),
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep editing')),
            ],
          ),
        );
        if (leave == true) _leave();
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      return;
    }

    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save your changes?'),
        content: const Text('You have unsaved edits on your live wedding website.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop('discard'), child: const Text('Discard')),
          TextButton(onPressed: () => Navigator.of(ctx).pop('keep'), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.of(ctx).pop('save'), child: const Text('Save & go back')),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'discard') {
      _leave();
    } else if (choice == 'save') {
      await _submit();
    }
  }

  // ignore: unused_element
  Future<void> _submitOld() async {
    if (_weddingDate.text.trim().isEmpty) {
      AppSnackbar.warning(context, 'Please choose a wedding date.');
      return;
    }

    final draft = WeddingWebsiteDraft(
      template: _template,
      weddingDate: _weddingDate.text.trim(),
      brideName: _brideName.text.trim(),
      brideDescription: _brideDesc.text.trim(),
      brideImage: _brideImage,
      groomName: _groomName.text.trim(),
      groomDescription: _groomDesc.text.trim(),
      groomImage: _groomImage,
      sliderImages: List.of(_sliderImages),
      galleryImages: List.of(_galleryImages),
      loveStory: _loveStory.map((e) => e.toDraft()).toList(),
      weddingParty: _weddingParty.map((e) => e.toDraft()).toList(),
      whenWhere: _whenWhere.map((e) => e.toDraft()).toList(),
    );

    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await _api.updateWebsite(_existingId!, draft);
        if (mounted) AppSnackbar.success(context, 'Wedding website updated successfully!');
      } else {
        await _api.createWebsite(draft);
        if (mounted) AppSnackbar.success(context, 'Wedding website created successfully!');
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, AppErrorMessage.bodyFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: _leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppTopBar(title: _isEdit ? 'Edit Wedding Website' : 'Create Wedding Website'),
        // body: _initializing
        //     ? const AppLoader()
        //     : _loadError != null
        //     ? ErrorState(error: _loadError, onRetry: _load)
        //     : _buildForm(),
        // While a save runs (up to 2 minutes with photos) the form is
        // covered, so edits typed meanwhile can't be silently dropped.
        body: _initializing
            ? const AppLoader()
            : _loadError != null
            ? ErrorState(error: _loadError, onRetry: _load)
            : Stack(
                children: [
                  _buildForm(),
                  if (_saving) ...[
                    const ModalBarrier(dismissible: false, color: Colors.black26),
                    Center(
                      child: AppCard(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Text('Saving your website...', style: AppText.bodyStrong),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
        bottomNavigationBar: _initializing || _loadError != null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  // child: PremiumButton(
                  //   label: _isEdit ? 'Update Website' : 'Create Website',
                  //   isLoading: _saving,
                  //   onPressed: _submit,
                  // ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: OutlinedButton(
                          onPressed: _saving ? null : () => _submit(asDraft: true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(borderRadius: AppRadii.rMd),
                          ),
                          // child: const Text('Save draft', maxLines: 1, overflow: TextOverflow.ellipsis),
                          // Scales down instead of clipping at 320dp / 1.2x.
                          child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Save draft', maxLines: 1)),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        flex: 3,
                        child: PremiumButton(
                          label: _isEdit ? 'Save & Publish' : 'Create Website',
                          isLoading: _saving,
                          onPressed: () => _submit(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildForm() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxxl),
      children: [
        AppCard(
          child: Row(
            children: [
              const Icon(Icons.palette_outlined, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text('Template: ${_template.label}', style: AppText.bodyStrong)),
              if (_isEdit && !_isPublished)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: AppRadii.rSm,
                  ),
                  child: Text('Draft', style: AppText.caption.copyWith(color: AppColors.warning)),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        const SectionHeader(
          title: 'Wedding date',
          padding: EdgeInsets.only(bottom: AppSpacing.sm),
        ),
        AppTextField(
          controller: _weddingDate,
          hint: 'Select date',
          prefixIcon: Icons.calendar_today_outlined,
          readOnly: true,
          onTap: _pickWeddingDate,
          required: true,
        ),

        const SizedBox(height: AppSpacing.xl),
        const SectionHeader(
          title: 'Bride',
          padding: EdgeInsets.only(bottom: AppSpacing.sm),
        ),
        _personSection(
          nameLabel: "Bride's name",
          name: _brideName,
          description: _brideDesc,
          image: _brideImage,
          onPick: () async {
            final f = await _pickOne();
            if (f != null) setState(() => _brideImage = DraftImage.picked(f));
          },
        ),

        const SizedBox(height: AppSpacing.xl),
        const SectionHeader(
          title: 'Groom',
          padding: EdgeInsets.only(bottom: AppSpacing.sm),
        ),
        _personSection(
          nameLabel: "Groom's name",
          name: _groomName,
          description: _groomDesc,
          image: _groomImage,
          onPick: () async {
            final f = await _pickOne();
            if (f != null) setState(() => _groomImage = DraftImage.picked(f));
          },
        ),

        const SizedBox(height: AppSpacing.xl),
        _imageGridSection(
          title: 'Slider images',
          images: _sliderImages,
          onAdd: () async {
            final files = await _pickMany();
            setState(() => _sliderImages.addAll(files.map(DraftImage.picked)));
          },
          onRemove: (i) => setState(() => _sliderImages.removeAt(i)),
        ),

        const SizedBox(height: AppSpacing.xl),
        _entryListSection<_LoveStoryItem>(
          headerKey: const Key('wedding_website_form_love_story_header'),
          title: 'Our love story',
          items: _loveStory,
          onAdd: () => setState(() => _loveStory.add(_LoveStoryItem.empty())),
          onRemove: (i) => setState(() {
            _loveStory[i].dispose();
            _loveStory.removeAt(i);
          }),
          itemBuilder: (item) => Column(
            children: [
              AppTextField(controller: item.title, label: 'Title'),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                controller: item.date,
                label: 'Date',
                readOnly: true,
                prefixIcon: Icons.event_outlined,
                onTap: () => _pickEntryDate(item.date),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(controller: item.description, label: 'Description', maxLines: 3),
              const SizedBox(height: AppSpacing.sm),
              _entryImagePicker(
                image: item.image,
                onPick: () async {
                  final f = await _pickOne();
                  if (f != null) setState(() => item.image = DraftImage.picked(f));
                },
                onRemove: () => setState(() => item.image = const DraftImage()),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.xl),
        _entryListSection<_PartyItem>(
          headerKey: const Key('wedding_website_form_wedding_party_header'),
          title: 'Wedding party',
          items: _weddingParty,
          onAdd: () => setState(() => _weddingParty.add(_PartyItem.empty())),
          onRemove: (i) => setState(() {
            _weddingParty[i].dispose();
            _weddingParty.removeAt(i);
          }),
          itemBuilder: (item) => Column(
            children: [
              AppTextField(controller: item.name, label: 'Name'),
              const SizedBox(height: AppSpacing.sm),
              // CLIENT FIX (2026-12-11): "Relation" left couples unsure what
              // to type; the web's wording and example.
              // AppTextField(controller: item.relation, label: 'Relation'),
              AppTextField(
                controller: item.relation,
                label: 'Their role in the wedding',
                hint: "e.g. Best Man, Maid of Honour, Bride's sister",
              ),
              const SizedBox(height: AppSpacing.sm),
              _entryImagePicker(
                image: item.image,
                onPick: () async {
                  final f = await _pickOne();
                  if (f != null) setState(() => item.image = DraftImage.picked(f));
                },
                onRemove: () => setState(() => item.image = const DraftImage()),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.xl),
        _entryListSection<_WhenWhereItem>(
          headerKey: const Key('wedding_website_form_when_where_header'),
          // title: 'When & where',
          title: 'Event Flow (When, Where & Dress Code)',
          items: _whenWhere,
          onAdd: () => setState(() => _whenWhere.add(_WhenWhereItem.empty())),
          onRemove: (i) => setState(() {
            _whenWhere[i].dispose();
            _whenWhere.removeAt(i);
          }),
          itemBuilder: (item) => Column(
            children: [
              AppTextField(controller: item.title, label: 'Title (e.g. Ceremony)'),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(controller: item.location, label: 'Location'),
              const SizedBox(height: AppSpacing.sm),
              // The client wants the dress code to stand out, here and on the
              // website, so it sits in a tinted box with its own icon.
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.pinkSurface,
                  borderRadius: AppRadii.rMd,
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
                ),
                child: AppTextField(
                  controller: item.dressCode,
                  label: 'Dress Code (optional)',
                  hint: 'e.g. Traditional, Indo-Western, Floral',
                  prefixIcon: Icons.checkroom_rounded,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: item.date,
                      label: 'Date',
                      readOnly: true,
                      prefixIcon: Icons.event_outlined,
                      onTap: () => _pickEntryDate(item.date),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppTextField(
                      controller: item.time,
                      label: 'Time',
                      readOnly: true,
                      prefixIcon: Icons.schedule_outlined,
                      onTap: () => _pickEntryTime(item.time),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(controller: item.description, label: 'Description', maxLines: 3),
              const SizedBox(height: AppSpacing.sm),
              _entryImagePicker(
                image: item.image,
                onPick: () async {
                  final f = await _pickOne();
                  if (f != null) setState(() => item.image = DraftImage.picked(f));
                },
                onRemove: () => setState(() => item.image = const DraftImage()),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.xl),
        _imageGridSection(
          title: 'Gallery',
          images: _galleryImages,
          onAdd: () async {
            final files = await _pickMany();
            setState(() => _galleryImages.addAll(files.map(DraftImage.picked)));
          },
          onRemove: (i) => setState(() => _galleryImages.removeAt(i)),
        ),
      ],
    );
  }

  Widget _personSection({
    String nameLabel = 'Name',
    required TextEditingController name,
    required TextEditingController description,
    required DraftImage image,
    required VoidCallback onPick,
  }) {
    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              Pressable(
                onTap: onPick,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.pinkSurface,
                    image: image.file != null
                        ? DecorationImage(image: FileImage(image.file!), fit: BoxFit.cover)
                        : null,
                  ),
                  child: image.file == null && (image.existingUrl ?? '').isEmpty
                      ? const Icon(Icons.add_a_photo_outlined, color: AppColors.primary)
                      : image.file == null
                      ? ClipOval(child: NetworkImageWidget(url: image.existingUrl, width: 64, height: 64))
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text('Tap the photo to add or change it', style: AppText.caption)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          // AppTextField(controller: name, label: 'Name'),
          AppTextField(controller: name, label: nameLabel, required: true),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(controller: description, label: 'About', maxLines: 3),
        ],
      ),
    );
  }

  Widget _entryImagePicker({required DraftImage image, required VoidCallback onPick, VoidCallback? onRemove}) {
    return Row(
      children: [
        Pressable(
          onTap: onPick,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: AppRadii.rSm,
              color: AppColors.background,
              border: Border.all(color: AppColors.divider),
              image: image.file != null ? DecorationImage(image: FileImage(image.file!), fit: BoxFit.cover) : null,
            ),
            child: image.file == null && (image.existingUrl ?? '').isEmpty
                ? const Icon(Icons.add_photo_alternate_outlined, color: AppColors.textTertiary, size: 20)
                : image.file == null
                ? ClipRRect(
                    borderRadius: AppRadii.rSm,
                    child: NetworkImageWidget(url: image.existingUrl, width: 56, height: 56),
                  )
                : null,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        // Text('Photo (optional)', style: AppText.caption),
        Expanded(
          child: Text(
            image.isEmpty ? 'Photo (optional) · JPG, PNG or WEBP' : 'Tap the photo to change it',
            style: AppText.caption,
          ),
        ),
        // The web's "remove photo": without it a photo could only be
        // replaced, never taken off, short of deleting the whole entry.
        if (!image.isEmpty && onRemove != null) TextButton(onPressed: onRemove, child: const Text('Remove photo')),
      ],
    );
  }

  Widget _imageGridSection({
    required String title,
    required List<DraftImage> images,
    required VoidCallback onAdd,
    required void Function(int index) onRemove,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          actionLabel: 'Add',
          onAction: onAdd,
        ),
        if (images.isEmpty)
          Text('No images added yet.', style: AppText.caption)
        else
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (var i = 0; i < images.length; i++)
                Stack(
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        borderRadius: AppRadii.rSm,
                        color: AppColors.background,
                        image: images[i].file != null
                            ? DecorationImage(image: FileImage(images[i].file!), fit: BoxFit.cover)
                            : null,
                      ),
                      child: images[i].file == null
                          ? ClipRRect(
                              borderRadius: AppRadii.rSm,
                              child: NetworkImageWidget(url: images[i].existingUrl, width: 84, height: 84),
                            )
                          : null,
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: Pressable(
                        onTap: () => onRemove(i),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                          child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Widget _entryListSection<T>({
    required String title,
    required List<T> items,
    required VoidCallback onAdd,
    required void Function(int index) onRemove,
    required Widget Function(T item) itemBuilder,
    Key? headerKey,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          key: headerKey,
          title: title,
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          actionLabel: 'Add',
          onAction: onAdd,
        ),
        for (var i = 0; i < items.length; i++)
          AppCard(
            margin: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Pressable(
                    onTap: () => onRemove(i),
                    child: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                  ),
                ),
                itemBuilder(items[i]),
              ],
            ),
          ),
        if (items.isEmpty) Text('Nothing added yet.', style: AppText.caption),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Per-entry controller bundles
// ---------------------------------------------------------------------------

class _LoveStoryItem {
  _LoveStoryItem({String title = '', String date = '', String description = '', DraftImage? image})
    : title = TextEditingController(text: title),
      date = TextEditingController(text: date),
      description = TextEditingController(text: description),
      image = image ?? const DraftImage();

  final TextEditingController title;
  final TextEditingController date;
  final TextEditingController description;
  DraftImage image;

  factory _LoveStoryItem.empty() => _LoveStoryItem();

  factory _LoveStoryItem.from(LoveStoryDraft d) =>
      _LoveStoryItem(title: d.title, date: d.date, description: d.description, image: d.image);

  LoveStoryDraft toDraft() => LoveStoryDraft(
    title: title.text.trim(),
    date: date.text.trim(),
    description: description.text.trim(),
    image: image,
  );

  void dispose() {
    title.dispose();
    date.dispose();
    description.dispose();
  }
}

class _PartyItem {
  _PartyItem({String name = '', String relation = '', DraftImage? image})
    : name = TextEditingController(text: name),
      relation = TextEditingController(text: relation),
      image = image ?? const DraftImage();

  final TextEditingController name;
  final TextEditingController relation;
  DraftImage image;

  factory _PartyItem.empty() => _PartyItem();

  factory _PartyItem.from(WeddingPartyDraft d) => _PartyItem(name: d.name, relation: d.relation, image: d.image);

  WeddingPartyDraft toDraft() =>
      WeddingPartyDraft(name: name.text.trim(), relation: relation.text.trim(), image: image);

  void dispose() {
    name.dispose();
    relation.dispose();
  }
}

class _WhenWhereItem {
  _WhenWhereItem({
    String title = '',
    String location = '',
    String description = '',
    String date = '',
    String time = '',
    String dressCode = '',
    DraftImage? image,
  }) : title = TextEditingController(text: title),
       location = TextEditingController(text: location),
       dressCode = TextEditingController(text: dressCode),
       description = TextEditingController(text: description),
       date = TextEditingController(text: date),
       time = TextEditingController(text: time),
       image = image ?? const DraftImage();

  final TextEditingController title;
  final TextEditingController location;
  final TextEditingController description;
  final TextEditingController date;
  final TextEditingController time;
  final TextEditingController dressCode;
  DraftImage image;

  factory _WhenWhereItem.empty() => _WhenWhereItem();

  factory _WhenWhereItem.from(WhenWhereDraft d) => _WhenWhereItem(
    title: d.title,
    location: d.location,
    description: d.description,
    date: d.date,
    time: d.time,
    dressCode: d.dressCode,
    image: d.image,
  );

  WhenWhereDraft toDraft() => WhenWhereDraft(
    title: title.text.trim(),
    location: location.text.trim(),
    description: description.text.trim(),
    date: date.text.trim(),
    time: time.text.trim(),
    dressCode: dressCode.text.trim(),
    image: image,
  );

  void dispose() {
    title.dispose();
    location.dispose();
    description.dispose();
    date.dispose();
    time.dispose();
    dressCode.dispose();
  }
}
