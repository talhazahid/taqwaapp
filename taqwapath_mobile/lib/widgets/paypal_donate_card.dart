import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

class PaypalDonateCard extends StatelessWidget {
  const PaypalDonateCard({super.key, this.compact = false});

  static const String _donateUrl =
      'https://www.paypal.com/donate?hosted_button_id=RCB59YCUHYHSQ';

  final bool compact;

  Future<void> _openDonate(BuildContext context) async {
    final uri = Uri.parse(_donateUrl);
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open PayPal right now.')),
      );
    }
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
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Support TaqwaPath',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Please support us in running this app and website.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.inkMuted,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'DO NOT SEND ZAKAT.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.goldStrong,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SvgPicture.asset(
              'assets/images/paypal_donate.svg',
              height: compact ? 32 : 38,
              fit: BoxFit.contain,
              semanticsLabel: 'Donate',
            ),
          ],
        ),
      ),
    );
  }
}
