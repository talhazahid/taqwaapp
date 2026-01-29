import 'package:flutter/material.dart';

import '../services/hadith_service.dart';
import '../theme/app_theme.dart';
import '../widgets/paypal_donate_card.dart';
import '../widgets/quran_player_overlay.dart';
import 'hadith_list_screen.dart';

class HadithChaptersScreen extends StatefulWidget {
  const HadithChaptersScreen({super.key, required this.collection});

  final HadithCollection collection;

  @override
  State<HadithChaptersScreen> createState() => _HadithChaptersScreenState();
}

class _HadithChaptersScreenState extends State<HadithChaptersScreen> {
  final HadithService _service = HadithService();
  List<HadithChapter> _chapters = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadChapters();
  }

  Future<void> _loadChapters() async {
    final chapters = await _service.loadChapters(widget.collection.slug);
    if (!mounted) return;
    setState(() {
      _chapters = chapters;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.collection.title),
            Text(
              '${widget.collection.chapterCount} chapters',
              style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
      body: QuranPlayerOverlay(
        bottomOffset: MediaQuery.of(context).padding.bottom + 12,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _chapters.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index == _chapters.length) {
                    return const PaypalDonateCard(compact: true);
                  }
                  final chapter = _chapters[index];
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => HadithListScreen(
                              collection: widget.collection,
                              chapter: chapter,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.teal.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  chapter.id.toString(),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    chapter.title,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  if (chapter.titleArabic.isNotEmpty)
                                    Text(
                                      chapter.titleArabic,
                                      style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                                    ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${chapter.hadithCount} hadiths',
                                    style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
