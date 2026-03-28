import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

class HadithItem {
  const HadithItem({
    required this.text,
    required this.arabic,
    required this.narrator,
    required this.reference,
  });

  final String text;
  final String arabic;
  final String narrator;
  final String reference;
}

class HadithCollection {
  const HadithCollection({
    required this.id,
    required this.slug,
    required this.title,
    required this.arabicTitle,
    required this.compiler,
    required this.summary,
    required this.count,
    required this.chapterCount,
    required this.tags,
  });

  final String id;
  final String slug;
  final String title;
  final String arabicTitle;
  final String compiler;
  final String summary;
  final int count;
  final int chapterCount;
  final List<String> tags;
}

class HadithChapter {
  const HadithChapter({
    required this.id,
    required this.title,
    required this.titleArabic,
    required this.hadithStart,
    required this.hadithEnd,
    required this.hadithCount,
  });

  final int id;
  final String title;
  final String titleArabic;
  final int hadithStart;
  final int hadithEnd;
  final int hadithCount;
}

class HadithEntry {
  const HadithEntry({
    required this.number,
    required this.text,
    required this.arabic,
    required this.narrator,
    required this.reference,
    required this.chapter,
    required this.chapterTitle,
    required this.chapterTitleArabic,
  });

  final int number;
  final String text;
  final String arabic;
  final String narrator;
  final String reference;
  final int chapter;
  final String chapterTitle;
  final String chapterTitleArabic;
}

class HadithSearchResult {
  const HadithSearchResult({
    required this.collection,
    required this.entry,
    required this.score,
  });

  final HadithCollection collection;
  final HadithEntry entry;
  final int score;
}

class HadithService {
  static const String _prefLastHadithIndex = 'taqwa.hadith.last_index';
  static const String _prefLastHadithKey = 'taqwa.hadith.last_key';
  static final Map<String, List<HadithChapter>> _chapterCache = {};
  static final Map<String, List<HadithEntry>> _hadithCache = {};
  static final Map<String, List<_HadithSearchIndex>> _searchIndexCache = {};
  static HadithItem? _cachedDailyHadith;

  Future<HadithItem?> loadDailyHadith() async {
    if (_cachedDailyHadith != null) return _cachedDailyHadith;
    final random = await _loadRandomHadithFromCollections();
    final fallback = random ?? await _loadLegacyDailyHadith();
    if (fallback != null) {
      _cachedDailyHadith = fallback;
    }
    return fallback;
  }

