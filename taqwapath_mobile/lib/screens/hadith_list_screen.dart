import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../services/hadith_service.dart';
import '../theme/app_theme.dart';
import '../utils/hadith_share.dart';
import '../widgets/paypal_donate_card.dart';
import '../widgets/quran_player_overlay.dart';

class HadithListScreen extends StatefulWidget {
  const HadithListScreen({
    super.key,
    required this.collection,
    required this.chapter,
  });

  final HadithCollection collection;
  final HadithChapter chapter;

  @override
  State<HadithListScreen> createState() => _HadithListScreenState();
}

class _HadithListScreenState extends State<HadithListScreen> {
  final HadithService _service = HadithService();
  List<HadithEntry> _hadiths = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadHadiths();
  }

  Future<void> _loadHadiths() async {
    final hadiths = await _service.loadHadithsForChapter(widget.collection.slug, widget.chapter.id);
    if (!mounted) return;
    setState(() {
      _hadiths = hadiths;
      _loading = false;
    });
  }

  Future<void> _share(HadithEntry entry) async {
    final text = buildHadithShareText(
      text: entry.text,
      arabic: entry.arabic,
      narrator: entry.narrator,
      reference: entry.reference,
    );
    await Share.share(text);
  }

  Future<void> _copy(HadithEntry entry) async {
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
    final title = widget.chapter.title;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.collection.title),
            Text(
              'Chapter ${widget.chapter.id}: $title',
              style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
      body: QuranPlayerOverlay(
        bottomOffset: MediaQuery.of(context).padding.bottom + 12,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _hadiths.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: const [
                      SizedBox(height: 40),
                      Center(child: Text('No hadiths found for this chapter.')),
                      SizedBox(height: 24),
                      PaypalDonateCard(compact: true),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _hadiths.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      if (index == _hadiths.length) {
                        return const PaypalDonateCard(compact: true);
                      }
                      final entry = _hadiths[index];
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
                              'Hadith ${entry.number}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            if (entry.narrator.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  entry.narrator,
                                  style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                                ),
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
                            Text(entry.text, style: Theme.of(context).textTheme.bodyMedium),
                            if (entry.reference.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  entry.reference,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _share(entry),
                                  icon: const Icon(Icons.share, size: 18),
                                  label: const Text('Share'),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.copy, color: AppColors.teal),
                                  onPressed: () => _copy(entry),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
