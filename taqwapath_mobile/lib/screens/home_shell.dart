import 'dart:async';

import 'package:flutter/material.dart';

import '../services/navigation_service.dart';
import '../theme/app_theme.dart';
import 'calendar_screen.dart';
import 'home_screen.dart';
import 'more_screen.dart';
import 'quran_screen.dart';
import 'salah_screen.dart';
import '../widgets/quran_player_overlay.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.initialIndex = 0,
  });

  final int initialIndex;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _currentIndex;
  late final StreamSubscription<String> _targetSubscription;

  void _selectTab(int index) {
    setState(() {
      _currentIndex = index;
    });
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final screens = [
      HomeScreen(onNavigate: _selectTab),
      const SalahScreen(),
      const QuranScreen(),
      const CalendarScreen(),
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
          BottomNavigationBarItem(icon: Icon(Icons.calendar_month), label: 'Calendar'),
          BottomNavigationBarItem(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}
