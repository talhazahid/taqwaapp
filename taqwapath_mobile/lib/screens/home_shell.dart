import 'dart:async';

import 'package:flutter/material.dart';

import '../services/hadith_service.dart';
import '../services/navigation_service.dart';
import '../services/prayer_service.dart';
import '../theme/app_theme.dart';
import 'hadith_screen.dart';
import 'home_screen.dart';
import 'more_screen.dart';
import 'quran_screen.dart';
import 'salah_screen.dart';
import '../widgets/quran_player_overlay.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.initialIndex = 0,
    this.initialPrayerData,
    this.initialHadith,
  });

  final int initialIndex;
  final PrayerData? initialPrayerData;
  final HadithItem? initialHadith;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _currentIndex;
  late final StreamSubscription<String> _targetSubscription;
  final ValueNotifier<int> _homeRefreshTicker = ValueNotifier(0);

  void _selectTab(int index) {
    final wasHome = _currentIndex == 0;
    if (_currentIndex != index) {
      setState(() {
        _currentIndex = index;
      });
    }
    if (index == 0 && !wasHome) {
      _homeRefreshTicker.value += 1;
    }
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _targetSubscription = NavigationService.widgetTargetStream().listen((target) {
      final nextIndex = NavigationService.tabIndexForTarget(target);
      if (_currentIndex != nextIndex) {
        setState(() {
          _currentIndex = nextIndex;
        });
        if (nextIndex == 0) {
          _homeRefreshTicker.value += 1;
        }
      }
    });
    _loadInitialTarget();
  }

  Future<void> _loadInitialTarget() async {
    final initialIndex = await NavigationService.initialTabIndex();
    if (!mounted) return;
    if (_currentIndex != initialIndex) {
      setState(() {
        _currentIndex = initialIndex;
      });
    }
  }

  @override
  void dispose() {
    _targetSubscription.cancel();
    _homeRefreshTicker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final screens = [
      HomeScreen(
        onNavigate: _selectTab,
        refreshListenable: _homeRefreshTicker,
        initialPrayerData: widget.initialPrayerData,
        initialHadith: widget.initialHadith,
      ),
      const SalahScreen(),
      const QuranScreen(),
      const HadithScreen(),
      const MoreScreen(),
    ];
    return Scaffold(
      body: QuranPlayerOverlay(
        bottomOffset: kBottomNavigationBarHeight + bottomInset + 12,
        child: IndexedStack(index: _currentIndex, children: screens),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.teal,
        unselectedItemColor: AppColors.inkMuted,
        onTap: _selectTab,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.schedule), label: 'Salah'),
          BottomNavigationBarItem(icon: Icon(Icons.headphones), label: 'Quran'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Hadees'),
          BottomNavigationBarItem(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}
