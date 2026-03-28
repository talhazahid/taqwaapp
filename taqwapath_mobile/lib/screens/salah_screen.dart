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
  static const List<PrayerMethodOption> _methodOptions = [
    PrayerMethodOption(id: 0, label: 'Shia Ithna-Ashari (Jafari)'),
    PrayerMethodOption(id: 1, label: 'University of Islamic Sciences, Karachi'),
    PrayerMethodOption(id: 2, label: 'Islamic Society of North America (ISNA)'),
    PrayerMethodOption(id: 3, label: 'Muslim World League'),
    PrayerMethodOption(id: 4, label: 'Umm al-Qura University, Makkah'),
    PrayerMethodOption(id: 5, label: 'Egyptian General Authority of Survey'),
    PrayerMethodOption(
      id: 7,
      label: 'Institute of Geophysics, University of Tehran',
    ),
    PrayerMethodOption(id: 8, label: 'Gulf Region'),
    PrayerMethodOption(id: 9, label: 'Kuwait'),
    PrayerMethodOption(id: 10, label: 'Qatar'),
    PrayerMethodOption(id: 11, label: 'Majlis Ugama Islam Singapura'),
    PrayerMethodOption(id: 12, label: 'Union Organization Islamic de France'),
    PrayerMethodOption(id: 13, label: 'Diyanet Isleri Baskanligi, Turkey'),
    PrayerMethodOption(
      id: 14,
      label: 'Spiritual Administration of Muslims of Russia',
    ),
    PrayerMethodOption(id: 15, label: 'Moonsighting Committee Worldwide'),
    PrayerMethodOption(id: 16, label: 'Dubai (experimental)'),
    PrayerMethodOption(
      id: 17,
      label: 'Jabatan Kemajuan Islam Malaysia (JAKIM)',
    ),
    PrayerMethodOption(id: 18, label: 'Tunisia'),
    PrayerMethodOption(id: 19, label: 'Algeria'),
    PrayerMethodOption(id: 20, label: 'KEMENAG (Indonesia)'),
    PrayerMethodOption(id: 21, label: 'Morocco'),
    PrayerMethodOption(
      id: 22,
      label: 'Comunidade Islamica de Lisboa (Portugal)',
    ),
    PrayerMethodOption(id: 23, label: 'Jordan'),
    PrayerMethodOption(id: 99, label: 'Custom (advanced)'),
  ];

  final PrayerService _service = PrayerService();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _methodSettingsController =
      TextEditingController();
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
  Map<String, bool> _vibrateWithSound = {
    'Fajr': false,
    'Dhuhr': false,
    'Asr': false,
    'Maghrib': false,
    'Isha': false,
  };
  bool _notificationsEnabled =
      NotificationService.notificationsEnabledNotifier.value;
  String _adhanSoundKey = NotificationService.defaultAdhanSoundKey;
  final List<CityOption> _cities = [];
  final Map<String, CityOption> _cityLookup = {};
  bool _citiesLoaded = false;
  String? _selectedCountry;
  String _lastCityText = '';
  String _lastMethodSettings = '';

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
    _methodSettingsController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final settings = await _service.loadSettings();
    _cityController.text = settings.city;
    _methodSettingsController.text = settings.methodSettings ?? '';
    _lastMethodSettings = _methodSettingsController.text;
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
        if (name == null ||
            name.isEmpty ||
            country == null ||
            country.isEmpty) {
          continue;
        }
        final lat = double.tryParse(entry['lat']?.toString() ?? '');
        final lng = double.tryParse(entry['lng']?.toString() ?? '');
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
      if (_selectedCountry != null && controller.text.trim() != _lastCityText) {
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
    final vibratePrefs =
        await NotificationService.loadPrayerVibratePreferences();
    final notifications = _notifications.map((key, _) {
      // Default to true - all prayer notifications enabled by default
      final value = prefs.getBool('taqwa.notify.$key') ?? true;
      return MapEntry(key, value);
    });
    final vibrateWithSound = _vibrateWithSound.map((key, _) {
      final value = vibratePrefs[key] ?? false;
      return MapEntry(key, value);
    });
    if (!mounted) return;
    if (NotificationService.notificationsEnabledNotifier.value != enabled) {
      NotificationService.notificationsEnabledNotifier.value = enabled;
    }
    setState(() {
      _notificationsEnabled = enabled;
      _notifications = notifications;
      _vibrateWithSound = vibrateWithSound;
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

  Future<void> _applyCustomMethodSettings() async {
    final raw = _methodSettingsController.text.trim();
    if (raw != _methodSettingsController.text) {
      _methodSettingsController.text = raw;
    }
    if (raw == _lastMethodSettings) return;
    _lastMethodSettings = raw;
    final settings = (_settings ?? await _service.loadSettings()).copyWith(
      methodSettings: raw,
    );
    await _service.saveSettings(settings);
    if (settings.method == PrayerService.customMethodId) {
      await _refreshTimes(settings);
    }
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
    final methodSettingsText = settings.methodSettings ?? '';
    if (_methodSettingsController.text != methodSettingsText) {
      _methodSettingsController.text = methodSettingsText;
    }
    _lastMethodSettings = methodSettingsText;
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
    CityOption? resolved = selected ?? _cityLookup[typedCity.toLowerCase()];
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter a city.')));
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
      appBar: AppBar(title: const Text('Salah Timings')),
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
                  _buildViewToggle(),
                  const SizedBox(height: 16),
                  if (_viewIndex == 0) ...[
                    NextPrayerCard(loading: _loading, prayerData: _data),
                    const SizedBox(height: 16),
                    _buildPrayerChips(),
                    const SizedBox(height: 16),
                    _buildNotificationsCard(),
                  ] else ...[
                    _buildMonthlyList(),
                  ],
                  const SizedBox(height: 16),
                  _buildLocationCard(context),
                  const SizedBox(height: 16),
                  _buildSettingsCard(context),
                ],
              ),
            ),
    );
  }

  Widget _buildLocationCard(BuildContext context) {
    final cityAutocomplete = Autocomplete<CityOption>(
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
      fieldViewBuilder:
          (context, textEditingController, focusNode, onFieldSubmitted) {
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      option.country,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.inkMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => onSelected(option),
                  );
                },
              ),
            ),
          ),
        );
      },
    );

    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Location', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 380;
              if (compact) {
                return Column(
                  children: [
                    cityAutocomplete,
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _useLocation,
                        child: const Text(
                          'Use my location',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: cityAutocomplete),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _useLocation,
                      child: const Text(
                        'Use my location',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard(BuildContext context) {
    final methodValue = _settings?.method ?? PrayerService.defaultMethod;
    final schoolValue = _settings?.school ?? PrayerService.defaultSchool;
    final hasMethod = _methodOptions.any((option) => option.id == methodValue);
    final methodOptions = hasMethod
        ? _methodOptions
        : [
            ..._methodOptions,
            PrayerMethodOption(id: methodValue, label: 'Method $methodValue'),
          ];
    final isCustomMethod = methodValue == PrayerService.customMethodId;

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
              return Column(
                children: [
                  DropdownButtonFormField<int>(
                    value: methodValue,
                    decoration: const InputDecoration(labelText: 'Method'),
                    style: const TextStyle(fontSize: 12, color: AppColors.ink),
                    isDense: true,
                    isExpanded: true,
                    items: methodOptions
                        .map(
                          (option) => DropdownMenuItem(
                            value: option.id,
                            child: Text(
                              option.label,
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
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
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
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
                ],
              );
            },
          ),
          if (isCustomMethod) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _methodSettingsController,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Custom method settings',
                hintText: '18.5,3 min,90 min',
                helperText:
                    'Format: FajrAngle, Maghrib, Isha (use "min" for minutes).',
              ),
              onFieldSubmitted: (_) => _applyCustomMethodSettings(),
              onEditingComplete: _applyCustomMethodSettings,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _applyCustomMethodSettings,
                child: const Text('Apply'),
              ),
            ),
          ],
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

  Widget _buildPrayerChips() {
    if (_data == null) {
      return const SizedBox.shrink();
    }
    final entries = _data!.times.entries.toList();
    final moment = PrayerService.computeNextMoment(_data!.times);
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final isNext = moment.nextName == entry.key;
          final label = PrayerService.displayPrayerName(
            entry.key,
            date: entry.value,
          );
          return Container(
            constraints: const BoxConstraints(minWidth: 86, maxWidth: 118),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: isNext
                  ? AppColors.gold.withOpacity(0.2)
                  : AppColors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    PrayerService.formatTime(entry.value),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: isNext ? AppColors.goldStrong : AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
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
    final vibrateWithSound = _vibrateWithSound[prayer] ?? false;
    final canInteract = _notificationsEnabled;
    final vibrateColor = vibrateWithSound
        ? AppColors.white
        : AppColors.inkMuted;
    final vibrateBorder = vibrateWithSound
        ? AppColors.tealDark
        : AppColors.border;
    final vibrateFill = vibrateWithSound ? AppColors.teal : Colors.transparent;
    final label = PrayerService.displayPrayerName(prayer, date: DateTime.now());

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          IconButton(
            key: ValueKey('${prayer}_${isCurrentlyPlaying}'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            visualDensity: VisualDensity.compact,
            icon: Icon(isCurrentlyPlaying ? Icons.stop : Icons.volume_up),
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
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: canInteract
                ? () async {
                    await _togglePrayerVibration(prayer, !vibrateWithSound);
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
              child: Icon(Icons.vibration, size: 20, color: vibrateColor),
            ),
          ),
          const SizedBox(width: 6),
          Switch(
            value: enabled,
            activeColor: AppColors.teal,
            onChanged: canInteract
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

  Future<void> _togglePrayerVibration(String prayer, bool value) async {
    setState(() {
      _vibrateWithSound[prayer] = value;
    });
    if (value) {
      await NotificationService.vibrateFeedback(durationMs: 120);
    }
    await NotificationService.setPrayerVibrateOnly(prayer, value);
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

class PrayerMethodOption {
  const PrayerMethodOption({required this.id, required this.label});

  final int id;
  final String label;
}

class CityOption {
  CityOption({
    required this.city,
    required this.country,
    required this.latitude,
    required this.longitude,
  }) : cityLower = city.toLowerCase();

  final String city;
  final String country;
  final double latitude;
  final double longitude;
  final String cityLower;
}
