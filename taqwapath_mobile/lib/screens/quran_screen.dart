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
  static const String _defaultReciterPath = 'mishaari_raashid_al_3afaasee/';
  static const String _reciterAbdulBasit = 'abdul_basit';
  static const String _reciterMishaari = 'mishaari';
  static const String _typeRecitation = 'recitation';
  static const String _typeRecitationWithTranslation =
      'recitation_with_translation';

  static const Map<String, String> _reciterLabels = {
    _reciterMishaari: 'Mishary Rashid Alafasy',
    _reciterAbdulBasit: 'Abdul Basit',
  };

  static const Map<String, String> _typeLabels = {
    _typeRecitation: 'Recitation',
    _typeRecitationWithTranslation: 'Recitation with translation',
  };

  static const Map<String, Map<String, String>> _pathByReciterAndType = {
    _reciterAbdulBasit: {
      _typeRecitation: 'abdul_basit_murattal/',
      _typeRecitationWithTranslation: 'abdulbasit_w_ibrahim_walk_si/',
    },
    _reciterMishaari: {
      _typeRecitation: 'mishaari_raashid_al_3afaasee/',
      _typeRecitationWithTranslation: 'mishaari_w_ibrahim_walk_si/',
    },
  };

  Timer? _connectivityTimer;
  bool _wasOnline = true;

  String _selectedReciterKey = _reciterMishaari;
  String _selectedRecitationTypeKey = _typeRecitation;

  List<Reciter> _reciters = [];
  List<Surah> _surahs = [];
  List<Surah> _filtered = [];
  Reciter? _activeReciter;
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
    final activeReciter =
        _resolveReciterFromSelection(reciters) ??
        _resolveDefaultReciter(reciters);
    setState(() {
      _reciters = reciters;
      _surahs = surahs;
      _filtered = _filterSurahs(surahs);
      _durations = durations;
      _activeReciter = activeReciter;
      _syncSelectionFromReciter(activeReciter);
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
      return matchesSearch;
    }).toList();
  }

  String _desiredReciterPath(String reciterKey, String typeKey) {
    final byType = _pathByReciterAndType[reciterKey];
    final path = byType == null ? null : byType[typeKey];
    return path ?? _defaultReciterPath;
  }

  Reciter? _resolveReciterFromSelection(List<Reciter> reciters) {
    final desired = _desiredReciterPath(
      _selectedReciterKey,
      _selectedRecitationTypeKey,
    );
    for (final reciter in reciters) {
      if (reciter.path == desired) return reciter;
    }
    return null;
  }

  Reciter? _resolveDefaultReciter(List<Reciter> reciters) {
    for (final reciter in reciters) {
      if (reciter.path == _defaultReciterPath) return reciter;
    }
    return reciters.isEmpty ? null : reciters.first;
  }

  void _syncSelectionFromReciter(Reciter? reciter) {
    final path = reciter?.path;
    if (path == null) return;
    for (final reciterKey in _pathByReciterAndType.keys) {
      final byType = _pathByReciterAndType[reciterKey]!;
      for (final typeKey in byType.keys) {
        if (byType[typeKey] == path) {
          _selectedReciterKey = reciterKey;
          _selectedRecitationTypeKey = typeKey;
          return;
        }
      }
    }
  }

  void _setSelection({String? reciterKey, String? recitationTypeKey}) {
    final nextReciterKey = reciterKey ?? _selectedReciterKey;
    final nextTypeKey = recitationTypeKey ?? _selectedRecitationTypeKey;
    final desiredPath = _desiredReciterPath(nextReciterKey, nextTypeKey);
    Reciter? resolved;
    for (final reciter in _reciters) {
      if (reciter.path == desiredPath) {
        resolved = reciter;
        break;
      }
    }
    setState(() {
      _selectedReciterKey = nextReciterKey;
      _selectedRecitationTypeKey = nextTypeKey;
      if (resolved != null) {
        _activeReciter = resolved;
      }
    });
    if (resolved != null) {
      _playerService.setReciter(resolved);
    }
  }

  void _startConnectivityChecks() {
    _connectivityTimer?.cancel();
    _connectivityTimer = Timer.periodic(
      _internetCheckInterval,
      (_) => _checkConnectivity(),
    );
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
    const hosts = ['taqwapath.com', 'quranicaudio.com'];
    for (final host in hosts) {
      try {
        final result = await InternetAddress.lookup(
          host,
        ).timeout(const Duration(seconds: 3));
        if (result.isNotEmpty && result.first.rawAddress.isNotEmpty) {
          return true;
        }
      } catch (_) {
        // Try next host.
      }
    }
    return false;
  }

  Future<void> _refreshRemoteData() async {
    final reciters = await _service.fetchReciters();
    final surahs = await _service.fetchSurahs();
    if (!mounted) return;
    final activeReciter =
        _resolveReciterFromSelection(reciters) ??
        _resolveDefaultReciter(reciters);
    setState(() {
      _reciters = reciters;
      _surahs = surahs;
      _filtered = _filterSurahs(surahs);
      _activeReciter = activeReciter;
      _syncSelectionFromReciter(activeReciter);
    });
    _playerService.setQueue(surahs);
    _playerService.setReciter(activeReciter);
  }

  Future<void> _playSurah(Surah surah) async {
    final reciter = _activeReciter;
    if (reciter == null) return;

    final online = await _hasInternetConnection();
    if (!mounted) return;
    if (!online) {
      _showConnectivityErrorMessage(retrySurah: surah);
      return;
    }

    _playerService.setReciter(reciter);
    _playerService.setQueue(_surahs);
    final result = await _playerService.playSurah(surah);
    if (!mounted || result.started) return;
    if (result.isConnectivityFailure) {
      _showConnectivityErrorMessage(retrySurah: surah);
      return;
    }
    _showPlaybackFailedMessage();
  }

  void _showConnectivityErrorMessage({required Surah retrySurah}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        duration: const Duration(seconds: 6),
        content: _buildPlaybackMessageCard(
          icon: Icons.wifi_off_rounded,
          iconColor: AppColors.goldStrong,
          title: 'Internet needed for Quran audio',
          message:
              'Quran recitations are streamed online. Check your connection and tap retry.',
          actionLabel: 'Retry',
          onActionTap: () => _playSurah(retrySurah),
        ),
      ),
    );
  }

  void _showPlaybackFailedMessage() {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        duration: const Duration(seconds: 5),
        content: _buildPlaybackMessageCard(
          icon: Icons.info_outline_rounded,
          iconColor: AppColors.tealDark,
          title: 'Unable to start audio',
          message: 'Please try again in a moment.',
        ),
      ),
    );
  }

  Widget _buildPlaybackMessageCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onActionTap,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onActionTap != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onActionTap,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.tealDark,
                minimumSize: const Size(0, 0),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Listen Quran')),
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

  Widget _buildReciterCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final menuWidth = constraints.maxWidth;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildLabeledPopupMenu(
                  label: 'Reciter',
                  selectedKey: _selectedReciterKey,
                  selectedLabel:
                      _reciterLabels[_selectedReciterKey] ?? 'Select reciter',
                  options: _reciterLabels,
                  menuWidth: menuWidth,
                  onSelected: (value) => _setSelection(reciterKey: value),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildLabeledPopupMenu(
                  label: 'Recitation type',
                  selectedKey: _selectedRecitationTypeKey,
                  selectedLabel:
                      _typeLabels[_selectedRecitationTypeKey] ?? 'Select type',
                  options: _typeLabels,
                  menuWidth: menuWidth,
                  onSelected: (value) =>
                      _setSelection(recitationTypeKey: value),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLabeledPopupMenu({
    required String label,
    required String selectedKey,
    required String selectedLabel,
    required Map<String, String> options,
    required double menuWidth,
    required ValueChanged<String> onSelected,
  }) {
    return PopupMenuButton<String>(
      tooltip: '',
      position: PopupMenuPosition.under,
      color: AppColors.white,
      constraints: BoxConstraints.tightFor(width: menuWidth),
      onSelected: onSelected,
      itemBuilder: (context) {
        return options.entries.map((entry) {
          final selected = entry.key == selectedKey;
          return PopupMenuItem<String>(
            value: entry.key,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    entry.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_circle,
                    color: AppColors.teal,
                    size: 18,
                  ),
              ],
            ),
          );
        }).toList();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: AppColors.inkMuted,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selectedLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.keyboard_arrow_down,
                  color: AppColors.inkMuted,
                ),
              ],
            ),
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
              color: AppColors.gold.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Center(child: Text(surah.number.toString())),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  surah.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  duration == null
                      ? surah.revelation.toUpperCase()
                      : '${surah.revelation.toUpperCase()} · $duration',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.inkMuted,
                  ),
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
}
