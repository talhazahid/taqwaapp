import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/adhan_player_service.dart';
import '../services/adhan_alarm_service.dart';
import '../services/logging_service.dart';
import '../services/notification_service.dart';

class AdhanScreen extends StatefulWidget {
  const AdhanScreen({
    super.key,
    required this.prayerName,
    required this.prayerTime,
    required this.location,
    this.adhanAssetKey,
    this.displayName,
    this.autoPlay = false,
    this.onDismiss,
    this.showDismiss = true,
    this.showDetails = true,
    this.titleOverride,
  });

  final String prayerName;
  final String prayerTime;
  final String location;
  final String? adhanAssetKey;
  final String? displayName;
  final bool autoPlay;
  final VoidCallback? onDismiss;
  final bool showDismiss;
  final bool showDetails;
  final String? titleOverride;

  @override
  State<AdhanScreen> createState() => _AdhanScreenState();
}

class _AdhanScreenState extends State<AdhanScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rotationAnimation;
  final AdhanPlayerService _adhanPlayer = AdhanPlayerService.instance;
  StreamSubscription<String?>? _stopSubscription;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 20),
      vsync: this,
    )..repeat();

    _scaleAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _rotationAnimation = Tween<double>(begin: 0, end: 2 * math.pi).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.linear,
      ),
    );

    _stopSubscription = NotificationService.adhanStopStream.listen((name) {
      if (!mounted) return;
      if (name == null || name == widget.prayerName) {
        _handleDismiss();
      }
    });

    if (widget.autoPlay) {
      LoggingService.instance.info(
        'Adhan screen auto-play triggered',
        data: {
          'prayerName': widget.prayerName,
          'prayerTime': widget.prayerTime,
        },
      );
      _startAdhan();
    }
  }

  Future<void> _startAdhan() async {
    String adhanKey = widget.adhanAssetKey ?? '';
    if (adhanKey.isEmpty) {
      adhanKey = await NotificationService.loadSelectedAdhanSound();
    }
    LoggingService.instance.info(
      'Adhan screen starting playback',
      data: {
        'prayerName': widget.prayerName,
        'adhanKey': adhanKey,
      },
    );

    await _adhanPlayer.playAdhan(
      prayerName: widget.prayerName,
      adhanAssetKey: adhanKey,
    );
  }

  @override
  void dispose() {
    _stopSubscription?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleDismiss() async {
    LoggingService.instance.info(
      'Adhan screen dismissed',
      data: {'prayerName': widget.prayerName},
    );
    await AdhanAlarmService.stopPlayback();
    await _adhanPlayer.stop();
    if (widget.prayerName == 'Test') {
      await NotificationService.cancelTestAdhanNotification();
    }
    if (widget.onDismiss != null) {
      widget.onDismiss!();
    } else {
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false,
      child: Scaffold(
        body: SizedBox.expand(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF6FA9BC),
                  Color(0xFF8BB8C5),
                  Color(0xFFB8C7A6),
                  Color(0xFFD4C598),
                ],
                stops: [0.0, 0.3, 0.6, 1.0],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildDecorativePattern(),
                SafeArea(child: _buildContent()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDecorativePattern() {
    return Positioned.fill(
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Transform.scale(
              scale: _scaleAnimation.value,
              child: Transform.rotate(
                angle: _rotationAnimation.value,
                child: child,
              ),
            );
          },
          child: CustomPaint(
            size: const Size(300, 300),
            painter: IslamicPatternPainter(),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final showDismiss = widget.showDismiss;
    final showDetails = widget.showDetails;
    final titleOverride = widget.titleOverride;
    if (!showDismiss && !showDetails && titleOverride != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildCenterIcon(),
            const SizedBox(height: 24),
            _buildTitle(titleOverride),
          ],
        ),
      );
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Spacer(flex: 2),
        _buildCenterIcon(),
        const SizedBox(height: 40),
        if (titleOverride != null)
          _buildTitle(titleOverride)
        else if (showDetails)
          _buildPrayerInfo(),
        if (showDetails && titleOverride == null) ...[
          const SizedBox(height: 8),
          _buildLocationInfo(),
        ],
        const Spacer(flex: 3),
        if (showDismiss) _buildActionButtons(),
        if (showDismiss) const SizedBox(height: 60),
      ],
    );
  }

  Widget _buildCenterIcon() {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 160,
          height: 160,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.15),
          ),
        ),
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.25),
          ),
          child: const Icon(
            Icons.mosque,
            size: 60,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildPrayerInfo() {
    final label = widget.displayName ?? widget.prayerName;
    return Column(
      children: [
        Text(
          '$label - ${widget.prayerTime}',
          style: TextStyle(
            fontFamily: 'Sora',
            fontSize: 32,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: 0.5,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontFamily: 'Sora',
        fontSize: 36,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        letterSpacing: 1.2,
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _buildLocationInfo() {
    final label = widget.displayName ?? widget.prayerName;
    return Text(
      '${widget.location} | Athan of $label',
      style: TextStyle(
        fontFamily: 'Sora',
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: Colors.white.withOpacity(0.95),
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _buildActionButtons() {
    return Center(
      child: _buildCircularButton(
        label: 'Dismiss',
        color: const Color(0xFF5A6B5E),
        onTap: _handleDismiss,
      ),
    );
  }

  Widget _buildCircularButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 120,
        height: 120,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withOpacity(0.3),
        ),
        child: Center(
          child: Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withOpacity(0.5),
              border: Border.all(
                color: Colors.white.withOpacity(0.6),
                width: 2,
              ),
            ),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Sora',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class IslamicPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    for (int i = 1; i <= 8; i++) {
      final radius = (maxRadius / 8) * i;
      canvas.drawCircle(center, radius, paint);
    }

    const petalCount = 16;
    for (int i = 0; i < petalCount; i++) {
      final angle = (2 * math.pi / petalCount) * i;
      final startX = center.dx + math.cos(angle) * maxRadius * 0.3;
      final startY = center.dy + math.sin(angle) * maxRadius * 0.3;
      final endX = center.dx + math.cos(angle) * maxRadius;
      final endY = center.dy + math.sin(angle) * maxRadius;

      canvas.drawLine(
        Offset(startX, startY),
        Offset(endX, endY),
        paint,
      );
    }

    for (int i = 0; i < petalCount; i++) {
      final angle = (2 * math.pi / petalCount) * i;
      final petalRadius = maxRadius * 0.15;
      final petalX = center.dx + math.cos(angle) * maxRadius * 0.7;
      final petalY = center.dy + math.sin(angle) * maxRadius * 0.7;

      canvas.drawCircle(Offset(petalX, petalY), petalRadius, paint);
    }

    final starPaint = Paint()
      ..color = Colors.white.withOpacity(0.2)
      ..style = PaintingStyle.fill;

    const starPoints = 8;
    final outerRadius = maxRadius * 0.25;
    final innerRadius = maxRadius * 0.12;

    final path = Path();
    for (int i = 0; i < starPoints * 2; i++) {
      final angle = (math.pi / starPoints) * i;
      final radius = i.isEven ? outerRadius : innerRadius;
      final x = center.dx + math.cos(angle - math.pi / 2) * radius;
      final y = center.dy + math.sin(angle - math.pi / 2) * radius;

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, starPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
