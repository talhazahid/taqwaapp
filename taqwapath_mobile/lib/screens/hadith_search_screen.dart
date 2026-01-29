import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../services/hadith_service.dart';
import '../theme/app_theme.dart';
import '../utils/hadith_share.dart';
import '../widgets/paypal_donate_card.dart';
import '../widgets/quran_player_overlay.dart';

class HadithSearchScreen extends StatefulWidget {
  const HadithSearchScreen({super.key});

  @override
  State<HadithSearchScreen> createState() => _HadithSearchScreenState();
}

class _HadithSearchScreenState extends State<HadithSearchScreen> {
  final HadithService _service = HadithService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  List<HadithCollection> _collections = [];
  List<HadithSearchResult> _results = [];
  bool _searching = false;
  String _collectionFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadCollections();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCollections() async {
    final collections = await _service.loadCollections();
    if (!mounted) return;
    setState(() {
      _collections = collections;
    });
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 300), _runSearch);
  }

  Future<void> _runSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }

    final tokens = _tokensFor(query);
    final digits = _digitsFor(query);
    if (tokens.length < 2 && digits.isEmpty) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }

    setState(() {
      _searching = true;
    });
    final results = await _service.searchHadiths(
      query,
      limit: 50,
      collectionSlug: _collectionFilter == 'all' ? null : _collectionFilter,
    );
    if (!mounted) return;
    setState(() {
      _results = results;
      _searching = false;
    });
  }

  Future<void> _share(HadithSearchResult result) async {
    final entry = result.entry;
    final text = buildHadithShareText(
      text: entry.text,
      arabic: entry.arabic,
      narrator: entry.narrator,
      reference: entry.reference,
    );
    await Share.share(text);
  }

  Future<void> _copy(HadithSearchResult result) async {
    final entry = result.entry;
    final text = buildHadithShareText(
      text: entry.text,
      arabic: entry.arabic,
      narrator: entry.narrator,
      reference: entry.reference,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Hadith copied to clipboard')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Search Hadith'),
      ),
      body: QuranPlayerOverlay(
        bottomOffset: MediaQuery.of(context).padding.bottom + 12,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Search words, narrator, or reference (e.g., 5:12)',
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _searchController.clear();
                                _runSearch();
                              },
                            ),
                    ),
                    onChanged: _onSearchChanged,
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceStrong,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButton<String>(
                      value: _collectionFilter,
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      items: [
                        const DropdownMenuItem(value: 'all', child: Text('All collections')),
                        ..._collections.map(
                          (collection) => DropdownMenuItem(
                            value: collection.slug,
                            child: Text(collection.title),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          _collectionFilter = value;
                        });
                        _runSearch();
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tip: Results match similar words and reference numbers.',
                    style: TextStyle(fontSize: 11, color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _searching
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          children: [
                            const SizedBox(height: 40),
                            Center(
                              child: Text(
                                _emptyMessage(),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            const SizedBox(height: 24),
                            const PaypalDonateCard(compact: true),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: _results.length + 1,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            if (index == _results.length) {
                              return const PaypalDonateCard(compact: true);
                            }
                            final result = _results[index];
                            return _buildResultCard(result);
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(HadithSearchResult result) {
    final entry = result.entry;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.collection.title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.tealDark),
          ),
          const SizedBox(height: 4),
          Text('Hadith ${entry.number}', style: const TextStyle(fontWeight: FontWeight.w600)),
          if (entry.narrator.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(entry.narrator, style: const TextStyle(fontSize: 12, color: AppColors.inkMuted)),
            ),
          if (entry.arabic.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                entry.arabic,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontFamily: 'NotoNaskhArabic',
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            entry.text,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (entry.reference.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(entry.reference, style: Theme.of(context).textTheme.bodySmall),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _share(result),
                icon: const Icon(Icons.share, size: 18),
                label: const Text('Share'),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.copy, color: AppColors.teal),
                onPressed: () => _copy(result),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<String> _tokensFor(String query) {
    final normalized = query.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    return normalized.split(' ').where((token) => token.isNotEmpty).toList();
  }

  String _digitsFor(String query) {
    return RegExp(r'\d+').allMatches(query).map((match) => match.group(0)).join(' ');
  }

  String _emptyMessage() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      return 'Start typing to search hadith.';
    }
    final tokens = _tokensFor(query);
    final digits = _digitsFor(query);
    if (tokens.length < 2 && digits.isEmpty) {
      return 'Type at least two words or a reference number.';
    }
    return 'No results found. Try another search.';
  }
}
