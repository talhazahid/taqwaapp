import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../services/hadith_service.dart';
import '../theme/app_theme.dart';
import '../utils/hadith_share.dart';
import '../widgets/paypal_donate_card.dart';
import 'hadith_chapters_screen.dart';
import 'hadith_search_screen.dart';
import '../widgets/quran_player_overlay.dart';

class HadithScreen extends StatefulWidget {
  const HadithScreen({super.key});

  @override
  State<HadithScreen> createState() => _HadithScreenState();
}

class _HadithScreenState extends State<HadithScreen> {
  final HadithService _service = HadithService();
  HadithItem? _daily;
  List<HadithCollection> _collections = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final daily = await _service.loadDailyHadith();
    final collections = await _service.loadCollections();
    if (mounted) {
      setState(() {
        _daily = daily;
        _collections = collections;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hadith Library'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const HadithSearchScreen()),
              );
            },
          ),
        ],
      ),
      body: QuranPlayerOverlay(
        bottomOffset: MediaQuery.of(context).padding.bottom + 12,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildDailyCard(context),
            const SizedBox(height: 20),
            Text('Collections', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ..._collections.map((collection) => _buildCollectionCard(collection)),
            const SizedBox(height: 8),
            const PaypalDonateCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyCard(BuildContext context) {
    if (_daily == null) {
      return _buildCard(
        child: const SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return _buildCard(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [AppColors.teal.withOpacity(0.12), AppColors.gold.withOpacity(0.12)],
        ),
        border: Border.all(color: AppColors.teal.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hadith of the day', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (_daily!.arabic.isNotEmpty)
            Text(
              _daily!.arabic,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontFamily: 'NotoNaskhArabic',
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          const SizedBox(height: 8),
          Text(_daily!.text, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 6),
          Text(_daily!.reference, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _shareItem(_daily!),
                icon: const Icon(Icons.share, size: 18),
                label: const Text('Share'),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.copy, color: AppColors.teal),
                onPressed: () => _copyItem(_daily!),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCollectionCard(HadithCollection collection) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openCollection(collection),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(collection.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(collection.compiler, style: const TextStyle(fontSize: 12, color: AppColors.inkMuted)),
              const SizedBox(height: 6),
              Text(collection.summary, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _chip('${collection.count} hadith'),
                  _chip('${collection.chapterCount} chapters'),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () => _openCollection(collection),
                child: const Text('Browse chapters'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCollection(HadithCollection collection) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HadithChaptersScreen(collection: collection),
      ),
    );
  }

  Widget _chip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.gold.withOpacity(0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildCard({required Widget child, BoxDecoration? decoration}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: decoration ??
          BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
      child: child,
    );
  }

  Future<void> _shareItem(HadithItem item) async {
    final text = buildHadithShareText(
      text: item.text,
      arabic: item.arabic,
      narrator: item.narrator,
      reference: item.reference,
    );
    await Share.share(text);
  }

  Future<void> _copyItem(HadithItem item) async {
    final text = buildHadithShareText(
      text: item.text,
      arabic: item.arabic,
      narrator: item.narrator,
      reference: item.reference,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Hadith copied to clipboard')),
    );
  }
}
