import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/prayer_service.dart';
import '../theme/app_theme.dart';
import 'salah_screen.dart';

class QiblaCompassScreen extends StatefulWidget {
  const QiblaCompassScreen({super.key});

  @override
  State<QiblaCompassScreen> createState() => _QiblaCompassScreenState();
}

class _QiblaCompassScreenState extends State<QiblaCompassScreen> {
  static const _prefQiblaLat = 'taqwa.qibla.lat';
  static const _prefQiblaLng = 'taqwa.qibla.lng';
  static const _prefQiblaLabel = 'taqwa.qibla.label';
  static const _prefQiblaSource = 'taqwa.qibla.source';
  static const _prefQiblaAccuracy = 'taqwa.qibla.accuracy';

  static const _sourceSalah = 'Salah location';
  static const _sourceCity = 'Selected city';
  static const _sourceGps = 'GPS';
  static const _sourceManual = 'Manual coordinates';

  bool _loading = true;
  bool _openingPicker = false;
  String? _error;
  double? _latitude;
  double? _longitude;
  String? _locationLabel;
  String? _locationSource;
  double? _accuracyMeters;
  double? _qiblaBearing;
  final PrayerService _prayerService = PrayerService();
  final List<_CityOption> _cities = [];
  bool _citiesLoaded = false;

  bool get _hasOverride =>
      _locationSource != null && _locationSource != _sourceSalah;

  @override
  void initState() {
    super.initState();
    _loadSavedLocation();
    _loadCities();
  }

  Future<void> _loadSavedLocation() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefLat = prefs.getDouble(_prefQiblaLat);
      final prefLng = prefs.getDouble(_prefQiblaLng);
      final prefSource = prefs.getString(_prefQiblaSource);
      final prefLabel = prefs.getString(_prefQiblaLabel) ?? 'Saved location';
      final prefAccuracy = prefs.getDouble(_prefQiblaAccuracy);

      final settings = await _prayerService.loadSettings();
      final cityLabel = _sanitizeCityName(settings.city);
      final labelCity = cityLabel.isNotEmpty ? cityLabel : settings.city;
      final labelWithCountry = '$labelCity, ${settings.country}';

      if (prefLat != null && prefLng != null &&
          (prefSource == _sourceCity || prefSource == _sourceManual)) {
        _applyCoordinates(
          latitude: prefLat,
          longitude: prefLng,
          label: prefLabel,
          source: prefSource ?? _sourceManual,
          accuracy: prefAccuracy,
          persist: false,
        );
        return;
      }

      final lookup = await _lookupCityCoordinates(
        city: settings.city,
        country: settings.country,
      );
      if (lookup != null) {
        _applyCoordinates(
          latitude: lookup.latitude,
          longitude: lookup.longitude,
          label: labelWithCountry,
          source: _sourceSalah,
          persist: false,
        );
        return;
      }

      if (settings.latitude != null && settings.longitude != null) {
        _applyCoordinates(
          latitude: settings.latitude!,
          longitude: settings.longitude!,
          label: labelWithCountry,
          source: _sourceSalah,
          persist: false,
        );
        return;
      }

