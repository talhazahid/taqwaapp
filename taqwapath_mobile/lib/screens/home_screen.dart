import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:intl/intl.dart';

import '../services/hadith_service.dart';
import '../services/prayer_service.dart';
import '../services/widget_service.dart';
import '../theme/app_theme.dart';
import '../utils/hadith_share.dart';
import '../widgets/next_prayer_card.dart';
import 'calendar_screen.dart';
import 'donate_screen.dart';
import 'hadith_screen.dart';
import 'qibla_compass_screen.dart';
import 'quran_screen.dart';
import 'read_quran_screen.dart';
import 'salah_screen.dart';
import 'zakat_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onNavigate,
    this.refreshListenable,
    this.initialPrayerData,
    this.initialHadith,
  });

  final ValueChanged<int>? onNavigate;
  final ValueListenable<int>? refreshListenable;
  final PrayerData? initialPrayerData;
  final HadithItem? initialHadith;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PrayerService _prayerService = PrayerService();
  final HadithService _hadithService = HadithService();

  PrayerData? _prayerData;
  PrayerMoment? _moment;
  Duration _countdown = Duration.zero;
  Timer? _timer;
  static const Duration _internetCheckInterval = Duration(seconds: 30);
  Timer? _connectivityTimer;
  bool _wasOnline = true;
  bool _loading = true;
  HadithItem? _hadith;
  VoidCallback? _refreshListener;
  String? _settingsSignature;

  @override
  void initState() {
    super.initState();
    _primeInitialData();
    if (widget.refreshListenable != null) {
      _refreshListener = () {
        unawaited(_refreshFromSettings());
      };
      widget.refreshListenable!.addListener(_refreshListener!);
    }
    _loadData();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateCountdown(),
    );
    _startConnectivityChecks();
  }

  @override
  void dispose() {
    if (_refreshListener != null) {
      widget.refreshListenable!.removeListener(_refreshListener!);
    }
    _timer?.cancel();
    _connectivityTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    final settings = await _prayerService.loadSettings();
    _settingsSignature = _buildSettingsSignature(settings);
    if (_prayerData == null) {
      final cached = await _prayerService.loadCachedPrayerTimes(
        settings: settings,
      );
      if (cached != null) {
        _applyPrayerData(cached);
      }
    }
    await _refreshPrayerData(
      showLoading: _prayerData == null,
      settings: settings,
    );
    if (_hadith == null) {
      final hadith = await _hadithService.loadDailyHadith();
      if (mounted) {
        setState(() {
          _hadith = hadith;
        });
      }
    }
  }

  void _primeInitialData() {
    final data = widget.initialPrayerData;
    if (data != null) {
      final moment = PrayerService.computeNextMoment(data.times);
      final countdown = moment.nextTime.difference(DateTime.now());
      _prayerData = data;
      _moment = moment;
      _countdown = countdown;
      _loading = false;
    }
    if (widget.initialHadith != null) {
      _hadith = widget.initialHadith;
    }
  }

  void _openSalah() {
    if (widget.onNavigate != null) {
      widget.onNavigate!(1);
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SalahScreen())).then((_) {
      if (!mounted) return;
      unawaited(_refreshFromSettings());
    });
  }

  Future<void> _refreshPrayerData({
    bool showLoading = false,
    PrayerSettings? settings,
  }) async {
    if (showLoading) {
      setState(() {
        _loading = true;
      });
    }
    final resolved = settings ?? await _prayerService.loadSettings();
    try {
      final data = await _prayerService.fetchPrayerTimes(settings: resolved);
      _applyPrayerData(data);
      await WidgetService.updatePrayerWidget(data);
    } catch (_) {
      final cached = await _prayerService.loadCachedPrayerTimes(
        settings: resolved,
      );
      if (cached != null) {
        _applyPrayerData(cached);
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _refreshFromSettings() async {
    final settings = await _prayerService.loadSettings();
    final signature = _buildSettingsSignature(settings);
    final cached = await _prayerService.loadCachedPrayerTimes(
      settings: settings,
    );
    if (cached != null &&
        (_prayerData == null ||
            cached.fetchedAt.isAfter(_prayerData!.fetchedAt))) {
      _applyPrayerData(cached);
    }
    if (signature != _settingsSignature) {
      _settingsSignature = signature;
      await _refreshPrayerData(settings: settings);
      return;
    }
    if (_isStaleForToday(cached)) {
      await _refreshPrayerData(settings: settings);
    }
  }

  bool _isStaleForToday(PrayerData? data) {
    if (data == null) return true;
    final now = DateTime.now();
    return data.fetchedAt.year != now.year ||
        data.fetchedAt.month != now.month ||
        data.fetchedAt.day != now.day;
  }

  String _buildSettingsSignature(PrayerSettings settings) {
    final city = settings.city.trim().toLowerCase();
    final country = settings.country.trim().toLowerCase();
    final lat = settings.latitude?.toStringAsFixed(4) ?? '';
    final lng = settings.longitude?.toStringAsFixed(4) ?? '';
    return '$city|$country|${settings.method}|${settings.school}|$lat|$lng';
  }

  void _applyPrayerData(PrayerData data) {
    final moment = PrayerService.computeNextMoment(data.times);
    final countdown = moment.nextTime.difference(DateTime.now());
    if (!mounted) return;
    setState(() {
      _prayerData = data;
      _moment = moment;
      _countdown = countdown;
      _loading = false;
    });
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
    if (online && (!_wasOnline || _prayerData == null)) {
      await _refreshPrayerData(showLoading: _prayerData == null);
    }
    _wasOnline = online;
  }

  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup(
        'api.aladhan.com',
      ).timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void _updateCountdown() {
    if (_prayerData == null) return;
    final now = DateTime.now();
    if (_moment == null || now.isAfter(_moment!.nextTime)) {
      _moment = PrayerService.computeNextMoment(_prayerData!.times);
    }
    setState(() {
      _countdown = _moment!.nextTime.difference(now);
    });
  }

  @override
  Widget build(BuildContext context) {
    final hijri = HijriCalendar.fromDate(DateTime.now());
    final gregorian = DateFormat('EEE, MMM d, y').format(DateTime.now());

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeader(context),
          const SizedBox(height: 12),
          _buildDateStrip(hijri, gregorian),
          const SizedBox(height: 16),
          NextPrayerCard(
            loading: _loading,
            prayerData: _prayerData,
            moment: _moment,
            countdown: _countdown,
            onTap: _openSalah,
          ),
          const SizedBox(height: 16),
          _buildPrayerChips(),
          const SizedBox(height: 20),
          _buildQuickActions(context),
          const SizedBox(height: 20),
          _buildHadithCard(context),
          const SizedBox(height: 16),
          _buildQuranCard(context),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('TaqwaPath', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox.shrink(),
      ],
    );
  }

  Widget _buildDateStrip(HijriCalendar hijri, String gregorian) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CalendarScreen()));
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.teal.withOpacity(0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.teal.withOpacity(0.2)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.calendar_today, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    '${hijri.hDay} ${hijri.longMonthName} ${hijri.hYear} Hijri',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              Text(
                gregorian,
                style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPrayerChips() {
    if (_prayerData == null) {
      return const SizedBox.shrink();
    }

    final entries = _prayerData!.times.entries.toList();
    return GestureDetector(
      onTap: _openSalah,
      behavior: HitTestBehavior.translucent,
      child: SizedBox(
        height: 72,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: entries.length,
          separatorBuilder: (context, index) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final entry = entries[index];
            final isNext = _moment?.nextName == entry.key;
            final label = PrayerService.displayPrayerName(
              entry.key,
              date: entry.value,
            );
            return SizedBox(
              width: 86,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isNext
                      ? AppColors.gold.withOpacity(0.2)
                      : AppColors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      PrayerService.formatTime(entry.value),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        color: isNext ? AppColors.goldStrong : AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final available = constraints.maxWidth - (spacing * 3);
        final actionTileWidth = (available / 4).clamp(76.0, 100.0);
        final actions = [
          _ActionTile(
            label: 'Salah',
            icon: Icons.schedule,
            width: actionTileWidth,
            onTap: _openSalah,
          ),
          _ActionTile(
            label: 'Listen Quran',
            icon: Icons.headphones,
            width: actionTileWidth,
            onTap: () {
              if (widget.onNavigate != null) {
                widget.onNavigate!(2);
              } else {
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const QuranScreen()));
              }
            },
          ),
          _ActionTile(
            label: 'Read Quran',
            icon: Icons.auto_stories,
            width: actionTileWidth,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const ReadQuranScreen())),
          ),
          _ActionTile(
            label: 'Donate',
            icon: Icons.volunteer_activism,
            width: actionTileWidth,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const DonateScreen())),
          ),
          _ActionTile(
            label: 'Hadith',
            icon: Icons.menu_book,
            width: actionTileWidth,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const HadithScreen())),
          ),
          _ActionTile(
            label: 'Calendar',
            icon: Icons.calendar_month,
            width: actionTileWidth,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const CalendarScreen())),
          ),
          _ActionTile(
            label: 'Qibla',
            icon: Icons.explore,
            width: actionTileWidth,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const QiblaCompassScreen())),
          ),
          _ActionTile(
            label: 'Zakat',
            icon: Icons.calculate,
            width: actionTileWidth,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const ZakatScreen())),
          ),
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Quick access', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: actions.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(width: spacing),
                itemBuilder: (context, index) => actions[index],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHadithCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hadith of the day',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          if (_hadith == null)
            const Text('Loading hadith...')
          else ...[
            if (_hadith!.arabic.isNotEmpty)
              Text(
                _hadith!.arabic,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontFamily: 'NotoNaskhArabic',
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(height: 8),
            Text(_hadith!.text, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text(
              _hadith!.reference,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _hadith == null
                    ? null
                    : () => _shareHadith(_hadith!),
                icon: const Icon(Icons.share, size: 18),
                label: const Text('Share'),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.copy, color: AppColors.teal),
                onPressed: _hadith == null ? null : () => _copyHadith(_hadith!),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuranCard(BuildContext context) {
    return _buildCard(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Listen Quran',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Continue your recitation',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.play_circle_fill, size: 36),
            color: AppColors.teal,
            onPressed: () {
              if (widget.onNavigate != null) {
                widget.onNavigate!(2);
              } else {
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const QuranScreen()));
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCard({
    required Widget child,
    BoxDecoration? decoration,
    EdgeInsets? padding,
  }) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration:
          decoration ??
          BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withOpacity(0.08),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
      child: child,
    );
  }

  Future<void> _shareHadith(HadithItem item) async {
    final text = buildHadithShareText(
      text: item.text,
      arabic: item.arabic,
      narrator: item.narrator,
      reference: item.reference,
    );
    await Share.share(text);
  }

  Future<void> _copyHadith(HadithItem item) async {
    final text = buildHadithShareText(
      text: item.text,
      arabic: item.arabic,
      narrator: item.narrator,
      reference: item.reference,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Hadith copied to clipboard')));
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.label,
    required this.icon,
    required this.onTap,
    this.width = 96,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: width,
        height: 76,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: AppColors.teal),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
