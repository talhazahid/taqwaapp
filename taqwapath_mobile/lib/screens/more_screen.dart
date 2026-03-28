import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'about_screen.dart';
import 'calendar_screen.dart';
import 'notification_settings_screen.dart';
import 'qibla_compass_screen.dart';
import 'read_quran_screen.dart';
import 'zakat_screen.dart';
import 'donate_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildGrid(context),
        ],
      ),
    );
  }

  Widget _buildGrid(BuildContext context) {
    final items = [
      _MoreItem(
        icon: Icons.calendar_month,
        title: 'Calendar',
        subtitle: 'Islamic (Hijri) calendar',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const CalendarScreen())),
      ),
      _MoreItem(
        icon: Icons.menu_book,
        title: 'Read Quran',
        subtitle: 'Offline reading',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const ReadQuranScreen())),
      ),
      _MoreItem(
        icon: Icons.calculate,
        title: 'Zakat Calculator',
        subtitle: 'Estimate your zakat due',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const ZakatScreen())),
      ),
      _MoreItem(
        icon: Icons.explore,
        title: 'Qibla Compass',
        subtitle: 'Direction to Makkah',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const QiblaCompassScreen()),
        ),
      ),
      _MoreItem(
        icon: Icons.notifications,
        title: 'Notification Settings',
        subtitle: 'Manage adhan reminders',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const NotificationSettingsScreen(),
          ),
        ),
      ),
      _MoreItem(
        icon: Icons.info_outline,
        title: 'About TaqwaPath',
        subtitle: 'Version 1.0.0',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const AboutScreen())),
      ),
      _MoreItem(
        icon: Icons.favorite_border,
        title: 'Donate',
        subtitle: 'Support TaqwaPath',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const DonateScreen())),
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.4,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) => _buildGridTile(items[index]),
    );
  }

  Widget _buildGridTile(_MoreItem item) {
    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.teal.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, color: AppColors.teal),
            ),
            const SizedBox(height: 8),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              item.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreItem {
  const _MoreItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}
