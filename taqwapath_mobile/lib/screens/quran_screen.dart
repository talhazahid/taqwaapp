import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import '../services/quran_service.dart';
import '../services/quran_player_service.dart';
import '../theme/app_theme.dart';

class QuranScreen extends StatefulWidget {
  const QuranScreen({super.key});

  @override
  State<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends State<QuranScreen> {
  final QuranService _service = QuranService();
  final QuranPlayerService _playerService = QuranPlayerService.instance;
  final TextEditingController _searchController = TextEditingController();

  static const Duration _internetCheckInterval = Duration(seconds: 30);
  static const String _defaultReciterName = 'Mishary Rashid Alafasy';
  static const String _defaultReciterPath = 'alafasy/';
  Timer? _connectivityTimer;
  bool _wasOnline = true;

  bool _userSelectedReciter = false;

  List<Reciter> _reciters = [];
  List<Surah> _surahs = [];
  List<Surah> _filtered = [];
  Reciter? _activeReciter;
  String _filter = 'all';
  Map<String, dynamic> _durations = {};

  @override
  void initState() {
    super.initState();
    _loadData();
    _startConnectivityChecks();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _connectivityTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    final reciters = await _service.fetchReciters();
    final surahs = await _service.fetchSurahs();
    final durations = await _service.loadDurations();
    if (!mounted) return;
    final activeReciter = _resolveActiveReciter(reciters);
    setState(() {
      _reciters = reciters;
      _surahs = surahs;
      _filtered = _filterSurahs(surahs);
      _durations = durations;
      _activeReciter = activeReciter;
    });
    _playerService.setQueue(surahs);
    _playerService.setReciter(activeReciter);
  }

  void _applyFilters() {
    setState(() {
      _filtered = _filterSurahs(_surahs);
    });
  }

  List<Surah> _filterSurahs(List<Surah> surahs) {
    final term = _searchController.text.toLowerCase().trim();
    return surahs.where((surah) {
      final matchesSearch =
          term.isEmpty ||
          surah.name.toLowerCase().contains(term) ||
          surah.number.toString() == term;
      final matchesFilter = _filter == 'all' || surah.revelation == _filter;
      return matchesSearch && matchesFilter;
    }).toList();
  }

  Reciter? _resolveActiveReciter(List<Reciter> reciters) {
    final current = _activeReciter;
    if (_userSelectedReciter && current != null) {
      for (final reciter in reciters) {
        if (reciter.id == current.id) {
          return reciter;
        }
      }
    }
    if (reciters.isEmpty) {
      return null;
    }
    for (final reciter in reciters) {
      if (reciter.path == _defaultReciterPath) {
        return reciter;
      }
    }
    for (final reciter in reciters) {
      final pathKey = _normalizeReciterKey(reciter.path);
      if (pathKey.contains('alafasy') || pathKey.contains('afasy')) {
        return reciter;
      }
    }
    final targetName = _normalizeReciterKey(_defaultReciterName);
    for (final reciter in reciters) {
      final nameKey = _normalizeReciterKey(reciter.name);
      if (nameKey.contains('mishary') &&
          (nameKey.contains('alafasy') || nameKey.contains('afasy'))) {
        return reciter;
      }
      if (nameKey == targetName) {
        return reciter;
      }
      if (nameKey.contains('alafasy') || nameKey.contains('afasy')) {
        return reciter;
      }
    }
    return reciters.first;
  }

  String _normalizeReciterKey(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  void _startConnectivityChecks() {
    _connectivityTimer?.cancel();
    _connectivityTimer =
        Timer.periodic(_internetCheckInterval, (_) => _checkConnectivity());
  }

  Future<void> _checkConnectivity() async {
    final online = await _hasInternetConnection();
    if (!mounted) return;
    if (online && (!_wasOnline || _surahs.length < 114 || _reciters.isEmpty)) {
      await _refreshRemoteData();
    }
    _wasOnline = online;
  }

  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('quranicaudio.com')
          .timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _refreshRemoteData() async {
    final reciters = await _service.fetchReciters();
    final surahs = await _service.fetchSurahs();
    if (!mounted) return;
    final activeReciter = _resolveActiveReciter(reciters);
    setState(() {
      _reciters = reciters;
      _surahs = surahs;
      _filtered = _filterSurahs(surahs);
      _activeReciter = activeReciter;
    });
    _playerService.setQueue(surahs);
    _playerService.setReciter(activeReciter);
  }


  Future<void> _playSurah(Surah surah) async {
    final reciter = _activeReciter;
    if (reciter == null) return;
    _playerService.setReciter(reciter);
    _playerService.setQueue(_surahs);
    await _playerService.playSurah(surah);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Listen Quran'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search surah by name or number',
                  ),
                  onChanged: (_) => _applyFilters(),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    _filterChip('all', 'All'),
                    _filterChip('makkah', 'Makkah'),
                    _filterChip('madinah', 'Madinah'),
                  ],
                ),
                const SizedBox(height: 12),
                _buildReciterCard(),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filtered.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final surah = _filtered[index];
                return _buildSurahRow(surah);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String value, String label) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() {
          _filter = value;
        });
        _applyFilters();
      },
      selectedColor: AppColors.teal.withOpacity(0.2),
    );
  }

  Widget _buildReciterCard() {
    final reciter = _activeReciter;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.mic, color: AppColors.teal),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reciter?.name ?? 'Select reciter',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                if (reciter != null)
                  Text(
                    reciter.style,
                    style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _reciters.isEmpty ? null : _openReciterPicker,
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  Widget _buildSurahRow(Surah surah) {
    final duration = _durationFor(surah);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.gold.withOpacity(0.2),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Center(child: Text(surah.number.toString())),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(surah.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  duration == null
                      ? surah.revelation.toUpperCase()
                      : '${surah.revelation.toUpperCase()} · $duration',
                  style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => _playSurah(surah),
            child: const Text('Play'),
          ),
        ],
      ),
    );
  }

  String? _durationFor(Surah surah) {
    final reciter = _activeReciter;
    if (reciter == null) return null;
    final reciters = _durations['reciters'];
    if (reciters is! Map<String, dynamic>) return null;
    final list = reciters[reciter.path];
    if (list is! List) return null;
    if (surah.number >= list.length) return null;
    final seconds = list[surah.number];
    if (seconds is! num) return null;
    final duration = Duration(seconds: seconds.round());
    return _formatDuration(duration);
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    if (hours > 0) {
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  void _openReciterPicker() {
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        var filtered = List<Reciter>.from(_reciters);
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void updateFilter(String value) {
              final term = value.trim().toLowerCase();
              setSheetState(() {
                filtered = _reciters.where((reciter) {
                  return reciter.name.toLowerCase().contains(term) ||
                      reciter.style.toLowerCase().contains(term);
                }).toList();
              });
            }

            return DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.5,
              maxChildSize: 0.9,
              builder: (context, scrollController) {
                return Container(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 12,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      TextField(
                        controller: controller,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search reciter',
                        ),
                        onChanged: updateFilter,
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.separated(
                          controller: scrollController,
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final reciter = filtered[index];
                            final selected = _activeReciter?.id == reciter.id;
                            return ListTile(
                              title: Text(
                                reciter.name,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                reciter.style,
                                style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                              ),
                              trailing: selected
                                  ? const Icon(Icons.check_circle, color: AppColors.teal)
                                  : const SizedBox.shrink(),
                              onTap: () {
                                setState(() {
                                  _activeReciter = reciter;
                                  _userSelectedReciter = true;
                                });
                                _playerService.setReciter(reciter);
                                Navigator.of(context).pop();
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    ).whenComplete(controller.dispose);
  }
}

