/// Ceremonies screen — the app's version of the website's `WeddingEvents.jsx`
/// panel: add, edit and remove the couple's ceremonies (Mehendi, Sangeet,
/// Reception…), see each one's headcount, and invite every guest to one in a
/// single tap. Who goes to what is set per guest in the edit form.
library;

import 'package:flutter/material.dart';

import '../core/core.dart';
import 'wedding_events_api.dart';

const Color _pink = Color(0xFFED1173);

class WeddingEventsScreen extends StatefulWidget {
  const WeddingEventsScreen({super.key, this.api});

  final WeddingEventsApi? api;

  @override
  State<WeddingEventsScreen> createState() => _WeddingEventsScreenState();
}

class _WeddingEventsScreenState extends State<WeddingEventsScreen> {
  late final WeddingEventsApi _api = widget.api ?? WeddingEventsApi();

  WeddingEventsSummary _summary = const WeddingEventsSummary();
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final summary = await _api.fetch();
      if (!mounted) return;
      setState(() => _summary = summary);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openForm([WeddingEvent? existing]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _EventFormSheet(api: _api, existing: existing),
    );
    if (saved == true && mounted) {
      AppSnackbar.success(
        context,
        existing == null ? 'Ceremony added.' : 'Ceremony updated.',
      );
      await _load();
    }
  }

  Future<void> _remove(WeddingEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${event.name}?'),
        // Said plainly, as on the website: "delete" next to a guest count
        // reads as though the guests go too.
        content: const Text(
          'The ceremony and its invitations go. Your guests stay on the list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove it'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final message = await _api.delete(event.id);
      if (!mounted) return;
      AppSnackbar.success(context, message ?? 'Ceremony removed.');
      await _load();
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.error(context, e.toString());
    }
  }

  Future<void> _inviteEveryone(WeddingEvent event) async {
    final total = _summary.totalGuests;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Invite everyone to ${event.name}?'),
        content: Text(
          'All $total guests on your list will be marked as invited. '
          'You can take people off afterwards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Invite everyone'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final message = await _api.inviteEveryone(event.id);
      if (!mounted) return;
      AppSnackbar.success(context, message ?? 'Everyone is invited.');
      await _load();
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.error(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        // Moments+ style pink bar (theme default was a white bar).
        backgroundColor: Colors.transparent,
        flexibleSpace: const BrandAppBarBackground(),
        title: const Text('Ceremonies'),
      ),
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: Colors.pink,
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text(
                'Add a ceremony',
                style: TextStyle(color: Colors.white),
              ),
            ),
      body: _loading
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Skeletons.listTiles(count: 4),
            )
          : _error != null
              ? ErrorState(
                  error: _error,
                  message: _error.toString(),
                  onRetry: _load,
                )
              : RefreshIndicator(
                  color: Colors.pink,
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    children: [
                      const Text(
                        'Most guests are not invited to everything. Say who '
                        'comes to what, and each ceremony gets its own '
                        'headcount for catering and seating.',
                        style: TextStyle(color: Colors.black54, height: 1.35),
                      ),
                      const SizedBox(height: 16),
                      if (_summary.events.isEmpty)
                        const EmptyState(
                          compact: true,
                          icon: Icons.event_outlined,
                          title: 'No ceremonies yet',
                          message:
                              'Add your mehendi, sangeet, wedding and reception, '
                              'then say who is invited to each.',
                        )
                      else
                        ..._summary.events.map(_eventCard),
                      if (_summary.events.isNotEmpty &&
                          _summary.unassignedGuests > 0)
                        _unassignedNote(),
                    ],
                  ),
                ),
    );
  }

  Widget _eventCard(WeddingEvent event) {
    final when = event.whenLine;
    final showNames = event.invitedPeople != event.invited;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  event.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Edit',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_outlined, color: _pink, size: 20),
                onPressed: () => _openForm(event),
              ),
              IconButton(
                tooltip: 'Remove',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline,
                    color: Colors.red, size: 20),
                onPressed: () => _remove(event),
              ),
            ],
          ),
          if (when.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 8),
              child: Text(
                when,
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                _count(
                  event.invitedPeople,
                  'people invited'
                  '${showNames ? ' (${event.invited} ${event.invited == 1 ? 'name' : 'names'})' : ''}',
                ),
                _count(event.attendingPeople, 'coming'),
              ],
            ),
          ),
          if (event.invited == 0) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _pink,
                side: const BorderSide(color: Color(0xFFF9B6D6)),
              ),
              onPressed: _summary.totalGuests == 0
                  ? null
                  : () => _inviteEveryone(event),
              icon: const Icon(Icons.group_add_outlined, size: 18),
              label: const Text('Invite everyone'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _count(int value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$value',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: _pink,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _unassignedNote() {
    final g = _summary.unassignedGuests;
    final p = _summary.unassignedPeople;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0F6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$g guest${g == 1 ? ' is' : 's are'} not in any ceremony yet '
        '($p ${p == 1 ? 'person' : 'people'}). They are in no headcount '
        'above — use the Ceremony filter on your guest list to find them.',
        style: const TextStyle(fontSize: 13, height: 1.35),
      ),
    );
  }
}

