import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class Reciter {
  const Reciter({
    required this.id,
    required this.name,
    required this.style,
    required this.path,
  });

  final int id;
  final String name;
  final String style;
  final String path;
}

class Surah {
  const Surah({
    required this.number,
    required this.name,
    required this.revelation,
  });

  final int number;
  final String name;
  final String revelation;
}

class QuranService {
  static const _recitersUrl = 'https://quranicaudio.com/api/qaris';
  static const _surahsUrl = 'https://quranicaudio.com/api/surahs';
  static const _vpsAudioBaseUrl = 'https://taqwapath.com/audio/';
  static const _quranicaudioAudioBaseUrl = 'https://download.quranicaudio.com/quran/';
  static const _prefCachedReciters = 'taqwa.quran.reciters';
  static const _prefCachedSurahs = 'taqwa.quran.surahs';

  static const List<String> _supportedReciterPaths = [
    // Keep in sync with what's hosted under https://taqwapath.com/audio/.
    'abdul_basit_murattal/',
    'mishaari_raashid_al_3afaasee/',
    'abdulbasit_w_ibrahim_walk_si/',
    'mishaari_w_ibrahim_walk_si/',
  ];

  static const Map<String, String> _friendlyReciterNamesByPath = {
    'abdul_basit_murattal/': 'Abdul Basit',
    'abdulbasit_w_ibrahim_walk_si/': 'Abdul Basit',
    'mishaari_raashid_al_3afaasee/': 'Mishary Rashid Alafasy',
    'mishaari_w_ibrahim_walk_si/': 'Mishary Rashid Alafasy',
  };

  Future<List<Reciter>> fetchReciters() async {
    try {
      final response = await http.get(Uri.parse(_recitersUrl));
      if (response.statusCode != 200) {
        final cached = await _loadCachedReciters();
        return cached ?? _fallbackReciters();
      }
      final data = jsonDecode(response.body) as List<dynamic>;
      final reciters = data.map((item) {
        final map = item as Map<String, dynamic>;
        final formats = map['file_formats']?.toString();
        if (formats != null && !formats.contains('mp3')) {
          return null;
        }
        final path = map['relative_path']?.toString() ?? '';
        if (path.isEmpty) return null;
        final normalizedPath = path.endsWith('/') ? path : '$path/';
        if (!_supportedReciterPaths.contains(normalizedPath)) return null;
        final nameFromApi = _cleanName(map['name']?.toString() ?? 'Reciter');
        final displayName = _friendlyReciterNamesByPath[normalizedPath] ?? nameFromApi;
        final reciter = Reciter(
          id: (map['id'] as num?)?.toInt() ?? 0,
          name: displayName,
          style: map['style']?.toString() ?? _extractStyle(map['name']?.toString() ?? ''),
          path: normalizedPath,
        );
        return reciter;
      }).whereType<Reciter>().toList();

      reciters.sort((a, b) {
        final ai = _supportedReciterPaths.indexOf(a.path);
        final bi = _supportedReciterPaths.indexOf(b.path);
        if (ai != -1 && bi != -1) return ai.compareTo(bi);
        if (ai != -1) return -1;
        if (bi != -1) return 1;
        final byName = a.name.compareTo(b.name);
        if (byName != 0) return byName;
        return a.style.compareTo(b.style);
      });
      await _cacheReciters(reciters);
      return reciters;
    } catch (_) {
      final cached = await _loadCachedReciters();
      return cached ?? _fallbackReciters();
    }
  }

  Future<List<Surah>> fetchSurahs() async {
    try {
      final response = await http.get(Uri.parse(_surahsUrl));
      if (response.statusCode != 200) {
        final cached = await _loadCachedSurahs();
        return cached ?? _fallbackSurahs();
      }
      final data = jsonDecode(response.body) as List<dynamic>;
      final surahs = data.map((item) {
        final map = item as Map<String, dynamic>;
        final number = (map['id'] as num?)?.toInt() ?? 0;
        if (number == 0) return null;
        final name = map['name']?['simple']?.toString() ?? map['name']?.toString() ?? 'Surah $number';
        final revelation = map['revelation_place']?.toString() ?? 'makkah';
        return Surah(number: number, name: name, revelation: revelation);
      }).whereType<Surah>().toList();

      await _cacheSurahs(surahs);
      return surahs;
    } catch (_) {
      final cached = await _loadCachedSurahs();
      return cached ?? _fallbackSurahs();
    }
  }