  Future<HadithItem?> _loadRandomHadithFromCollections() async {
    try {
      final collections = await loadCollections();
      if (collections.isEmpty) return null;
      final nonEmpty = collections.where((collection) => collection.count > 0).toList();
      final pool = nonEmpty.isNotEmpty ? nonEmpty : collections;
      final random = Random();
      final prefs = await SharedPreferences.getInstance();
      final lastKey = prefs.getString(_prefLastHadithKey);
      final shuffled = List<HadithCollection>.from(pool)..shuffle(random);

      for (final collection in shuffled) {
        final hadiths = await loadHadiths(collection.slug);
        if (hadiths.isEmpty) continue;
        final entry = _pickRandomEntry(hadiths, random, lastKey, collection.slug);
        if (entry == null) continue;
        final key = '${collection.slug}:${entry.number}';
        await prefs.setString(_prefLastHadithKey, key);
        return _toHadithItem(entry, collection);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  HadithEntry? _pickRandomEntry(
    List<HadithEntry> hadiths,
    Random random,
    String? lastKey,
    String collectionSlug,
  ) {
    if (hadiths.isEmpty) return null;
    if (hadiths.length == 1) return hadiths.first;
    final attempts = hadiths.length < 6 ? hadiths.length : 6;
    for (var i = 0; i < attempts; i++) {
      final candidate = hadiths[random.nextInt(hadiths.length)];
      final key = '${collectionSlug}:${candidate.number}';
      if (key != lastKey) return candidate;
    }
    if (lastKey != null) {
      for (final entry in hadiths) {
        final key = '${collectionSlug}:${entry.number}';
        if (key != lastKey) return entry;
      }
    }
    return hadiths[random.nextInt(hadiths.length)];
  }

  HadithItem _toHadithItem(HadithEntry entry, HadithCollection collection) {
    final baseReference = entry.reference.trim();
    final fallback = 'Hadith ${entry.number}';
    var reference = baseReference.isEmpty ? fallback : baseReference;
    if (collection.title.isNotEmpty &&
        !reference.toLowerCase().contains(collection.title.toLowerCase())) {
      reference = '${collection.title} · $reference';
    }
    return HadithItem(
      text: entry.text,
      arabic: entry.arabic,
      narrator: entry.narrator,
      reference: reference,
    );
  }

  Future<HadithItem?> _loadLegacyDailyHadith() async {
    try {
      final raw = await rootBundle.loadString('assets/data/daily.json');
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      final items = (payload['items'] as List<dynamic>?) ?? [];
      if (items.isEmpty) return null;
      final filtered = items.map(_normalize).where((item) => item != null).cast<HadithItem>().toList();
      final medium = filtered.where((item) {
        final length = item.text.replaceAll(RegExp(r'\s+'), ' ').trim().length;
        return length >= 140 && length <= 220;
      }).toList();
      final pool = medium.isNotEmpty ? medium : filtered;
      if (pool.isEmpty) return null;
      final prefs = await SharedPreferences.getInstance();
      final lastIndex = prefs.getInt(_prefLastHadithIndex) ?? -1;
      final random = Random();
      var index = random.nextInt(pool.length);
      if (pool.length > 1 && index == lastIndex) {
        index = (index + 1 + random.nextInt(pool.length - 1)) % pool.length;
      }
      await prefs.setInt(_prefLastHadithIndex, index);
      return pool[index];
    } catch (_) {
      return null;
    }
  }

  Future<List<HadithCollection>> loadCollections() async {
    try {
      final raw = await rootBundle.loadString('assets/data/collections.json');
      final payload = jsonDecode(raw);
      final collections = payload is List<dynamic>
          ? payload
          : (payload as Map<String, dynamic>)['collections'] as List<dynamic>;
      return collections
          .map((entry) => entry as Map<String, dynamic>)
          .map((entry) {
        final id = entry['id']?.toString() ?? entry['slug']?.toString() ?? '';
        final slug = entry['slug']?.toString() ?? id;
        return HadithCollection(
          id: id,
          slug: slug,
          title: entry['title']?.toString() ?? entry['name']?.toString() ?? 'Hadith Collection',
          arabicTitle: entry['arabicTitle']?.toString() ?? '',
          compiler: entry['compiler']?.toString() ?? 'Unknown',
          summary: entry['summary']?.toString() ?? 'Trusted collection of prophetic traditions.',
          count: (entry['count'] as num?)?.toInt() ?? 0,
          chapterCount: (entry['chapterCount'] as num?)?.toInt() ?? 0,
          tags: (entry['tags'] as List<dynamic>? ?? entry['types'] as List<dynamic>? ?? [])
              .map((tag) => tag.toString())
              .toList(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<HadithChapter>> loadChapters(String collectionSlug) async {
    if (_chapterCache.containsKey(collectionSlug)) {
      return _chapterCache[collectionSlug]!;
    }
    try {
      final raw = await rootBundle.loadString('assets/data/sunnah/chapters/$collectionSlug.json');
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      final items = (payload['chapters'] as List<dynamic>? ?? []);
      final chapters = items.map((entry) {
        final map = entry as Map<String, dynamic>;
        final range = map['hadithRange'] as Map<String, dynamic>? ?? {};
        return HadithChapter(
          id: (map['id'] as num?)?.toInt() ?? 0,
          title: map['title']?.toString() ?? 'Chapter',
          titleArabic: map['titleArabic']?.toString() ?? '',
          hadithStart: (range['start'] as num?)?.toInt() ?? 0,
          hadithEnd: (range['end'] as num?)?.toInt() ?? 0,
          hadithCount: (map['hadithCount'] as num?)?.toInt() ?? 0,
        );
      }).where((chapter) => chapter.id != 0).toList();
      _chapterCache[collectionSlug] = chapters;
      return chapters;
    } catch (_) {
      return [];
    }
  }

  Future<List<HadithEntry>> loadHadiths(String collectionSlug) async {
    if (_hadithCache.containsKey(collectionSlug)) {
      return _hadithCache[collectionSlug]!;
    }
    try {
      final raw = await rootBundle.loadString('assets/data/sunnah/hadiths/$collectionSlug.json');
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      final items = (payload['hadiths'] as List<dynamic>? ?? []);
      final hadiths = items.map(_normalizeEntry).whereType<HadithEntry>().toList();
      _hadithCache[collectionSlug] = hadiths;
      return hadiths;
    } catch (_) {
      return [];
    }
  }

  Future<List<HadithEntry>> loadHadithsForChapter(String collectionSlug, int chapterId) async {
    final hadiths = await loadHadiths(collectionSlug);
    return hadiths.where((item) => item.chapter == chapterId).toList();
  }

  Future<List<HadithSearchResult>> searchHadiths(
    String query, {
    int limit = 50,
    String? collectionSlug,
  }) async {
    final normalizedQuery = _normalizeForSearch(query);
    if (normalizedQuery.isEmpty) return [];
    final tokens = normalizedQuery.split(' ').where((token) => token.isNotEmpty).toList();
    final digitQuery = _extractDigits(query);
    if (tokens.length < 2 && digitQuery.isEmpty) return [];

    final collections = await loadCollections();
    final filtered = collectionSlug == null
        ? collections
        : collections.where((collection) => collection.slug == collectionSlug).toList();

    final results = <HadithSearchResult>[];
    for (final collection in filtered) {
      final hadiths = await loadHadiths(collection.slug);
      final index = _searchIndexCache.putIfAbsent(
        collection.slug,
        () => hadiths.map((entry) => _HadithSearchIndex(entry, _buildSearchKey(entry))).toList(),
      );
      for (final entryIndex in index) {
        final score = _scoreMatch(entryIndex, tokens, normalizedQuery, digitQuery);
        if (score <= 0) continue;
        results.add(
          HadithSearchResult(
            collection: collection,
            entry: entryIndex.entry,
            score: score,
          ),
        );
      }
    }

    results.sort((a, b) => b.score.compareTo(a.score));
    if (results.length > limit) {
      return results.take(limit).toList();
    }
    return results;
  }

  HadithItem? _normalize(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final text = _normalizeText(raw['text'] ?? raw['english']);
    final arabic = raw['arab']?.toString() ?? '';
    final narrator = raw['narrator']?.toString() ?? _extractNarrator(raw['text']);
    final reference = _extractReference(raw['reference']);
    if (text.isEmpty) return null;
    return HadithItem(
      text: text,
      arabic: arabic,
      narrator: narrator,
      reference: reference,
    );
  }

  HadithEntry? _normalizeEntry(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final text = _normalizeText(raw['text'] ?? raw['english']);
    final arabic = raw['arab']?.toString() ?? '';
    final narrator = raw['narrator']?.toString() ?? _extractNarrator(raw['text']);
    final reference = _extractReference(raw['reference']);
    final number = (raw['number'] as num?)?.toInt() ?? 0;
    final chapter = (raw['chapter'] as num?)?.toInt() ?? 0;
    final chapterTitle = raw['chapterTitle']?.toString() ?? '';
    final chapterTitleArabic = raw['chapterTitleArabic']?.toString() ?? '';
    if (text.isEmpty || number == 0) return null;
    return HadithEntry(
      number: number,
      text: text,
      arabic: arabic,
      narrator: narrator,
      reference: reference,
      chapter: chapter,
      chapterTitle: chapterTitle,
      chapterTitleArabic: chapterTitleArabic,
    );
  }

  String _normalizeText(dynamic value) {
    if (value == null) return '';
    if (value is String) return value;
    if (value is Map<String, dynamic>) {
      if (value['text'] is String) return value['text'] as String;
      if (value['english'] is String) return value['english'] as String;
    }
    return value.toString();
  }

  String _extractNarrator(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value['narrator']?.toString() ?? '';
    }
    return '';
  }

  String _extractReference(dynamic value) {
    if (value == null) return '';
    if (value is String) return value;
    if (value is Map<String, dynamic>) {
      return value['primary']?.toString() ?? value['reference']?.toString() ?? '';
    }
    return value.toString();
  }


  String _buildSearchKey(HadithEntry entry) {
    final combined = [
      entry.text,
      entry.arabic,
      entry.narrator,
      entry.reference,
      entry.chapterTitle,
      entry.chapterTitleArabic,
      entry.number.toString(),
    ].join(' ');
    return _normalizeForSearch(combined);
  }

  String _normalizeForSearch(String value) {
    var text = value.toLowerCase();
    text = text.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    text = text.replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF\s]'), ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }

  String _extractDigits(String value) {
    final matches = RegExp(r'\d+').allMatches(value);
    if (matches.isEmpty) return '';
    return matches.map((match) => match.group(0)).join(' ');
  }

  int _scoreMatch(
    _HadithSearchIndex entryIndex,
    List<String> tokens,
    String normalizedQuery,
    String digitQuery,
  ) {
    final text = entryIndex.searchKey;
    var score = 0;

    if (text.contains(normalizedQuery)) {
      score += 60;
    }

    var matchedTokens = 0;
    for (final token in tokens) {
      if (text.contains(token)) {
        matchedTokens += 1;
        score += 10;
        continue;
      }
      if (_looseMatch(text, token)) {
        matchedTokens += 1;
        score += 4;
      }
    }

    if (digitQuery.isNotEmpty) {
      if (entryIndex.referenceDigits.contains(digitQuery) ||
          entryIndex.entry.number.toString() == digitQuery.replaceAll(' ', '')) {
        score += 30;
      }
    }

    if (score == 0) return 0;
    if (tokens.isNotEmpty && matchedTokens < (tokens.length / 2).ceil() && score < 60 && digitQuery.isEmpty) {
      return 0;
    }
    return score;
  }

  bool _looseMatch(String text, String token) {
    if (token.length < 4) return false;
    final prefix = token.substring(0, token.length >= 4 ? 4 : token.length);
    if (text.startsWith(prefix) || text.contains(' $prefix')) {
      return true;
    }
    final trimmed = token.substring(0, token.length - 1);
    if (trimmed.length >= 3 && text.contains(trimmed)) {
      return true;
    }
    return _isSubsequence(text, token);
  }

  bool _isSubsequence(String text, String token) {
    var tokenIndex = 0;
    for (var i = 0; i < text.length && tokenIndex < token.length; i++) {
      if (text.codeUnitAt(i) == token.codeUnitAt(tokenIndex)) {
        tokenIndex += 1;
      }
    }
    return tokenIndex == token.length;
  }
}

class _HadithSearchIndex {
  _HadithSearchIndex(this.entry, this.searchKey)
      : referenceDigits = RegExp(r'\d+')
            .allMatches(entry.reference)
            .map((match) => match.group(0))
            .join(' ');

  final HadithEntry entry;
  final String searchKey;
  final String referenceDigits;
}

