import 'package:flutter/material.dart';

import '../services/notification_service.dart';
import '../services/prayer_service.dart';
import '../theme/app_theme.dart';
import 'test_adhan_screen.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const _prayerOrder = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];

  final PrayerService _service = PrayerService();

  bool _loading = true;
  bool _enabled = true;
  bool _syncing = false;
  bool _bypassSilent = false;
  bool _adhanAsAlarm = true;
  Map<String, bool> _preferences = {
    'Fajr': false,
    'Dhuhr': false,
    'Asr': false,
    'Maghrib': false,
    'Isha': false,
  };
  Map<String, bool> _vibrateOnlyPrefs = {
    'Fajr': false,
    'Dhuhr': false,
    'Asr': false,
    'Maghrib': false,
    'Isha': false,
  };
  PrayerData? _data;

  bool get _isBusy => _loading || _syncing;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final enabled = await NotificationService.areNotificationsEnabled();
    final prefs = await NotificationService.loadPrayerNotificationPreferences();
    final alertPrefs = await NotificationService.loadAdhanAlertPreferences();
    final vibratePrefs = await NotificationService.loadPrayerVibratePreferences();
    var dataLoaded = true;
    try {
      await _ensurePrayerData();
    } catch (error) {
      dataLoaded = false;
      debugPrint('Failed to refresh prayer times: $error');
    }
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _preferences = _buildPreferenceMap(prefs);
      _vibrateOnlyPrefs = _buildPreferenceMap(vibratePrefs);
      _bypassSilent = alertPrefs.bypassSilent;
      _adhanAsAlarm = alertPrefs.asAlarm;
      _loading = false;
    });
    if (!dataLoaded) {
      _showSnack(
        'Prayer times could not be refreshed; cached values will be used.',
      );
    }
  }

  Map<String, bool> _buildPreferenceMap(Map<String, bool> source) {
    return Map.fromEntries(
      _prayerOrder.map((key) => MapEntry(key, source[key] ?? false)),
    );
  }

  Future<void> _ensurePrayerData() async {
    if (_data != null) return;
    final settings = await _service.loadSettings();
    _data = await _service.fetchPrayerTimes(settings: settings);
  }

  Future<void> _toggleEnabled(bool value) async {
    setState(() {
      _syncing = true;
    });
    await NotificationService.setNotificationsEnabled(value);
    if (value) {
      try {
        await _ensurePrayerData();
        if (_data != null) {
          await NotificationService.syncPrayerNotifications(
            _data!,
            preferences: _preferences,
          );
        }
      } catch (error) {
        _showSnack('Unable to reschedule prayer notifications.');
        debugPrint('Failed to sync notifications: $error');
      }
    } else {
      await NotificationService.cancelAll();
    }
    if (!mounted) return;
    setState(() {
      _enabled = value;
      _syncing = false;
    });
  }

  Future<void> _togglePrayerNotification(String prayer, bool value) async {
    setState(() {
      _preferences[prayer] = value;
      _syncing = true;
    });
    await NotificationService.setPrayerNotificationEnabled(prayer, value);
    try {
      await _ensurePrayerData();
      if (_enabled && _data != null) {
        await NotificationService.syncPrayerNotifications(
          _data!,
          preferences: _preferences,
        );
      }
    } catch (error) {
      _showSnack('Unable to update $prayer reminder.');
      debugPrint('Toggle preference failed: $error');
    } finally {
      if (!mounted) return;
      setState(() {
        _syncing = false;
      });
    }
  }

  Future<void> _togglePrayerVibrateOnly(String prayer, bool value) async {
    _vibrateOnlyPrefs[prayer] = value;
    await NotificationService.setPrayerVibrateOnly(prayer, value);
    try {
      if (_enabled) {
        await _ensurePrayerData();
        await NotificationService.syncPrayerNotifications(
          _data!,
          preferences: _preferences,
        );
      }
    } catch (error) {
      _showSnack('Unable to update $prayer alert mode.');
      debugPrint('Vibrate-only update failed: $error');
    }
  }

  Widget _buildAlertToggleRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Switch(
            value: value,
            activeColor: AppColors.teal,
            onChanged: _isBusy ? null : onChanged,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _updateAlertSettings({
    bool? bypassSilent,
    bool? adhanAsAlarm,
  }) async {
    setState(() {
      _syncing = true;
    });
    if (bypassSilent != null) {
      _bypassSilent = bypassSilent;
      await NotificationService.setAdhanBypassSilent(bypassSilent);
    }
    if (adhanAsAlarm != null) {
      _adhanAsAlarm = adhanAsAlarm;
      await NotificationService.setAdhanAsAlarm(adhanAsAlarm);
    }
    try {
      await _ensurePrayerData();
      if (_enabled && _data != null) {
        await NotificationService.syncPrayerNotifications(
          _data!,
          preferences: _preferences,
        );
      }
    } catch (error) {
      _showSnack('Unable to update alert settings.');
      debugPrint('Alert settings update failed: $error');
    } finally {
      if (!mounted) return;
      setState(() {
        _syncing = false;
      });
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification Settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildCard(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable Azan push notifications'),
                    subtitle: const Text(
                      'Turn this off to stop all reminders. You can still preview the sound on the Salah tab.',
                      style: TextStyle(fontSize: 12),
                    ),
                    secondary: Icon(
                      _enabled ? Icons.volume_up : Icons.volume_off,
                      color: _enabled ? AppColors.teal : AppColors.inkMuted,
                    ),
                    value: _enabled,
                    onChanged: _isBusy
                        ? null
                        : (value) => _toggleEnabled(value),
                  ),
                ),
                const SizedBox(height: 12),
                _buildCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Alert behavior',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      _buildAlertToggleRow(
                        title: 'Bypass silent mode',
                        subtitle:
                            'Allow Adhan alerts to play even when the phone is silenced.',
                        value: _bypassSilent,
                        onChanged: (value) =>
                            _updateAlertSettings(bypassSilent: value),
                      ),
                      _buildAlertToggleRow(
                        title: 'Adhan alerts as alarm',
                        subtitle:
                            'Use Android alarm delivery for highest reliability (may show as next alarm on some devices).',
                        value: _adhanAsAlarm,
                        onChanged: (value) =>
                            _updateAlertSettings(adhanAsAlarm: value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Prayer reminders',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      if (_data == null)
                        const Text(
                          'Prayer times are unavailable. Cached values will be used for managing reminders.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ..._prayerOrder.map((prayer) {
                        final enabled = _preferences[prayer] ?? false;
                        final vibrateOnly =
                            _vibrateOnlyPrefs[prayer] ?? false;
                        final label = PrayerService.displayPrayerName(
                          prayer,
                          date: DateTime.now(),
                        );
                        return _PrayerReminderRow(
                          key: ValueKey('reminder_$prayer'),
                          label: label,
                          enabled: enabled,
                          vibrateOnly: vibrateOnly,
                          notificationsEnabled: _enabled,
                          isBusy: _isBusy,
                          onToggleEnabled: (value) =>
                              _togglePrayerNotification(prayer, value),
                          onToggleVibrate: (value) =>
                              _togglePrayerVibrateOnly(prayer, value),
                        );
                      }).toList(),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.timer),
                    title: const Text('Test Adhan'),
                    subtitle: const Text(
                      'Schedule a 1-minute test notification.',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TestAdhanScreen()),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _buildCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person),
                    title: const Text('Fine tune in Salah tab'),
                    subtitle: const Text(
                      'Change calculation settings, preview the Adhan, or update your location there.',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _PrayerReminderRow extends StatefulWidget {
  const _PrayerReminderRow({
    super.key,
    required this.label,
    required this.enabled,
    required this.vibrateOnly,
    required this.notificationsEnabled,
    required this.isBusy,
    required this.onToggleEnabled,
    required this.onToggleVibrate,
  });

  final String label;
  final bool enabled;
  final bool vibrateOnly;
  final bool notificationsEnabled;
  final bool isBusy;
  final ValueChanged<bool> onToggleEnabled;
  final ValueChanged<bool> onToggleVibrate;

  @override
  State<_PrayerReminderRow> createState() => _PrayerReminderRowState();
}

class _PrayerReminderRowState extends State<_PrayerReminderRow> {
  late bool _enabled;
  late bool _vibrateOnly;

  @override
  void initState() {
    super.initState();
    _enabled = widget.enabled;
    _vibrateOnly = widget.vibrateOnly;
  }

  @override
  void didUpdateWidget(covariant _PrayerReminderRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      _enabled = widget.enabled;
    }
    if (oldWidget.vibrateOnly != widget.vibrateOnly) {
      _vibrateOnly = widget.vibrateOnly;
    }
  }

  @override
  Widget build(BuildContext context) {
    final canInteract = widget.notificationsEnabled && !widget.isBusy;
    final vibrateColor = _vibrateOnly ? AppColors.white : AppColors.inkMuted;
    final vibrateBorder =
        _vibrateOnly ? AppColors.tealDark : AppColors.border;
    final vibrateFill =
        _vibrateOnly ? AppColors.teal : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              _enabled ? Icons.notifications_active : Icons.notifications_off,
              color: _enabled ? AppColors.teal : AppColors.inkMuted,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(widget.label)),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: canInteract
                  ? () {
                      final next = !_vibrateOnly;
                      setState(() {
                        _vibrateOnly = next;
                      });
                      if (next) {
                        NotificationService.vibrateFeedback(durationMs: 120);
                      }
                      widget.onToggleVibrate(next);
                    }
                  : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: vibrateFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: vibrateBorder, width: 1.4),
              ),
              child: Icon(
                Icons.vibration,
                size: 20,
                color: vibrateColor,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Switch(
            value: _enabled,
            activeColor: AppColors.teal,
            onChanged: canInteract
                ? (value) {
                    setState(() {
                      _enabled = value;
                    });
                    widget.onToggleEnabled(value);
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