  Future<Map<String, dynamic>> loadDurations() async {
    try {
      final raw = await rootBundle.loadString('assets/data/quran_durations.json');
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  List<String> buildAudioUrls(String path, int number) {
    final padded = number.toString().padLeft(3, '0');
    final normalizedPath = _normalizeAudioPath(path);
    final primary = '$_vpsAudioBaseUrl$normalizedPath$padded.mp3';
    final fallback = '$_quranicaudioAudioBaseUrl$normalizedPath$padded.mp3';
    return [primary, fallback];
  }

  String buildAudioUrl(String path, int number) {
    return buildAudioUrls(path, number).first;
  }

  String _normalizeAudioPath(String path) {
    var normalized = path.trim().replaceAll('\\', '/');
    if (normalized.isEmpty) return '';
    while (normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }
    if (!normalized.endsWith('/')) {
      normalized = '$normalized/';
    }
    return normalized;
  }

  String _extractStyle(String name) {
    final match = RegExp(r'\[(.*?)\]').firstMatch(name);
    return match != null ? match.group(1) ?? 'Murattal' : 'Murattal';
  }

  String _cleanName(String name) {
    return name.replaceAll(RegExp(r'\s*\[.*?\]\s*'), '').trim();
  }

  List<Reciter> _fallbackReciters() {
    return [
      // These are the 4 locally hosted sets on the VPS under /audio/{set}/{surah}.mp3
      const Reciter(
        id: 1001,
        name: 'Abdul Basit',
        style: 'Murattal',
        path: 'abdul_basit_murattal/',
      ),
      const Reciter(
        id: 1002,
        name: 'Mishary Rashid Alafasy',
        style: 'Murattal',
        path: 'mishaari_raashid_al_3afaasee/',
      ),
      const Reciter(
        id: 1003,
        name: 'Abdul Basit',
        style: 'Walk SI',
        path: 'abdulbasit_w_ibrahim_walk_si/',
      ),
      const Reciter(
        id: 1004,
        name: 'Mishary Rashid Alafasy',
        style: 'Walk SI',
        path: 'mishaari_w_ibrahim_walk_si/',
      ),
    ];
  }

  List<Surah> _fallbackSurahs() {
    return const [
      Surah(number: 1, name: 'Al-Fatihah', revelation: 'makkah'),
      Surah(number: 2, name: 'Al-Baqarah', revelation: 'madinah'),
      Surah(number: 3, name: 'Al-Imran', revelation: 'madinah'),
    ];
  }

  Future<void> _cacheReciters(List<Reciter> reciters) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = reciters
        .map((reciter) => {
              'id': reciter.id,
              'name': reciter.name,
              'style': reciter.style,
              'path': reciter.path,
            })
        .toList();
    await prefs.setString(_prefCachedReciters, jsonEncode(payload));
  }

  Future<void> _cacheSurahs(List<Surah> surahs) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = surahs
        .map((surah) => {
              'number': surah.number,
              'name': surah.name,
              'revelation': surah.revelation,
            })
        .toList();
    await prefs.setString(_prefCachedSurahs, jsonEncode(payload));
  }

  Future<List<Reciter>?> _loadCachedReciters() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefCachedReciters);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as List<dynamic>;
      final reciters = data.map((item) {
        final map = item as Map<String, dynamic>;
        final path = _normalizeAudioPath(map['path']?.toString() ?? '');
        if (path.isEmpty) return null;
        if (!_supportedReciterPaths.contains(path)) return null;
        final displayName = _friendlyReciterNamesByPath[path] ??
            map['name']?.toString() ??
            'Reciter';
        final reciter = Reciter(
          id: (map['id'] as num?)?.toInt() ?? 0,
          name: displayName,
          style: map['style']?.toString() ?? 'Murattal',
          path: path,
        );
        return reciter;
      }).whereType<Reciter>().toList();

      reciters.sort((a, b) {
        final ai = _supportedReciterPaths.indexOf(a.path);
        final bi = _supportedReciterPaths.indexOf(b.path);
        if (ai != -1 && bi != -1) return ai.compareTo(bi);
        if (ai != -1) return -1;
        if (bi != -1) return 1;
        final byName = a.name.compareTo(b.name);
        if (byName != 0) return byName;
        return a.style.compareTo(b.style);
      });
      return reciters.isEmpty ? null : reciters;
    } catch (_) {
      return null;
    }
  }

  Future<List<Surah>?> _loadCachedSurahs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefCachedSurahs);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as List<dynamic>;
      final surahs = data.map((item) {
        final map = item as Map<String, dynamic>;
        final number = (map['number'] as num?)?.toInt() ?? 0;
        if (number == 0) return null;
        return Surah(
          number: number,
          name: map['name']?.toString() ?? 'Surah $number',
          revelation: map['revelation']?.toString() ?? 'makkah',
        );
      }).whereType<Surah>().toList();
      return surahs.isEmpty ? null : surahs;
    } catch (_) {
      return null;
    }
  }
}

