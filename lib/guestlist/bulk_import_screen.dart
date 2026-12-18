/// Bulk guest import — the app's version of the website's
/// `BulkImportModal.jsx`, with its three routes in:
///
///  * **File** — an .xlsx or .csv, read on the phone (the website reads it in
///    the browser) and posted as JSON to `/guestlist/bulk`.
///  * **Paste** — rows copied from a spreadsheet, CSV or tab separated.
///  * **Photo** — a picture of a written or printed list; the server reads the
///    names with its AI service (`/guestlist/import/photo`) and nothing is
///    saved until the couple has checked the rows and pressed Import.
///
/// All three land in the same preview, where rows can be corrected or
/// removed, and optionally all put into one group.
///
/// Pops with a success message (String) once guests have been saved.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/core.dart';
import 'guest_import_parser.dart';
import 'guestlist_import_api.dart';

const Color _pink = Color(0xFFED1173);
const Color _pinkSoft = Color(0xFFFFF0F6);
const Color _pinkBorder = Color(0xFFF9B6D6);

enum _Source { file, paste, photo }

class BulkImportScreen extends StatefulWidget {
  const BulkImportScreen({
    super.key,
    this.availableGroups = const [],
    this.api,
    this.initialSource,
  });

  /// The couple's groups (`GET /groups`), as `(id, name)`.
  final List<ImportGroupRef> availableGroups;

  final GuestImportApi? api;

  /// 'file', 'paste' or 'photo'. Defaults to file, as on the website.
  final String? initialSource;

  @override
  State<BulkImportScreen> createState() => _BulkImportScreenState();
}

class _BulkImportScreenState extends State<BulkImportScreen> {
  late final GuestImportApi _api = widget.api ?? GuestImportApi();
  final TextEditingController _pasteController = TextEditingController();

  late _Source _source = _Source.values.firstWhere(
    (s) => s.name == widget.initialSource,
    orElse: () => _Source.file,
  );

  String _fileName = '';
  String _photoName = '';
  Uint8List? _photoBytes;
  bool _readingFile = false;
  bool _readingPhoto = false;
  bool _submitting = false;

  /// Groups this screen already created, kept across retries so a failed
  /// import does not create "Pune" again on the next tap (review fix).
  final Map<String, String> _createdGroups = {};
  String? _error;

  List<ImportedGuest> _guests = [];
  int _droppedRows = 0;

  /// Group id every guest goes into, or null to use each row's own group.
  String? _assignAllGroupId;

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  void _applyResult(ImportParseResult result) {
    setState(() {
      _error = result.error;
      _guests = result.hasGuests ? List.of(result.guests) : [];
      _droppedRows = result.hasGuests ? result.droppedRows : 0;
    });
  }

  // ---------------------------------------------------------------- file
  Future<void> _pickFile() async {
    if (_readingFile) return;
    const group = XTypeGroup(
      label: 'Spreadsheets',
      extensions: ['xlsx', 'xls', 'csv'],
      mimeTypes: [
        'text/csv',
        'text/comma-separated-values',
        'application/csv',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-excel',
        // Some Android file providers label a .csv as plain text.
        'text/plain',
      ],
      uniformTypeIdentifiers: [
        'public.comma-separated-values-text',
        'org.openxmlformats.spreadsheetml.sheet',
        'com.microsoft.excel.xls',
        'public.plain-text',
      ],
    );

    XFile? file;
    try {
      file = await openFile(acceptedTypeGroups: [group]);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = "We couldn't open the file picker: $e");
      return;
    }
    if (file == null || !mounted) return;

