import 'package:flutter/material.dart';

import '../core/core.dart';
import 'notification_api.dart';
import 'push_service.dart';

/// Per-category on/off (`GET` / `PUT /notifications/settings`). `account` is
/// locked on; `offers` starts off (opt-in). Quiet hours are fixed by the
/// backend and only explained here.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key, this.api});

  final NotificationApi? api;

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  late final NotificationApi _api = widget.api ?? PushService.instance.api;

  NotificationSettings? _settings;
  Object? _error;
  final Set<String> _saving = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final s = await _api.fetchSettings();
      if (mounted) setState(() => _settings = s);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _toggle(NotificationCategory c, bool on) async {
    setState(() => _saving.add(c.key));
    try {
      final s = await _api.updateSettings({c.key: on});
      if (mounted) setState(() => _settings = s);
    } catch (_) {
      if (mounted) AppSnackbar.error(context, 'Could not save. Try again.');
    } finally {
      if (mounted) setState(() => _saving.remove(c.key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const AppTopBar(title: 'Notification settings'),
      body: s == null
          ? (_error != null
              ? ErrorState(error: _error, onRetry: _load)
              : const AppLoader())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Text(
                  'Choose what HappyWedz can notify you about.',
                  style: AppText.bodySm,
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  padding: EdgeInsets.zero,
                  // The card paints a background, so the switch rows need
                  // their own Material for ink and tile colours.
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                    children: [
                      for (final c in s.categories)
                        SwitchListTile.adaptive(
                          key: ValueKey('notifSetting.${c.key}'),
                          title: Text(c.label, style: AppText.body),
                          subtitle: c.locked
                              ? Text('Always on', style: AppText.caption)
                              : null,
                          value: c.enabled,
                          activeThumbColor: AppColors.primary,
                          onChanged: c.locked || _saving.contains(c.key)
                              ? null
                              : (on) => _toggle(c, on),
                        ),
                    ],
                    ),
                  ),
                ),
                if (s.quietHoursNote.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.bedtime_outlined,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Quiet hours ${s.quietStart}–${s.quietEnd}: '
                          '${s.quietHoursNote}',
                          style: AppText.caption,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}
