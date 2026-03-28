import 'package:flutter/material.dart';
import 'package:qcf_quran/qcf_quran.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
// ignore: implementation_imports
import 'package:qcf_quran/src/header_widget.dart';
// ignore: implementation_imports
import 'package:qcf_quran/src/data/page_font_size.dart';

import '../services/quran_text_service.dart';
import '../theme/app_theme.dart';

enum _ReadMode { mushaf, digital }

class ReadQuranScreen extends StatefulWidget {
  const ReadQuranScreen({super.key});

  @override
  State<ReadQuranScreen> createState() => _ReadQuranScreenState();
}

class _ReadQuranScreenState extends State<ReadQuranScreen> {
  static const _prefLastPage = 'taqwa.quran.mushaf.last_page';
  static const _prefLastSurah = 'taqwa.quran.translation.last_surah';
  static const _prefLastIndex = 'taqwa.quran.translation.last_index';
  final QuranTextService _service = QuranTextService();
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener = ItemPositionsListener.create();
  PageController? _pageController;

  List<SurahMeta> _surahs = [];
  Map<int, List<QuranAyah>> _quran = {};
  List<_DigitalItem> _digitalItems = [];
  final Map<int, int> _surahIndex = {};
  int _selectedSurah = 1;
  bool _textLoading = true;
  bool _showTranslation = true;
  _ReadMode _mode = _ReadMode.mushaf;
  int _currentPage = 1;
  static const int _totalPages = totalPagesCount;
  bool _ignoreScrollUpdates = false;
  int _savedPage = 0;
  int _savedSurah = 0;
  int _savedIndex = -1;
  int _currentDigitalIndex = 0;
  Map<int, int> _surahToPage = {};
  double _mushafScale = 1.0;
  double _digitalScale = 1.0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentPage - 1);
    _itemPositionsListener.itemPositions.addListener(_handleDigitalScroll);
    _load();
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPage = prefs.getInt(_prefLastPage) ?? 0;
    final savedSurah = prefs.getInt(_prefLastSurah) ?? 0;
    final savedIndex = prefs.getInt(_prefLastIndex) ?? -1;
    final surahs = await _service.loadSurahMeta();
    final quran = await _service.loadQuran();
    if (!mounted) return;
    setState(() {
      _savedPage = savedPage.clamp(0, _totalPages);
      _savedSurah = savedSurah.clamp(0, 114);
      _savedIndex = savedIndex;
      _currentPage = _savedPage > 0 ? _savedPage : _currentPage;
      _pageController?.dispose();
      _pageController = PageController(initialPage: _currentPage - 1);
      _surahs = surahs;
      _quran = quran;
      _selectedSurah = _savedSurah > 0 ? _savedSurah : _surahForPage(_currentPage);
      _digitalItems = _buildDigitalItems(surahs, quran);
      _buildSurahIndex();
      _surahToPage = _buildSurahToPageMap();
      _textLoading = false;
    });
    if (_savedPage > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _jumpToSavedPage();
      });
    }
    if (_savedIndex >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _jumpToSavedDigital();
      });
    }
  }

  void _buildSurahIndex() {
    _surahIndex.clear();
    for (var i = 0; i < _digitalItems.length; i++) {
      final item = _digitalItems[i];
      if (item.isHeader) {
        _surahIndex[item.surah!.number] = i;
      }
    }
  }

  List<_DigitalItem> _buildDigitalItems(
    List<SurahMeta> surahs,
    Map<int, List<QuranAyah>> quran,
  ) {
    final items = <_DigitalItem>[];
    for (final surah in surahs) {
      items.add(_DigitalItem.header(surah));
      final ayahs = quran[surah.number] ?? const [];
      for (final ayah in ayahs) {
        items.add(_DigitalItem.ayahItem(ayah));
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Read Quran'),
      ),
      body: Column(
        children: [
          _buildTopBar(context),
          const SizedBox(height: 4),
          Expanded(
            child: _mode == _ReadMode.mushaf
                ? _buildMushafView()
                : (_textLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _buildAyahList(context)),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }
  Widget _buildTopBar(BuildContext context) {
    final selected = _surahs.firstWhere(
      (s) => s.number == _selectedSurah,
      orElse: () => const SurahMeta(
        number: 1,
        ayas: 7,
        nameArabic: '',
        nameTrans: 'Al-Faatiha',
        nameEnglish: 'The Opening',
        type: 'Meccan',
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildModeToggle(),
          const SizedBox(height: 8),
          if (_mode == _ReadMode.digital)
            Text(
              '${selected.nameTrans} • ${selected.nameEnglish}',
              style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
        ],
      ),
    );
  }
  Widget _buildModeToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _toggleButton(
              label: 'Arabic',
              selected: _mode == _ReadMode.mushaf,
              onTap: _switchToMushafMode,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _toggleButton(
              label: 'Translation',
              selected: _mode == _ReadMode.digital,
              onTap: _switchToDigitalMode,
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggleButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.teal : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }

  Widget _buildMushafView() {
    final controller = _pageController ?? PageController(initialPage: _currentPage - 1);
    _pageController ??= controller;
    return PageView.builder(
      controller: controller,
      scrollDirection: Axis.vertical,
      itemCount: _totalPages,
      onPageChanged: (index) {
        final page = index + 1;
        setState(() {
          _currentPage = page;
          _selectedSurah = _surahForPage(page);
        });
      },
      itemBuilder: (context, index) {
        final page = index + 1;
        return SizedBox.expand(
          child: IgnorePointer(
            ignoring: true,
            child: QcfPage(
              pageNumber: page,
              sp: _mushafScale,
              h: _mushafScale,
            ),
          ),
        );
      },
    );
  }

  Widget _buildAyahList(BuildContext context) {
    return ScrollablePositionedList.separated(
      itemScrollController: _itemScrollController,
      itemPositionsListener: _itemPositionsListener,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      itemCount: _digitalItems.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = _digitalItems[index];
        if (item.isHeader) {
          final surah = item.surah!;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceStrong,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Text(
                  '${surah.number}. ${surah.nameTrans}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(width: 8),
                Text(
                  surah.nameEnglish,
                  style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                ),
                const Spacer(),
                Text(
                  surah.nameArabic,
                  style: const TextStyle(
                    fontFamily: 'NotoNaskhArabic',
                    fontSize: 16,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          );
        }
        final ayah = item.ayah!;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.teal.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Ayah ${ayah.ayah}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.tealDark,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                ayah.arabic,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: 'NotoNaskhArabic',
                  fontSize: 22 * _digitalScale,
                  height: 1.8,
                  color: AppColors.ink,
                ),
              ),
              if (_showTranslation) ...[
                const SizedBox(height: 8),
                Text(
                  ayah.translation,
                  style: TextStyle(
                    fontSize: 13 * _digitalScale,
                    height: 1.5,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              _mode == _ReadMode.mushaf
                  ? 'Page $_currentPage/$_totalPages'
                  : 'Surah $_selectedSurah/114',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.tealDark,
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: _saveBookmarkNow,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.teal.withOpacity(0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(
                _isBookmarkActive ? Icons.bookmark : Icons.bookmark_border,
                size: 18,
                color: AppColors.tealDark,
              ),
            ),
          ),
          const Spacer(),
          _buildZoomControls(),
          const SizedBox(width: 8),
          SizedBox(
            width: 140,
            child: InkWell(
              onTap: _surahs.isEmpty ? null : _openSurahPicker,
              borderRadius: BorderRadius.circular(10),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Surah',
                  labelStyle: TextStyle(fontSize: 11),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _surahLabel(_selectedSurah),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _jumpToSurah(int surahNumber) {
    if (_mode != _ReadMode.digital) return;
    final index = _surahIndex[surahNumber];
    if (index == null || !_itemScrollController.isAttached) return;
    _ignoreScrollUpdates = true;
    _itemScrollController
        .scrollTo(
          index: index,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        )
        .whenComplete(() {
      _ignoreScrollUpdates = false;
    });
    _currentDigitalIndex = index;
  }

  void _handleDigitalScroll() {
    if (_ignoreScrollUpdates || _mode != _ReadMode.digital) return;
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    final firstVisible = positions
        .where((p) => p.itemTrailingEdge > 0)
        .reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b);
    final index = firstVisible.index;
    _currentDigitalIndex = index;
    for (var i = index; i >= 0; i--) {
      final item = _digitalItems[i];
      if (item.isHeader) {
        final surah = item.surah!.number;
        if (surah != _selectedSurah) {
          setState(() {
            _selectedSurah = surah;
          });
        }
        break;
      }
    }
  }

  void _jumpToSurahPage(int surahNumber) {
    final page = _surahToPage[surahNumber];
    if (page == null || _pageController == null) return;
    _pageController!.jumpToPage(page - 1);
    setState(() {
      _currentPage = page;
    });
    _saveCurrentPage();
  }

  String _surahLabel(int number) {
    final surah = _surahs.firstWhere(
      (s) => s.number == number,
      orElse: () => const SurahMeta(
        number: 1,
        ayas: 7,
        nameArabic: '',
        nameTrans: 'Al-Faatiha',
        nameEnglish: 'The Opening',
        type: 'Meccan',
      ),
    );
    return '${surah.number}. ${surah.nameTrans}';
  }

  Future<void> _openSurahPicker() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.75,
            child: ListView.separated(
              itemCount: _surahs.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final surah = _surahs[index];
                final selected = surah.number == _selectedSurah;
                return ListTile(
                  title: Text('${surah.number}. ${surah.nameTrans}'),
                  subtitle: Text(surah.nameEnglish),
                  trailing: selected ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(context, surah.number),
                );
              },
            ),
          ),
        );
      },
    );
    if (!mounted || selected == null) return;
    setState(() {
      _selectedSurah = selected;
    });
    if (_mode == _ReadMode.mushaf) {
      _jumpToSurahPage(selected);
    } else {
      _jumpToSurah(selected);
    }
  }

  Widget _buildZoomControls() {
    return Row(
      children: [
        InkWell(
          onTap: _zoomOut,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.teal.withOpacity(0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Icon(Icons.zoom_out, size: 18, color: AppColors.tealDark),
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          onTap: _zoomIn,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.teal.withOpacity(0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Icon(Icons.zoom_in, size: 18, color: AppColors.tealDark),
          ),
        ),
      ],
    );
  }

  void _zoomIn() {
    setState(() {
      if (_mode == _ReadMode.mushaf) {
        _mushafScale = (_mushafScale + 0.05).clamp(0.9, 1.5);
      } else {
        _digitalScale = (_digitalScale + 0.05).clamp(0.9, 1.5);
      }
    });
  }

  void _zoomOut() {
    setState(() {
      if (_mode == _ReadMode.mushaf) {
        _mushafScale = (_mushafScale - 0.05).clamp(0.9, 1.5);
      } else {
        _digitalScale = (_digitalScale - 0.05).clamp(0.9, 1.5);
      }
    });
  }

  void _jumpToSavedPage() {
    if (_pageController == null) return;
    if (_savedPage <= 0) return;
    final page = _savedPage.clamp(1, _totalPages);
    _pageController!.jumpToPage(page - 1);
    setState(() {
      _currentPage = page;
      _selectedSurah = _surahForPage(page);
    });
  }

  void _jumpToSavedDigital() {
    if (_mode != _ReadMode.digital) return;
    if (_savedIndex < 0 || _digitalItems.isEmpty) {
      if (_savedSurah > 0) {
        setState(() {
          _selectedSurah = _savedSurah;
        });
        _jumpToSurahWhenReady(_selectedSurah);
      }
      return;
    }
    _jumpToDigitalIndexWhenReady(
      _savedIndex.clamp(0, _digitalItems.length - 1),
    );
  }

  void _switchToMushafMode() {
    if (_mode == _ReadMode.mushaf) return;
    setState(() {
      _mode = _ReadMode.mushaf;
      _currentPage = _savedPage.clamp(1, _totalPages);
      _selectedSurah = _surahForPage(_currentPage);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncMushafPage();
    });
  }

  void _switchToDigitalMode() {
    if (_mode == _ReadMode.digital) return;
    setState(() {
      _mode = _ReadMode.digital;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _jumpToSavedDigital();
    });
  }

  void _jumpToSurahWhenReady(int surahNumber, {int retries = 6}) {
    if (!mounted || _mode != _ReadMode.digital) return;
    if (_itemScrollController.isAttached) {
      _jumpToSurah(surahNumber);
      return;
    }
    if (retries <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 60), () {
        if (!mounted) return;
        _jumpToSurahWhenReady(surahNumber, retries: retries - 1);
      });
    });
  }

  void _jumpToDigitalIndexWhenReady(int index, {int retries = 6}) {
    if (!mounted || _mode != _ReadMode.digital) return;
    if (_itemScrollController.isAttached) {
      _ignoreScrollUpdates = true;
      _itemScrollController.jumpTo(
        index: index,
      );
      _ignoreScrollUpdates = false;
      _currentDigitalIndex = index;
      return;
    }
    if (retries <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 60), () {
        if (!mounted) return;
        _jumpToDigitalIndexWhenReady(index, retries: retries - 1);
      });
    });
  }

  void _syncMushafPage() {
    if (_pageController == null) return;
    final target = _currentPage.clamp(1, _totalPages);
    _pageController!.jumpToPage(target - 1);
  }

  Future<void> _saveCurrentPage() async {
    _savedPage = _currentPage;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefLastPage, _currentPage);
  }

  Future<void> _saveBookmarkNow() async {
    if (_isBookmarkActive) {
      _savedPage = 0;
      _savedSurah = 0;
      _savedIndex = -1;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefLastPage, 0);
      await prefs.setInt(_prefLastSurah, 0);
      await prefs.setInt(_prefLastIndex, -1);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bookmark removed'), duration: Duration(seconds: 2)),
      );
      return;
    }

    if (_mode == _ReadMode.mushaf) {
      await _saveCurrentPage();
      _savedSurah = _surahForPage(_currentPage);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefLastSurah, _savedSurah);
    } else {
      final positions = _itemPositionsListener.itemPositions.value;
      if (positions.isNotEmpty) {
        final firstVisible = positions
            .where((p) => p.itemTrailingEdge > 0)
            .reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b);
        _currentDigitalIndex = firstVisible.index;
      }
      final page = _surahToPage[_selectedSurah] ?? 1;
      _savedPage = page;
      _savedSurah = _selectedSurah;
      _savedIndex = _currentDigitalIndex;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefLastPage, page);
      await prefs.setInt(_prefLastSurah, _selectedSurah);
      await prefs.setInt(_prefLastIndex, _savedIndex);
    }
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved page $_savedPage'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Map<int, int> _buildSurahToPageMap() {
    final map = <int, int>{};
    for (var page = 1; page <= _totalPages; page++) {
      final ranges = getPageData(page);
      for (final r in ranges) {
        final surah = int.parse(r['surah'].toString());
        map.putIfAbsent(surah, () => page);
      }
    }
    return map;
  }

  int _surahForPage(int page) {
    final ranges = getPageData(page);
    if (ranges.isEmpty) return 1;
    return int.tryParse(ranges.first['surah'].toString()) ?? 1;
  }

  bool get _isBookmarkActive {
    if (_mode == _ReadMode.mushaf) {
      return _savedPage > 0 && _currentPage == _savedPage;
    }
    return _savedIndex >= 0 && _currentDigitalIndex == _savedIndex;
  }
}

class _DigitalItem {
  const _DigitalItem._({this.surah, this.ayah});

  final SurahMeta? surah;
  final QuranAyah? ayah;

  bool get isHeader => surah != null;

  static _DigitalItem header(SurahMeta surah) => _DigitalItem._(surah: surah);
  static _DigitalItem ayahItem(QuranAyah ayah) => _DigitalItem._(ayah: ayah);
}