      if (prefLat != null && prefLng != null) {
        _applyCoordinates(
          latitude: prefLat,
          longitude: prefLng,
          label: prefLabel,
          source: prefSource ?? _sourceManual,
          accuracy: prefAccuracy,
          persist: false,
        );
        return;
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _loading = false;
      _error =
          'Set your city in Salah Timings or pick a city to calculate Qibla.';
    });
  }

  Future<void> _useDeviceLocation() async {
    final permitted = await _ensureLocationPermission();
    if (!permitted) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Location permission was denied.';
      });
      return;
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      _applyCoordinates(
        latitude: position.latitude,
        longitude: position.longitude,
        label: 'Current location',
        source: _sourceGps,
        accuracy: position.accuracy,
        persist: false,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unable to determine your location.';
      });
    }
  }

  void _applyCoordinates({
    required double latitude,
    required double longitude,
    required String label,
    required String source,
    double? accuracy,
    required bool persist,
  }) {
    final bearing = _calculateQiblaBearing(latitude, longitude);
    if (!mounted) return;
    setState(() {
      _latitude = latitude;
      _longitude = longitude;
      _locationLabel = label;
      _locationSource = source;
      _accuracyMeters = accuracy;
      _qiblaBearing = bearing;
      _loading = false;
      _error = null;
    });
    if (persist) {
      _persistQiblaLocation(
        latitude: latitude,
        longitude: longitude,
        label: label,
        source: source,
        accuracy: accuracy,
      );
    }
  }

  Future<void> _persistQiblaLocation({
    required double latitude,
    required double longitude,
    required String label,
    required String source,
    double? accuracy,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefQiblaLat, latitude);
    await prefs.setDouble(_prefQiblaLng, longitude);
    await prefs.setString(_prefQiblaLabel, label);
    await prefs.setString(_prefQiblaSource, source);
    if (accuracy != null) {
      await prefs.setDouble(_prefQiblaAccuracy, accuracy);
    } else {
      await prefs.remove(_prefQiblaAccuracy);
    }
  }

  Future<void> _clearQiblaOverride() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefQiblaLat);
    await prefs.remove(_prefQiblaLng);
    await prefs.remove(_prefQiblaLabel);
    await prefs.remove(_prefQiblaSource);
    await prefs.remove(_prefQiblaAccuracy);
  }

  Future<void> _useSalahLocation() async {
    await _clearQiblaOverride();
    await _loadSavedLocation();
  }

  Future<bool> _ensureLocationPermission() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    return permission != LocationPermission.denied &&
        permission != LocationPermission.deniedForever;
  }

  bool _looksGarbled(String value) {
    return value.contains('\u00C3') ||
        value.contains('\u00C2') ||
        value.contains('\uFFFD');
  }

  String _fixEncoding(String value) {
    if (!_looksGarbled(value)) return value;
    try {
      final decoded = utf8.decode(latin1.encode(value));
      if (!_looksGarbled(decoded)) {
        return decoded;
      }
    } catch (_) {}
    return value;
  }

  String _sanitizeCityName(String value) {
    var name = value.trim();
    name = _fixEncoding(name);
    name = name.replaceAll(RegExp(r'\s+'), ' ');
    final cleaned = name.replaceFirst(
      RegExp(r'^[^\p{L}]+', unicode: true),
      '',
    );
    if (cleaned.isNotEmpty) {
      name = cleaned;
    }
    if (name.isEmpty) return '';
    if (name == name.toLowerCase()) {
      name = name[0].toUpperCase() + name.substring(1);
    }
    return name;
  }

  String _normalizeKey(String value) {
    final lower = value.toLowerCase();
    return lower.replaceAll(
      RegExp(r'[^\p{L}0-9]+', unicode: true),
      '',
    );
  }

  Future<void> _loadCities() async {
    if (_citiesLoaded) return;
    try {
      final raw = await rootBundle.loadString('assets/data/cities.json');
      final payload = jsonDecode(raw);
      if (payload is! List) {
        return;
      }
      final List<_CityOption> loaded = [];
      for (final entry in payload) {
        if (entry is! Map) continue;
        final rawName = entry['name']?.toString();
        final country = entry['country']?.toString().trim();
        if (rawName == null || rawName.trim().isEmpty || country == null || country.isEmpty) {
          continue;
        }
        final name = _sanitizeCityName(rawName);
        if (name.isEmpty) {
          continue;
        }
        final lat = double.tryParse(entry['lat']?.toString() ?? '');
        final lng = double.tryParse(entry['lng']?.toString() ?? '');
        if (lat == null || lng == null) {
          continue;
        }
        loaded.add(
          _CityOption(
            city: name,
            country: country,
            latitude: lat,
            longitude: lng,
            key: _normalizeKey(name),
            countryKey: _normalizeKey(country),
          ),
        );
      }
      loaded.sort((a, b) {
        final cityCompare = a.key.compareTo(b.key);
        if (cityCompare != 0) return cityCompare;
        return a.countryKey.compareTo(b.countryKey);
      });
      if (!mounted) return;
      setState(() {
        _cities
          ..clear()
          ..addAll(loaded);
        _citiesLoaded = true;
      });
    } catch (_) {}
  }


  Future<_CityOption?> _lookupCityCoordinates({
    required String city,
    required String country,
  }) async {
    await _loadCities();
    if (!_citiesLoaded) return null;
    final cityKey = _normalizeKey(city);
    final countryKey = _normalizeKey(country);
    _CityOption? fallback;
    var fallbackMatches = 0;
    for (final option in _cities) {
      if (option.key != cityKey) {
        continue;
      }
      if (option.countryKey == countryKey) {
        return option;
      }
      fallbackMatches += 1;
      fallback = option;
    }
    if (fallbackMatches == 1) {
      return fallback;
    }
    return null;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openCityPicker() async {
    if (_openingPicker) return;
    _openingPicker = true;
    try {
      await _loadCities();
      if (!mounted || !_citiesLoaded) return;
      final controller = TextEditingController();
      await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final query = _normalizeKey(controller.text.trim());
            final matches = query.length < 2
                ? _cities.take(30).toList()
                : _cities
                    .where(
                      (option) => option.key.startsWith(query) ||
                          option.countryKey.startsWith(query),
                    )
                    .take(50)
                    .toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Pick city',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        labelText: 'Search city',
                        hintText: 'Type at least 2 letters',
                      ),
                      onChanged: (_) => setSheetState(() {}),
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: matches.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final option = matches[index];
                          return ListTile(
                            title: Text(option.city),
                            subtitle: Text(
                              option.country,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.inkMuted,
                              ),
                            ),
                            onTap: () {
                              Navigator.of(context).pop();
                              _applyCoordinates(
                                latitude: option.latitude,
                                longitude: option.longitude,
                                label: option.label,
                                source: _sourceCity,
                                persist: true,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    } finally {
      _openingPicker = false;
    }
  }

  Future<void> _openManualEntry() async {
    final latController = TextEditingController();
    final lngController = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Enter coordinates'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: latController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Latitude',
                    hintText: 'Example: 24.8607',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: lngController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Longitude',
                    hintText: 'Example: 67.0011',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final lat = double.tryParse(latController.text.trim());
                final lng = double.tryParse(lngController.text.trim());
                if (lat == null || lat < -90 || lat > 90) {
                  _showSnack('Enter a valid latitude between -90 and 90.');
                  return;
                }
                if (lng == null || lng < -180 || lng > 180) {
                  _showSnack('Enter a valid longitude between -180 and 180.');
                  return;
                }
                Navigator.of(context).pop();
                _applyCoordinates(
                  latitude: lat,
                  longitude: lng,
                  label: 'Manual coordinates',
                  source: _sourceManual,
                  persist: true,
                );
              },
              child: const Text('Use'),
            ),
          ],
        );
      },
    );
  }

  double _calculateQiblaBearing(double latitude, double longitude) {
    const kaabaLat = 21.4225;
    const kaabaLon = 39.8262;
    final phi1 = _toRadians(latitude);
    final phi2 = _toRadians(kaabaLat);
    final delta = _toRadians(kaabaLon - longitude);

    final y = sin(delta) * cos(phi2);
    final x = cos(phi1) * sin(phi2) -
        sin(phi1) * cos(phi2) * cos(delta);
    final bearing = _toDegrees(atan2(y, x));
    return _normalizeAngle(bearing);
  }

  double _normalizeAngle(double angle) {
    final normalized = angle % 360;
    return normalized < 0 ? normalized + 360 : normalized;
  }

  double _toRadians(double degrees) => degrees * pi / 180;

  double _toDegrees(double radians) => radians * 180 / pi;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Qibla Compass'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildLocationCard(context),
          const SizedBox(height: 16),
          _buildCompassSection(context),
        ],
      ),
    );
  }

  Widget _buildLocationCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Location', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            _locationLabel ?? 'Current location',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openingPicker ? null : _openCityPicker,
                  icon: const Icon(Icons.location_city),
                  label: const Text('Pick city'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _loading
                      ? null
                      : () async {
                          setState(() {
                            _loading = true;
                            _error = null;
                          });
                          await _useDeviceLocation();
                        },
                  icon: const Icon(Icons.my_location),
                  label: const Text('Use GPS'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompassSection(BuildContext context) {
    if (_loading) {
      return _buildCard(
        child: const SizedBox(
          height: 280,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_error != null) {
      return _buildCard(
        child: Column(
          children: [
            Text(
              'Set a location to show the Qibla compass.',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (_qiblaBearing == null) {
      return _buildCard(
        child: const SizedBox(
          height: 280,
          child: Center(child: Text('Qibla bearing unavailable.')),
        ),
      );
    }

    return _buildCard(
      child: Column(
        children: [
          StreamBuilder<CompassEvent>(
            stream: FlutterCompass.events,
            builder: (context, snapshot) {
              final heading = snapshot.data?.heading;
              if (heading == null) {
                return _buildCompassPlaceholder(context);
              }
              final qiblaDirection =
                  _normalizeAngle(_qiblaBearing! - heading);
              return Column(
                children: [
                  QiblaCompassDial(
                    heading: heading,
                    qiblaDirection: qiblaDirection,
                  ),
                  const SizedBox(height: 16),
                  const SizedBox(height: 4),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            'Move your phone in a figure-8 if the compass feels off.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildCompassPlaceholder(BuildContext context) {
    return SizedBox(
      height: 280,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.explore, size: 48, color: AppColors.teal),
          const SizedBox(height: 12),
          Text(
            'Calibrating compass...',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }


  Widget _buildInfoTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.inkMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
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
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class QiblaCompassDial extends StatelessWidget {
  const QiblaCompassDial({
    super.key,
    required this.heading,
    required this.qiblaDirection,
  });

  final double heading;
  final double qiblaDirection;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = min(constraints.maxWidth, 320.0);
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              _CompassBezel(size: size),
              _CompassInnerRing(size: size),
              _CompassFace(
                size: size,
                heading: heading,
              ),
              _CompassNeedle(
                size: size,
                qiblaDirection: qiblaDirection,
              ),
              _KaabaMarker(
                size: size,
                qiblaDirection: qiblaDirection,
              ),
              _CompassCenterCap(size: size),
              _CompassGloss(size: size),
            ],
          ),
        );
      },
    );
  }
}

class _CompassBezel extends StatelessWidget {
  const _CompassBezel({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF9F7F0),
            Color(0xFFE6E1D6),
            Color(0xFFD1C7B8),
          ],
          stops: [0.0, 0.55, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.22),
            blurRadius: 26,
            offset: const Offset(0, 16),
          ),
          BoxShadow(
            color: Colors.white.withOpacity(0.9),
            blurRadius: 12,
            offset: const Offset(-8, -8),
          ),
        ],
      ),
    );
  }
}

class _CompassInnerRing extends StatelessWidget {
  const _CompassInnerRing({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final inset = size * 0.06;
    return Positioned.fill(
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                AppColors.white,
                AppColors.surfaceStrong,
                AppColors.surfaceStrong.withOpacity(0.7),
              ],
              stops: const [0.2, 0.65, 1.0],
            ),
            border: Border.all(color: AppColors.border.withOpacity(0.6)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 12,
                offset: const Offset(0, 8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompassFace extends StatelessWidget {
  const _CompassFace({required this.size, required this.heading});

  final double size;
  final double heading;

  @override
  Widget build(BuildContext context) {
    final inset = size * 0.14;
    final faceSize = size - inset * 2;
    return Positioned.fill(
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: Transform.rotate(
          angle: -heading * pi / 180,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppColors.white,
                  AppColors.surface,
                  AppColors.surfaceStrong.withOpacity(0.8),
                ],
                stops: const [0.1, 0.6, 1.0],
              ),
              border: Border.all(color: AppColors.border.withOpacity(0.5)),
            ),
            child: CustomPaint(
              size: Size.square(faceSize),
              painter: _CompassFacePainter(
                textColor: AppColors.ink,
                mutedColor: AppColors.inkMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassNeedle extends StatelessWidget {
  const _CompassNeedle({required this.size, required this.qiblaDirection});

  final double size;
  final double qiblaDirection;

  @override
  Widget build(BuildContext context) {
    final inset = size * 0.22;
    return Positioned.fill(
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: Transform.rotate(
          angle: qiblaDirection * pi / 180,
          child: CustomPaint(
            painter: _QiblaNeedlePainter(),
          ),
        ),
      ),
    );
  }
}

class _CompassCenterCap extends StatelessWidget {
  const _CompassCenterCap({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final capSize = size * 0.12;
    return Container(
      width: capSize,
      height: capSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            AppColors.white,
            AppColors.gold.withOpacity(0.5),
            AppColors.goldStrong,
          ],
          stops: const [0.2, 0.6, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
    );
  }
}


class _KaabaMarker extends StatelessWidget {
  const _KaabaMarker({
    required this.size,
    required this.qiblaDirection,
  });

  final double size;
  final double qiblaDirection;

  @override
  Widget build(BuildContext context) {
    final markerSize = size * 0.18;
    return Positioned.fill(
      child: Transform.rotate(
        angle: qiblaDirection * pi / 180,
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            width: markerSize,
            height: markerSize,
            margin: EdgeInsets.only(top: size * 0.04),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 6,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: EdgeInsets.all(markerSize * 0.08),
            child: SvgPicture.asset(
              'assets/images/kaaba.svg',
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassGloss extends StatelessWidget {
  const _CompassGloss({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final inset = size * 0.04;
    return Positioned.fill(
      child: IgnorePointer(
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.35),
                  Colors.white.withOpacity(0.08),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.4, 0.85],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassFacePainter extends CustomPainter {
  _CompassFacePainter({required this.textColor, required this.mutedColor});

  final Color textColor;
  final Color mutedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final tickPaint = Paint()..strokeCap = StrokeCap.round;

    for (var angle = 0; angle < 360; angle += 6) {
      final isMajor = angle % 30 == 0;
      final isMid = angle % 10 == 0;
      final length = isMajor
          ? radius * 0.14
          : isMid
              ? radius * 0.1
              : radius * 0.06;
      final stroke = isMajor
          ? 2.2
          : isMid
              ? 1.4
              : 0.8;
      final color = isMajor ? textColor : mutedColor.withOpacity(0.6);
      final radians = (angle - 90) * pi / 180;
      final start = center +
          Offset(cos(radians), sin(radians)) * (radius - length - 4);
      final end = center +
          Offset(cos(radians), sin(radians)) * (radius - 4);
      tickPaint
        ..color = color
        ..strokeWidth = stroke;
      canvas.drawLine(start, end, tickPaint);
    }

    _paintLabel(canvas, size, 'N', 0, true);
    _paintLabel(canvas, size, 'E', 90, false);
    _paintLabel(canvas, size, 'S', 180, false);
    _paintLabel(canvas, size, 'W', 270, false);
  }

  void _paintLabel(
    Canvas canvas,
    Size size,
    String label,
    double angle,
    bool isNorth,
  ) {
    final radius = size.width / 2;
    final radians = (angle - 90) * pi / 180;
    final offset =
        size.center(Offset.zero) +
        Offset(cos(radians), sin(radians)) * (radius * 0.72);
    final textStyle = TextStyle(
      fontSize: isNorth ? 18 : 14,
      fontWeight: FontWeight.w700,
      color: isNorth ? AppColors.tealDark : textColor,
      letterSpacing: isNorth ? 1.6 : 1.2,
    );
    final painter = TextPainter(
      text: TextSpan(text: label, style: textStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    final textOffset =
        offset - Offset(painter.width / 2, painter.height / 2);
    painter.paint(canvas, textOffset);
  }

  @override
  bool shouldRepaint(covariant _CompassFacePainter oldDelegate) {
    return false;
  }
}

class _QiblaNeedlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final needleLength = radius * 0.9;
    final tailLength = radius * 0.4;
    final needleWidth = radius * 0.12;
    final tailWidth = radius * 0.08;

    final needlePath = Path()
      ..moveTo(center.dx, center.dy - needleLength)
      ..lineTo(center.dx + needleWidth, center.dy + radius * 0.1)
      ..lineTo(center.dx, center.dy + radius * 0.22)
      ..lineTo(center.dx - needleWidth, center.dy + radius * 0.1)
      ..close();

    canvas.drawShadow(
      needlePath,
      Colors.black.withOpacity(0.35),
      radius * 0.08,
      true,
    );

    final needleRect = Rect.fromCenter(
      center: center,
      width: needleWidth * 2.2,
      height: needleLength + radius * 0.22,
    );
    final needlePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFF4C275),
          Color(0xFFD49A5A),
          Color(0xFF4A8B85),
        ],
        stops: [0.0, 0.55, 1.0],
      ).createShader(needleRect);

    canvas.drawPath(needlePath, needlePaint);

    final tailPath = Path()
      ..moveTo(center.dx, center.dy + tailLength)
      ..lineTo(center.dx + tailWidth, center.dy + radius * 0.06)
      ..lineTo(center.dx, center.dy + radius * 0.01)
      ..lineTo(center.dx - tailWidth, center.dy + radius * 0.06)
      ..close();

    canvas.drawShadow(
      tailPath,
      Colors.black.withOpacity(0.25),
      radius * 0.04,
      true,
    );

    final tailPaint = Paint()
      ..color = AppColors.inkMuted.withOpacity(0.7);
    canvas.drawPath(tailPath, tailPaint);

    final highlightPaint = Paint()
      ..color = Colors.white.withOpacity(0.55)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(center.dx, center.dy - needleLength + radius * 0.1),
      Offset(center.dx, center.dy - radius * 0.05),
      highlightPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}



class _CityOption {
  _CityOption({
    required this.city,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.key,
    required this.countryKey,
  });

  final String city;
  final String country;
  final double latitude;
  final double longitude;
  final String key;
  final String countryKey;

  String get label => '$city, $country';
}
