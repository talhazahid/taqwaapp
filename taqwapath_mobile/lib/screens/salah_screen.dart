import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/notification_service.dart';
import '../services/prayer_service.dart';
import '../services/widget_service.dart';
import '../theme/app_theme.dart';
import '../widgets/next_prayer_card.dart';

class SalahScreen extends StatefulWidget {
  const SalahScreen({super.key});

  @override
  State<SalahScreen> createState() => _SalahScreenState();
}

class _SalahScreenState extends State<SalahScreen> {
  final PrayerService _service = PrayerService();
  final TextEditingController _cityController = TextEditingController();
  TextEditingController? _autocompleteController;
  VoidCallback? _autocompleteListener;

  PrayerSettings? _settings;
  PrayerData? _data;
  bool _loading = true;
  int _viewIndex = 0;
  late final StreamSubscription<String?> _previewSubscription;
  String? _activePreviewPrayer;
  Map<String, bool> _notifications = {
    'Fajr': true,
    'Dhuhr': true,
    'Asr': true,
    'Maghrib': true,
    'Isha': true,
  };
  bool _notificationsEnabled =
      NotificationService.notificationsEnabledNotifier.value;
  String _adhanSoundKey = NotificationService.defaultAdhanSoundKey;
  final List<CityOption> _cities = [];
  final Map<String, CityOption> _cityLookup = {};
  bool _citiesLoaded = false;
  String? _selectedCountry;
  String _lastCityText = '';

  @override
  void initState() {
    super.initState();
    NotificationService.notificationsEnabledNotifier.addListener(
      _onNotificationsEnabledChanged,
    );
    _previewSubscription = NotificationService.previewKeyStream.listen((
      activeKey,
    ) {
      if (!mounted) return;
      setState(() {
        _activePreviewPrayer = activeKey;
      });
    });
    _loadCities();
    _init();
  }

  @override
  void dispose() {
    NotificationService.notificationsEnabledNotifier.removeListener(
      _onNotificationsEnabledChanged,
    );
    _previewSubscription.cancel();
    _detachAutocompleteController();
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final settings = await _service.loadSettings();
    _cityController.text = settings.city;
    _selectedCountry = settings.country;
    _lastCityText = settings.city;
    _syncCityField();
    await _loadNotificationPrefs();
    await _loadAdhanSound();
    final cached = await _service.loadCachedPrayerTimes(settings: settings);
    if (cached != null) {
      _applyPrayerData(settings, cached);
    }
    await _refreshTimes(settings, showLoading: _data == null);
  }

  Future<void> _loadCities() async {
    if (_citiesLoaded) return;
    try {
      final raw = await rootBundle.loadString('assets/data/cities.json');
      final payload = jsonDecode(raw);
      if (payload is! List) {
        return;
      }
      final List<CityOption> loaded = [];
      final Map<String, CityOption> lookup = {};
      for (final entry in payload) {
        if (entry is! Map) continue;
        final name = entry['name']?.toString().trim();
        final country = entry['country']?.toString().trim();
        if (name == null || name.isEmpty || country == null || country.isEmpty) {
          continue;
        }
        final lat =
            double.tryParse(entry['lat']?.toString() ?? '');
        final lng =
            double.tryParse(entry['lng']?.toString() ?? '');
        if (lat == null || lng == null) {
          continue;
        }
        final option = CityOption(
          city: name,
          country: country,
          latitude: lat,
          longitude: lng,
        );
        loaded.add(option);
        lookup.putIfAbsent(option.cityLower, () => option);
      }
      loaded.sort((a, b) {
        final cityCompare = a.cityLower.compareTo(b.cityLower);
        if (cityCompare != 0) return cityCompare;
        return a.country.toLowerCase().compareTo(b.country.toLowerCase());
      });
      if (!mounted) return;
      setState(() {
        _cities
          ..clear()
          ..addAll(loaded);
        _cityLookup
          ..clear()
          ..addAll(lookup);
        _citiesLoaded = true;
      });
    } catch (error) {
      debugPrint('Failed to load cities list: $error');
    }
  }

  void _attachAutocompleteController(TextEditingController controller) {
    if (_autocompleteController == controller) return;
    _detachAutocompleteController();
    _autocompleteController = controller;
    _autocompleteListener = () {
      if (_cityController.value != controller.value) {
        _cityController.value = controller.value;
      }
      if (_selectedCountry != null &&
          controller.text.trim() != _lastCityText) {
        _selectedCountry = null;
      }
    };
    controller.addListener(_autocompleteListener!);
    controller.value = _cityController.value;
  }

