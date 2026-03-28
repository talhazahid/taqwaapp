import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../screens/donate_screen.dart';

import '../theme/app_theme.dart';

class PaypalDonateCard extends StatelessWidget {
  const PaypalDonateCard({
    super.key,
    this.compact = false,
    this.centered = false,
  });

  final bool compact;
  final bool centered;

  void _openDonate(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const DonateScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _openDonate(context),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 14 : 16,
          vertical: compact ? 12 : 16,
        ),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: centered
            ? _buildCenteredContent(context)
            : _buildDefaultContent(context),
      ),
    );
  }

  Widget _buildDefaultContent(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Donate',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Support TaqwaPath and keep the app running.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SvgPicture.asset(
          'assets/images/donate.svg',
          height: compact ? 26 : 30,
          fit: BoxFit.contain,
          semanticsLabel: 'Donate with PayPal',
        ),
      ],
    );
  }

  Widget _buildCenteredContent(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Donate',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Support TaqwaPath and keep the app running.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => _openDonate(context),
            borderRadius: BorderRadius.circular(8),
            child: SvgPicture.asset(
              'assets/images/donate.svg',
              height: 30,
              fit: BoxFit.contain,
              semanticsLabel: 'Donate with PayPal',
            ),
          ),
        ],
      ),
    );
  }
}