/// Add / edit form. Saves itself so the server's error shows inline, as on
/// the website, and pops `true` once saved.
class _EventFormSheet extends StatefulWidget {
  const _EventFormSheet({required this.api, this.existing});

  final WeddingEventsApi api;
  final WeddingEvent? existing;

  @override
  State<_EventFormSheet> createState() => _EventFormSheetState();
}

class _EventFormSheetState extends State<_EventFormSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _time =
      TextEditingController(text: widget.existing?.startTime ?? '');
  late final TextEditingController _venue =
      TextEditingController(text: widget.existing?.venue ?? '');
  late String _date = widget.existing?.eventDate ?? '';

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _time.dispose();
    _venue.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_date) ?? now;
    // The range always includes a date saved on the web, however old or far
    // ahead, or showDatePicker asserts on initialDate (review fix).
    var first = DateTime(now.year - 2);
    var last = DateTime(now.year + 10);
    if (initial.isBefore(first)) first = DateTime(initial.year, initial.month, initial.day);
    if (initial.isAfter(last)) last = DateTime(initial.year, initial.month, initial.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Give the ceremony a name, like Mehendi or Reception.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = WeddingEventsApi.eventBody(
      name: _name.text,
      eventDate: _date,
      startTime: _time.text,
      venue: _venue.text,
    );
    try {
      final existing = widget.existing;
      if (existing != null) {
        await widget.api.update(existing.id, body);
      } else {
        await widget.api.create(body);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    final parsedDate = DateTime.tryParse(_date);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.existing == null ? 'Add a ceremony' : 'Edit ceremony',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: widget.existing == null,
              textCapitalization: TextCapitalization.words,
              decoration:
                  _decoration('Name', hint: 'Mehendi, Sangeet, Reception…'),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _busy ? null : _pickDate,
              child: InputDecorator(
                decoration: _decoration('Date').copyWith(
                  suffixIcon: _date.isEmpty
                      ? const Icon(Icons.calendar_today_outlined, size: 18)
                      : IconButton(
                          tooltip: 'Clear date',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _date = ''),
                        ),
                ),
                child: Text(
                  parsedDate == null
                      ? 'No date yet'
                      : MaterialLocalizations.of(context)
                          .formatMediumDate(parsedDate),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: parsedDate == null ? Colors.black45 : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _time,
              decoration: _decoration('Time', hint: '7pm onwards, evening…'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _venue,
              textCapitalization: TextCapitalization.words,
              decoration: _decoration('Venue', hint: 'Nahata Lawns'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.pink,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            widget.existing == null ? 'Add ceremony' : 'Save changes',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