  void _detachAutocompleteController() {
    if (_autocompleteController != null && _autocompleteListener != null) {
      _autocompleteController!.removeListener(_autocompleteListener!);
    }
    _autocompleteController = null;
    _autocompleteListener = null;
  }

  void _syncCityField() {
    final controller = _autocompleteController;
    if (controller == null) return;
    if (controller.value != _cityController.value) {
      controller.value = _cityController.value;
    }
  }

  Future<void> _loadNotificationPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled =
        prefs.getBool(NotificationService.notificationsEnabledKey) ?? true;
    final notifications = _notifications.map((key, _) {
      // Default to true - all prayer notifications enabled by default
      final value = prefs.getBool('taqwa.notify.$key') ?? true;
      return MapEntry(key, value);
    });
    if (!mounted) return;
    if (NotificationService.notificationsEnabledNotifier.value != enabled) {
      NotificationService.notificationsEnabledNotifier.value = enabled;
    }
    setState(() {
      _notificationsEnabled = enabled;
      _notifications = notifications;
    });
  }

  void _onNotificationsEnabledChanged() {
    if (!mounted) return;
    final enabled = NotificationService.notificationsEnabledNotifier.value;
    if (enabled == _notificationsEnabled) return;
    setState(() {
      _notificationsEnabled = enabled;
    });
    if (enabled && _data != null) {
      _syncNotifications();
    }
  }

  Future<void> _loadAdhanSound() async {
    final key = await NotificationService.loadSelectedAdhanSound();
    if (!mounted) return;
    setState(() {
      _adhanSoundKey = key;
    });
  }

  Future<void> _refreshTimes(
    PrayerSettings settings, {
    bool showLoading = true,
  }) async {
    if (showLoading) {
      setState(() {
        _loading = true;
      });
    }
    try {
      final data = await _service.fetchPrayerTimes(settings: settings);
      _applyPrayerData(settings, data);
      await _syncNotifications();
      await WidgetService.updatePrayerWidget(data);
    } catch (error) {
      debugPrint('Failed to load prayer times: $error');
      final cached = await _service.loadCachedPrayerTimes(settings: settings);
      if (cached != null) {
        _applyPrayerData(settings, cached);
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to load prayer times.')),
      );
    }
  }

  void _applyPrayerData(PrayerSettings settings, PrayerData data) {
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _data = data;
      _loading = false;
    });
  }

  Future<void> _syncNotifications() async {
    if (!_notificationsEnabled) {
      await NotificationService.cancelAll();
      return;
    }
    if (_data == null) return;
    await NotificationService.syncPrayerNotifications(
      _data!,
      preferences: _notifications,
    );
  }

  Future<void> _useLocation() async {
    final permission = await _ensureLocationPermission();
    if (!permission) return;
    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    String? cityName;
    String? countryName;
    try {
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        cityName = place.locality?.trim();
        if (cityName == null || cityName!.isEmpty) {
          cityName = place.subAdministrativeArea?.trim();
        }
        countryName = place.country?.trim();
      }
    } catch (_) {
      // Ignore reverse geocoding errors.
    }
    final fallbackSettings = _settings ?? await _service.loadSettings();
    final resolvedCity = (cityName != null && cityName!.isNotEmpty)
        ? cityName!
        : 'Current location';
    final resolvedCountry = (countryName != null && countryName!.isNotEmpty)
        ? countryName!
        : fallbackSettings.country;
    _cityController.text = resolvedCity;
    _lastCityText = resolvedCity;
    _selectedCountry = resolvedCountry;
    _syncCityField();
    final settings = fallbackSettings.copyWith(
      city: resolvedCity,
      country: resolvedCountry,
      latitude: position.latitude,
      longitude: position.longitude,
    );
    await _service.saveSettings(settings);
    await _refreshTimes(settings);
  }

  Future<void> _updateByCity({CityOption? selected}) async {
    final typedCity = _cityController.text.trim();
    CityOption? resolved = selected ??
        _cityLookup[typedCity.toLowerCase()];
    if (resolved != null) {
      _cityController.text = resolved.city;
      _lastCityText = resolved.city;
      _selectedCountry = resolved.country;
      _syncCityField();
      final settings = (_settings ?? await _service.loadSettings()).copyWith(
        city: resolved.city,
        country: resolved.country,
        latitude: resolved.latitude,
        longitude: resolved.longitude,
      );
      await _service.saveSettings(settings);
      await _refreshTimes(settings);
      return;
    }

    final city = typedCity;
    if (city.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a city.')),
      );
      return;
    }
    final country = _selectedCountry?.trim();
    if (country == null || country.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a city from the list to choose a country.'),
        ),
      );
      return;
    }
    final settings = (_settings ?? await _service.loadSettings()).copyWith(
      city: city,
      country: country,
      latitude: null,
      longitude: null,
    );
    _selectedCountry = country;
    _lastCityText = city;
    await _service.saveSettings(settings);
    await _refreshTimes(settings);
  }

  Future<bool> _ensureLocationPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location services are disabled.')),
      );
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever ||
        permission == LocationPermission.denied) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location permission denied.')),
      );
      return false;
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Salah Timings'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                if (_settings != null) {
                  await _refreshTimes(_settings!);
                }
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildLocationCard(context),
                  const SizedBox(height: 16),
                  _buildSettingsCard(context),
                  const SizedBox(height: 16),
                  _buildViewToggle(),
                  const SizedBox(height: 16),
                  if (_viewIndex == 0) ...[
                    NextPrayerCard(loading: _loading, prayerData: _data),
                    const SizedBox(height: 16),
                    _buildPrayerGrid(),
                    const SizedBox(height: 16),
                    _buildNotificationsCard(),
                  ] else ...[
                    _buildMonthlyList(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildLocationCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Location', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Autocomplete<CityOption>(
                  optionsBuilder: (value) {
                    final query = value.text.trim().toLowerCase();
                    if (!_citiesLoaded || query.length < 2) {
                      return const Iterable<CityOption>.empty();
                    }
                    final matches = <CityOption>[];
                    for (final option in _cities) {
                      if (option.cityLower.startsWith(query)) {
                        matches.add(option);
                        if (matches.length >= 20) break;
                      }
                    }
                    return matches;
                  },
                  displayStringForOption: (option) => option.city,
                  onSelected: (option) {
                    _selectedCountry = option.country;
                    _lastCityText = option.city;
                    _updateByCity(selected: option);
                  },
                  fieldViewBuilder: (
                    context,
                    textEditingController,
                    focusNode,
                    onFieldSubmitted,
                  ) {
                    _attachAutocompleteController(textEditingController);
                    return TextField(
                      controller: textEditingController,
                      focusNode: focusNode,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        labelText: 'City',
                        hintText: _citiesLoaded
                            ? 'Type a city name'
                            : 'Loading cities...',
                      ),
                      onSubmitted: (_) => _updateByCity(),
                    );
                  },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        color: AppColors.white,
                        elevation: 4,
                        borderRadius: BorderRadius.circular(12),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            shrinkWrap: true,
                            itemCount: options.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final option = options.elementAt(index);
                              return ListTile(
                                dense: true,
                                title: Text(
                                  option.city,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                subtitle: Text(
                                  option.country,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.inkMuted,
                                  ),
                                ),
                                onTap: () => onSelected(option),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 56,
                child: ElevatedButton(
                  onPressed: _useLocation,
                  child: const Text('Use my location'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard(BuildContext context) {
    final methodValue = _settings?.method ?? 3;
    final schoolValue = _settings?.school ?? 1;

    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Calculation settings',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              return Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: methodValue,
                      decoration: const InputDecoration(labelText: 'Method'),
                      style: const TextStyle(fontSize: 12, color: AppColors.ink),
                      isDense: true,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                          value: 3,
                          child: Text(
                            'Muslim World League',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 2,
                          child: Text(
                            'ISNA',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 1,
                          child: Text(
                            'Karachi',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 4,
                          child: Text(
                            'Umm al-Qura',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 5,
                          child: Text(
                            'Egyptian',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 0,
                          child: Text(
                            'Jaffriya (Shia)',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: (value) async {
                        if (value == null) return;
                        final settings =
                            (_settings ?? await _service.loadSettings()).copyWith(
                              method: value,
                            );
                        await _service.saveSettings(settings);
                        await _refreshTimes(settings);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: schoolValue,
                      decoration: const InputDecoration(labelText: 'Madhab'),
                      style: const TextStyle(fontSize: 12, color: AppColors.ink),
                      isDense: true,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                          value: 1,
                          child: Text(
                            'Hanafi',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 0,
                          child: Text(
                            'Shafi',
                            style: TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: (value) async {
                        if (value == null) return;
                        final settings =
                            (_settings ?? await _service.loadSettings()).copyWith(
                              school: value,
                            );
                        await _service.saveSettings(settings);
                        await _refreshTimes(settings);
                      },
                    ),
                  ),
                ],
              );
            },
          ),
          if (_data != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Timezone: ${_data!.timezone}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildViewToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          Expanded(child: _toggleButton('Today', 0)),
          Expanded(child: _toggleButton('Month', 1)),
        ],
      ),
    );
  }

  Widget _toggleButton(String label, int index) {
    final selected = _viewIndex == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _viewIndex = index;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.teal.withOpacity(0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.tealDark : AppColors.inkMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrayerGrid() {
    if (_data == null) return const SizedBox.shrink();
    final entries = _data!.times.entries.toList();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: entries.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1,
      ),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final isNext =
            PrayerService.computeNextMoment(_data!.times).nextName == entry.key;
        return _buildCard(
          decoration: BoxDecoration(
            color: isNext ? AppColors.gold.withOpacity(0.18) : AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                entry.key,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                PrayerService.formatTime(entry.value),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNotificationsCard() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Notifications',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _adhanSoundKey,
            decoration: const InputDecoration(labelText: 'Adhan sound'),
            style: const TextStyle(fontSize: 12, color: AppColors.ink),
            isDense: true,
            items: NotificationService.adhanSounds
                .map(
                  (sound) => DropdownMenuItem(
                    value: sound.key,
                    child: Text(
                      sound.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) async {
              if (value == null) return;
              setState(() {
                _adhanSoundKey = value;
              });
              await NotificationService.saveSelectedAdhanSound(value);
              await _syncNotifications();
            },
          ),
          const SizedBox(height: 8),
          ..._notifications.entries.map(
            (entry) => _buildPrayerNotificationRow(entry.key, entry.value),
          ),
        ],
      ),
    );
  }

  Widget _buildPrayerNotificationRow(String prayer, bool enabled) {
    final isCurrentlyPlaying = _activePreviewPrayer == prayer;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          IconButton(
            key: ValueKey('${prayer}_${isCurrentlyPlaying}'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              isCurrentlyPlaying ? Icons.stop : Icons.volume_up,
            ),
            color: AppColors.tealDark,
            tooltip: isCurrentlyPlaying
                ? 'Stop adhan preview'
                : 'Play adhan preview',
            onPressed: isCurrentlyPlaying
                ? () async {
                    await NotificationService.stopPreviewAdhanSound();
                  }
                : () async {
                    await NotificationService.previewAdhanSound(
                      _adhanSoundKey,
                      previewId: prayer,
                    );
                  },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(prayer, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Switch(
            value: enabled,
            activeColor: AppColors.teal,
            onChanged: _notificationsEnabled
                ? (value) => _togglePrayerNotification(prayer, value)
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _togglePrayerNotification(String key, bool value) async {
    if (value) {
      await NotificationService.ensureInitialized(requestPermissions: true);
    }
    setState(() {
      _notifications[key] = value;
    });
    await NotificationService.setPrayerNotificationEnabled(key, value);
    await _syncNotifications();
  }

  Widget _buildMonthlyList() {
    if (_data == null) return const SizedBox.shrink();
    const order = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
    const abbreviations = {
      'Fajr': 'Fjr',
      'Dhuhr': 'Dhr',
      'Asr': 'Asr',
      'Maghrib': 'Mgr',
      'Isha': 'Ish',
    };
    final days = _data!.monthly;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: days.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.6,
      ),
      itemBuilder: (context, index) {
        final day = days[index];
        final parts = day.dateLabel.split(' ');
        final dayNumber = parts.isNotEmpty ? parts.first : day.dateLabel;
        final monthLabel = parts.length > 1 ? parts[1] : '';
        final timeWidgets = <Widget>[];
        for (final name in order) {
          final time = day.times[name] ?? '--';
          final label = abbreviations[name] ?? name;
          timeWidgets.add(
            Text(
              '$label $time',
              style: const TextStyle(fontSize: 9, color: AppColors.ink),
            ),
          );
          timeWidgets.add(const SizedBox(height: 3));
        }
        if (timeWidgets.isNotEmpty) {
          timeWidgets.removeLast();
        }
        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dayNumber,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              if (monthLabel.isNotEmpty)
                Text(
                  monthLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.inkMuted,
                  ),
                ),
              const SizedBox(height: 6),
              ...timeWidgets,
            ],
          ),
        );
      },
    );
  }

  Widget _buildCard({required Widget child, BoxDecoration? decoration}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration:
          decoration ??
          BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
      child: child,
    );
  }
}

class CityOption {
  CityOption({
    required this.city,
    required this.country,
    required this.latitude,
    required this.longitude,
  })
      : cityLower = city.toLowerCase();

  final String city;
  final String country;
  final double latitude;
  final double longitude;
  final String cityLower;
}
