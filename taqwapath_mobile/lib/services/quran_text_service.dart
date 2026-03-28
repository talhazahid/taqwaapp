import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

class SurahMeta {
  const SurahMeta({
    required this.number,
    required this.ayas,
    required this.nameArabic,
    required this.nameTrans,
    required this.nameEnglish,
    required this.type,
  });

  final int number;
  final int ayas;
  final String nameArabic;
  final String nameTrans;
  final String nameEnglish;
  final String type;

  String get displayName => '$number. $nameTrans';
}

class QuranAyah {
  const QuranAyah({
    required this.surah,
    required this.ayah,
    required this.arabic,
    required this.translation,
  });

  final int surah;
  final int ayah;
  final String arabic;
  final String translation;
}

class QuranTextService {
  static const _arabicAsset = 'assets/data/quran/quran-uthmani.txt';
  static const _translationAsset = 'assets/data/quran/en.sahih.txt';
  static const _metaAsset = 'assets/data/quran/surah_meta.json';

  Future<List<SurahMeta>> loadSurahMeta() async {
    final raw = await rootBundle.loadString(_metaAsset);
    final data = jsonDecode(raw) as List<dynamic>;
    return data.map((entry) {
      final map = entry as Map<String, dynamic>;
      return SurahMeta(
        number: (map['number'] as num?)?.toInt() ?? 0,
        ayas: (map['ayas'] as num?)?.toInt() ?? 0,
        nameArabic: map['nameArabic']?.toString() ?? '',
        nameTrans: map['nameTrans']?.toString() ?? '',
        nameEnglish: map['nameEnglish']?.toString() ?? '',
        type: map['type']?.toString() ?? '',
      );
    }).where((s) => s.number > 0).toList();
  }

  Future<Map<int, List<QuranAyah>>> loadQuran() async {
    final arabicRaw = await rootBundle.loadString(_arabicAsset);
    final translationRaw = await rootBundle.loadString(_translationAsset);
    final arabicEntries = _parseTanzil(arabicRaw);
    final translationEntries = _parseTanzil(translationRaw);

    final translationMap = <String, String>{};
    for (final entry in translationEntries) {
      translationMap['${entry.surah}:${entry.ayah}'] = entry.text;
    }

    final bySurah = <int, List<QuranAyah>>{};
    for (final entry in arabicEntries) {
      final key = '${entry.surah}:${entry.ayah}';
      final translation = translationMap[key] ?? '';
      bySurah.putIfAbsent(entry.surah, () => []);
      bySurah[entry.surah]!.add(QuranAyah(
        surah: entry.surah,
        ayah: entry.ayah,
        arabic: entry.text,
        translation: translation,
      ));
    }
    return bySurah;
  }

  List<_TanzilEntry> _parseTanzil(String raw) {
    final entries = <_TanzilEntry>[];
    final lines = raw.split(RegExp(r'\r?\n'));
    for (final line in lines) {
      if (line.isEmpty) continue;
      final first = line.indexOf('|');
      if (first == -1) continue;
      final second = line.indexOf('|', first + 1);
      if (second == -1) continue;
      final surah = int.tryParse(line.substring(0, first)) ?? 0;
      final ayah = int.tryParse(line.substring(first + 1, second)) ?? 0;
      if (surah <= 0 || ayah <= 0) continue;
      final text = line.substring(second + 1).trim();
      entries.add(_TanzilEntry(surah: surah, ayah: ayah, text: text));
    }
    return entries;
  }
}

class _TanzilEntry {
  const _TanzilEntry({
    required this.surah,
    required this.ayah,
    required this.text,
  });

  final int surah;
  final int ayah;
  final String text;
}
