import 'package:flutter/material.dart';

import '../services/notification_service.dart';
import '../services/prayer_service.dart';
import '../theme/app_theme.dart';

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
  Map<String, bool> _preferences = {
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
                        return SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(prayer),
                          secondary: Icon(
                            enabled
                                ? Icons.notifications_active
                                : Icons.notifications_off,
                            color: enabled
                                ? AppColors.teal
                                : AppColors.inkMuted,
                          ),
                          value: enabled,
                          activeColor: AppColors.teal,
                          onChanged: (!_enabled || _isBusy)
                              ? null
                              : (value) =>
                                    _togglePrayerNotification(prayer, value),
                        );
                      }).toList(),
                    ],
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
