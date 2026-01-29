import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/paypal_donate_card.dart';
import 'about_screen.dart';
import 'hadith_screen.dart';
import 'notification_settings_screen.dart';
import 'qibla_compass_screen.dart';
import 'test_adhan_screen.dart';
import 'zakat_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('More'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildTile(
            context,
            icon: Icons.menu_book,
            title: 'Hadith Library',
            subtitle: 'Browse collections and daily hadith',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HadithScreen())),
          ),
          _buildTile(
            context,
            icon: Icons.calculate,
            title: 'Zakat Calculator',
            subtitle: 'Estimate your zakat due',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ZakatScreen())),
          ),
          _buildTile(
            context,
            icon: Icons.explore,
            title: 'Qibla Compass',
            subtitle: 'Real-time direction to Makkah',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const QiblaCompassScreen()),
            ),
          ),
          _buildTile(
            context,
            icon: Icons.notifications,
            title: 'Notification Settings',
            subtitle: 'Manage adhan reminders',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
            ),
          ),
          _buildTile(
            context,
            icon: Icons.timer,
            title: 'Test Adhan',
            subtitle: 'Schedule a 1-minute test notification',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TestAdhanScreen()),
            ),
          ),
          _buildTile(
            context,
            icon: Icons.info_outline,
            title: 'About TaqwaPath',
            subtitle: 'Version 1.0.0',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AboutScreen()),
            ),
          ),
          const SizedBox(height: 12),
          const PaypalDonateCard(),
        ],
      ),
    );
  }

  Widget _buildTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: ListTile(
        leading: Icon(icon, color: AppColors.teal),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

