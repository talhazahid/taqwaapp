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
  static const _prefCachedReciters = 'taqwa.quran.reciters';
  static const _prefCachedSurahs = 'taqwa.quran.surahs';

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
        return Reciter(
          id: (map['id'] as num?)?.toInt() ?? 0,
          name: _cleanName(map['name']?.toString() ?? 'Reciter'),
          style: map['style']?.toString() ?? _extractStyle(map['name']?.toString() ?? ''),
          path: path.endsWith('/') ? path : '$path/',
        );
      }).whereType<Reciter>().toList();

      reciters.sort((a, b) => a.name.compareTo(b.name));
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

  String buildAudioUrl(String path, int number) {
    final padded = number.toString().padLeft(3, '0');
    return 'https://download.quranicaudio.com/quran/$path$padded.mp3';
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
      const Reciter(id: 1, name: 'Mishary Rashid Alafasy', style: 'Murattal', path: 'alafasy/'),
      const Reciter(id: 2, name: 'Abdul Basit', style: 'Murattal', path: 'abdul_basit/'),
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
        final path = map['path']?.toString() ?? '';
        if (path.isEmpty) return null;
        return Reciter(
          id: (map['id'] as num?)?.toInt() ?? 0,
          name: map['name']?.toString() ?? 'Reciter',
          style: map['style']?.toString() ?? 'Murattal',
          path: path,
        );
      }).whereType<Reciter>().toList();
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