    setState(() {
      _fileName = file!.name;
      _readingFile = true;
      _error = null;
    });
    try {
      final bytes = await file.readAsBytes();
      // final result = parseSpreadsheetGuests(
      //   bytes,
      //   file.name,
      //   groups: widget.availableGroups,
      // );
      // Big sheets are parsed off the UI thread so the screen doesn't freeze
      // (a 3000-row sheet took ~1 s on desktop).
      final name = file.name;
      final groups = widget.availableGroups;
      // final result = bytes.length > 200 * 1024
      //     ? await Isolate.run(() => parseSpreadsheetGuests(bytes, name, groups: groups))
      //     : parseSpreadsheetGuests(bytes, name, groups: groups);
      // Device test 2026-12-12: a 240 KB CSV always failed with "Failed to
      // read file". The closure above shared its context with this method's
      // setState closures, so Isolate.run tried to send the whole State
      // across and threw. The top-level helper captures only its arguments.
      final result = bytes.length > 200 * 1024
          ? await _parseSpreadsheetOffThread(bytes, name, groups)
          : parseSpreadsheetGuests(bytes, name, groups: groups);
      if (!mounted) return;
      _applyResult(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _guests = [];
        _error = 'Failed to read file. Please ensure it is a valid .xlsx or .csv file.';
      });
    } finally {
      if (mounted) setState(() => _readingFile = false);
    }
  }

  Future<void> _shareSample() async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/happywedz_guest_template.csv');
      await file.writeAsString(kGuestImportSampleCsv);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          text: 'HappyWedz guest list template',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      await Clipboard.setData(const ClipboardData(text: kGuestImportSampleCsv));
      if (!mounted) return;
      AppSnackbar.info(
        context,
        "Couldn't share the file, so the sample was copied to your clipboard.",
      );
    }
  }

  // ---------------------------------------------------------------- paste
  void _parsePasted() {
    // FocusScope.of(context).unfocus(); // left the field in the page's focus history, so it refocused (keyboard up) when the next picker/page closed
    FocusManager.instance.primaryFocus?.unfocus();
    _applyResult(parsePastedGuests(
      _pasteController.text,
      groups: widget.availableGroups,
    ));
  }

  // ---------------------------------------------------------------- photo
  Future<void> _pickPhoto(ImageSource source) async {
    if (_readingPhoto) return;
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: source,
        // Keeps a phone photo well under the server's 4 MB limit while
        // leaving handwriting legible.
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 85,
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.code.contains('access_denied')
          ? (source == ImageSource.camera
              ? 'Camera access is off for HappyWedz. Turn it on in Settings, or choose a photo from your gallery.'
              : 'Photo access is off for HappyWedz. Turn it on in Settings to choose a photo.')
          : (e.message ?? "We couldn't open the camera or gallery."));
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = "We couldn't open the camera or gallery.");
      return;
    }
    if (picked == null || !mounted) return;

    final Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = "We couldn't open that photo. Please try another one.");
      return;
    }
    if (!mounted) return;
    setState(() {
      _photoName = picked!.name;
      _photoBytes = bytes;
      _guests = [];
      _droppedRows = 0;
      _error = null;
      _readingPhoto = true;
    });

    try {
      final rows = await _api.readPhoto(bytes, picked.name);
      if (!mounted) return;
      _applyResult(processImportRows(rows, groups: widget.availableGroups));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _readingPhoto = false);
    }
  }

  // ---------------------------------------------------------------- rows
  Future<void> _editRow(ImportedGuest guest) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditRowDialog(guest: guest),
    );
    if (saved == true && mounted) setState(() {});
  }

  void _removeRow(ImportedGuest guest) {
    setState(() => _guests.remove(guest));
  }

  // ---------------------------------------------------------------- submit
  Future<void> _submit() async {
    if (_guests.isEmpty) {
      AppSnackbar.warning(context, 'Please upload or paste guests data first.');
      return;
    }
    setState(() => _submitting = true);

    try {
      final groupMap = <String, String>{
        for (final g in widget.availableGroups)
          if (g.name.trim().isNotEmpty && g.id.isNotEmpty)
            g.name.toLowerCase().trim(): g.id,
        ..._createdGroups,
      };
      ImportGroupRef? assignAll;
      if (_assignAllGroupId != null) {
        assignAll = widget.availableGroups.firstWhere(
          (g) => g.id == _assignAllGroupId,
          orElse: () => (id: _assignAllGroupId!, name: ''),
        );
      }

      // Groups named in the rows that do not exist yet are created first,
      // one by one, as the website does. A failure here is not fatal: the
      // guest keeps the name, just without a group id.
      for (final name in missingImportGroups(
        _guests,
        groupMap,
        assigningAllToOneGroup: assignAll != null,
      )) {
        final id = await _api.createGroup(name);
        if (id != null) {
          groupMap[name.toLowerCase()] = id;
          _createdGroups[name.toLowerCase()] = id;
        }
      }

      final payload = buildBulkImportPayload(
        _guests,
        groupIdsByLowerName: groupMap,
        assignAllTo: assignAll,
      );
      final result = await _api.bulkImport(payload);
      if (!mounted) return;

      final count = result.count;
      final skipped = result.skipped;
      if (result.failedIndexes.isNotEmpty) {
        // Keep only the rows that did not save, so a retry can't duplicate
        // the ones that did.
        final failed = [
          for (final i in result.failedIndexes)
            if (i >= 0 && i < _guests.length) _guests[i],
        ];
        setState(() {
          _guests = failed;
          _submitting = false;
        });
        AppSnackbar.warning(
          context,
          '$count guest${count == 1 ? ' was' : 's were'} imported, but ${failed.length} '
          "could not be saved. They are still listed below - tap Import to try them again.",
        );
        return;
      }
      final message =
          'Successfully imported $count guest${count == 1 ? '' : 's'} to your wedding guest list.'
          '${skipped > 0 ? ' $skipped row${skipped == 1 ? ' was' : 's were'} skipped - no name.' : ''}';
      Navigator.pop(context, message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      AppSnackbar.error(
        context,
        e is GuestListApiException ? e.message : 'An error occurred during import.',
        title: 'Import error',
      );
    }
  }

  // ---------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    final busy = _submitting || _readingPhoto || _readingFile;
    // No leaving mid-import: the request would carry on, the result would be
    // lost and a second import would save everyone twice (review fix).
    return PopScope<String>(
      canPop: !_submitting,
      child: _buildScaffold(busy),
    );
  }

  Widget _buildScaffold(bool busy) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        // Moments+ style pink bar (theme default was a white bar).
        backgroundColor: Colors.transparent,
        flexibleSpace: const BrandAppBarBackground(),
        title: const Text('Import guests'),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _submitting ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.pink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: busy || _guests.isEmpty ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Import ${_guests.length} Guest${_guests.length == 1 ? '' : 's'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const Text(
            'Add many guests at once from an Excel/CSV file, pasted rows, '
            'or a photo of a written list.',
            style: TextStyle(color: Colors.black54, height: 1.35),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<_Source>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _Source.file,
                  icon: Icon(Icons.table_chart_outlined, size: 18),
                  label: Text('File', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                ButtonSegment(
                  value: _Source.paste,
                  icon: Icon(Icons.content_paste, size: 18),
                  label: Text('Paste', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                ButtonSegment(
                  value: _Source.photo,
                  icon: Icon(Icons.photo_camera_outlined, size: 18),
                  label: Text('Photo', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
              selected: {_source},
              onSelectionChanged: busy
                  ? null
                  : (s) => setState(() {
                        _source = s.first;
                        _error = null;
                      }),
            ),
          ),
          const SizedBox(height: 14),
          switch (_source) {
            _Source.file => _fileSection(),
            _Source.paste => _pasteSection(),
            _Source.photo => _photoSection(),
          },
          if (_error != null) _errorBox(_error!),
          if (_guests.isNotEmpty) ..._preview(),
        ],
      ),
    );
  }

  Widget _panel({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _pinkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _fileSection() {
    return _panel(children: [
      const Icon(Icons.upload_file, color: _pink, size: 40),
      const SizedBox(height: 8),
      Text(
        _fileName.isEmpty ? 'Choose your Excel or CSV file' : 'Selected: $_fileName',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
      const SizedBox(height: 4),
      const Text(
        'Supports .xlsx and .csv files. Needs a "Name" column; Phone, Email, '
        'City/Group, Type, Menu, Companions, Seat and Status are read when present.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
      ),
      const SizedBox(height: 12),
      ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.pink,
          foregroundColor: Colors.white,
        ),
        onPressed: _readingFile || _submitting ? null : _pickFile,
        icon: _readingFile
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.folder_open, size: 18),
        label: Text(_fileName.isEmpty ? 'Choose file' : 'Change file'),
      ),
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: _pink),
        onPressed: _shareSample,
        icon: const Icon(Icons.download_outlined, size: 18),
        label: const Text('Get sample CSV'),
      ),
    ]);
  }

  Widget _pasteSection() {
    return _panel(children: [
      const Text(
        'Paste rows from Excel, Google Sheets or a CSV',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _pasteController,
        minLines: 5,
        maxLines: 10,
        keyboardType: TextInputType.multiline,
        decoration: InputDecoration(
          hintText: 'Name, Email, Phone, Group, Type, Menu, Companions\n'
              'Rahul Sharma, rahul@example.com, 9876543210, Groom Family, Adult, Veg, 1',
          hintMaxLines: 4,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'Header row is optional. Separate columns with commas or tabs.',
        style: TextStyle(fontSize: 12, color: Colors.black54),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: _pink,
          backgroundColor: _pinkSoft,
          side: const BorderSide(color: _pinkBorder),
        ),
        onPressed: _submitting ? null : _parsePasted,
        icon: const Icon(Icons.check, size: 18),
        label: const Text('Read pasted rows'),
      ),
    ]);
  }

  Widget _photoSection() {
    return _panel(children: [
      if (_readingPhoto) ...[
        const Center(child: CircularProgressIndicator(color: _pink)),
        const SizedBox(height: 12),
        const Text(
          'Reading the names off your photo…',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
        const SizedBox(height: 4),
        const Text(
          'This takes a few seconds.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ] else ...[
        const Icon(Icons.photo_camera_outlined, color: _pink, size: 40),
        const SizedBox(height: 8),
        Text(
          _photoName.isEmpty ? 'Photograph your guest list' : 'Selected: $_photoName',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
        const SizedBox(height: 4),
        const Text(
          'A diary page, a printed sheet or a screenshot. One page at a time, '
          'straight on and in good light. Up to 4 MB.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.pink,
                foregroundColor: Colors.white,
              ),
              onPressed: _submitting ? null : () => _pickPhoto(ImageSource.camera),
              icon: const Icon(Icons.photo_camera, size: 18),
              label: const Text('Take photo'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _pink,
                side: const BorderSide(color: _pinkBorder),
              ),
              onPressed: _submitting ? null : () => _pickPhoto(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: const Text('From gallery'),
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      const Text(
        'Names read off a photo are a starting point, not the final list — '
        'check every spelling and number below before importing (tap a row '
        'to correct it). The photo is read by our AI service and is not stored.',
        style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
      ),
      if (_photoBytes != null && !_readingPhoto) ...[
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            _photoBytes!,
            height: 220,
            fit: BoxFit.contain,
            semanticLabel: 'The guest list you photographed',
          ),
        ),
      ],
    ]);
  }

  Widget _errorBox(String message) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF5C2C2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: const TextStyle(color: Color(0xFFB42318))),
          ),
        ],
      ),
    );
  }

  List<Widget> _preview() {
    final groups = widget.availableGroups;
    final assignAllName = _assignAllGroupId == null
        ? null
        : groups
            .where((g) => g.id == _assignAllGroupId)
            .map((g) => g.name)
            .firstOrNull;

    return [
      const SizedBox(height: 18),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          const Text(
            'Guest preview',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: _pink,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_guests.length} Guests Ready',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      if (_droppedRows > 0) ...[
        const SizedBox(height: 6),
        Text(
          '$_droppedRows row${_droppedRows == 1 ? '' : 's'} skipped'
          '${_droppedRows == 1 ? ' - it has' : ' - they have'} no name',
          style: const TextStyle(fontSize: 12, color: Color(0xFFB45309)),
        ),
      ],
      if (groups.isNotEmpty) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _assignAllGroupId,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Assign all to group',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text(
                'Use file groups / No group',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final g in groups)
              DropdownMenuItem<String?>(
                value: g.id,
                child: Text(g.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _submitting
              ? null
              : (v) => setState(() => _assignAllGroupId = v),
        ),
      ],
      const SizedBox(height: 10),
      for (var i = 0; i < _guests.length; i++)
        _previewRow(i, _guests[i], assignAllName),
    ];
  }

  Widget _previewRow(int index, ImportedGuest g, String? assignAllName) {
    final group = assignAllName ??
        (g.city.isNotEmpty ? g.city : (g.groupName.isNotEmpty ? g.groupName : '—'));
    return Container(
      key: ValueKey(g.tempId),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _submitting ? null : () => _editRow(g),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(color: Color(0xFF94A3B8)),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      group,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _pink, fontWeight: FontWeight.w500),
                    ),
                    if (g.phoneNumber.isNotEmpty || g.email.isNotEmpty)
                      Text(
                        [g.phoneNumber, g.email].where((s) => s.isNotEmpty).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _pill(
                          g.type,
                          bg: g.type == 'Child' ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                          fg: g.type == 'Child' ? const Color(0xFF0369A1) : const Color(0xFF475569),
                        ),
                        _pill(
                          g.menu,
                          bg: g.menu == 'NonVeg' ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                          fg: g.menu == 'NonVeg' ? const Color(0xFFB91C1C) : const Color(0xFF15803D),
                        ),
                        if (g.companions > 0)
                          _pill('+${g.companions}',
                              bg: const Color(0xFFF1F5F9), fg: const Color(0xFF475569)),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove guest',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                onPressed: _submitting ? null : () => _removeRow(g),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, {required Color bg, required Color fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Correct a row before importing — mostly for names read off a photo.
/// Owns its controllers so they outlive the dialog's exit animation.
class _EditRowDialog extends StatefulWidget {
  const _EditRowDialog({required this.guest});
  final ImportedGuest guest;

  @override
  State<_EditRowDialog> createState() => _EditRowDialogState();
}

class _EditRowDialogState extends State<_EditRowDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.guest.name);
  late final TextEditingController _phone =
      TextEditingController(text: widget.guest.phoneNumber);
  late final TextEditingController _email =
      TextEditingController(text: widget.guest.email);
  String? _nameError;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Guest name is required.');
      return;
    }
    widget.guest
      ..name = name
      ..phoneNumber = _phone.text.trim()
      ..email = _email.text.trim();
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Check this guest'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Name', errorText: _nameError),
            ),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

/// Parses a big sheet on a background isolate. Top-level on purpose: a
/// closure created inside a State method can drag the State into the
/// isolate message and fail to send.
Future<ImportParseResult> _parseSpreadsheetOffThread(
  Uint8List bytes,
  String name,
  List<ImportGroupRef> groups,
) =>
    Isolate.run(() => parseSpreadsheetGuests(bytes, name, groups: groups));
