import 'dart:async';

import 'package:flutter/material.dart';

import '../services/notification_service.dart';
import '../theme/app_theme.dart';

class TestAdhanScreen extends StatefulWidget {
  const TestAdhanScreen({super.key});

  @override
  State<TestAdhanScreen> createState() => _TestAdhanScreenState();
}

class _TestAdhanScreenState extends State<TestAdhanScreen> {
  static const Duration _testDuration = Duration(seconds: 10);

  Timer? _timer;
  Duration _remaining = Duration.zero;
  DateTime? _targetTime;
  bool _running = false;
  String? _statusMessage;
  _TestAdhanMode _mode = _TestAdhanMode.soundOnly;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _startTest() async {
    setState(() {
      _statusMessage = null;
    });
    final vibrateOnly = _mode == _TestAdhanMode.vibrateOnly;
    final vibrateWithSound = _mode == _TestAdhanMode.vibrateAndSound;
    try {
      await NotificationService.scheduleTestAdhanNotification(
        delay: _testDuration,
        vibrateOnly: vibrateOnly,
        vibrateWithSound: vibrateWithSound,
      );
      setState(() {
        _statusMessage = 'Test scheduled.';
      });
    } catch (error) {
      setState(() {
        _statusMessage = 'Schedule error: $error';
      });
      return;
    }
    final target = DateTime.now().add(_testDuration);
    _timer?.cancel();
    setState(() {
      _targetTime = target;
      _remaining = _testDuration;
      _running = true;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = target.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        _timer?.cancel();
        if (!mounted) return;
        setState(() {
          _remaining = Duration.zero;
          _running = false;
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _remaining = remaining;
      });
    });
  }

  Future<void> _cancelTest() async {
    _timer?.cancel();
    await NotificationService.cancelTestAdhanNotification();
    if (!mounted) return;
    setState(() {
      _remaining = Duration.zero;
      _running = false;
      _targetTime = null;
      _statusMessage = 'Test notification canceled.';
    });
  }

  String _formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final scheduledTime = _targetTime;
    return Scaffold(
      appBar: AppBar(title: const Text('Test Adhan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '10 second test',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tap start to schedule a test Adhan notification in 10 seconds.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 16),
                _buildModeSelector(),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _running
                            ? 'Countdown: ${_formatDuration(_remaining)}'
                            : 'Countdown: 00:10',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (scheduledTime != null && _running)
                      Text(
                        'Scheduled ${TimeOfDay.fromDateTime(scheduledTime).format(context)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage!,
                    style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _running ? null : _startTest,
                        child: const Text('Start'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _running ? _cancelTest : null,
                        child: const Text('Cancel'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _buildModeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Test mode',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        _buildModeTile(
          label: 'Sound only',
          value: _TestAdhanMode.soundOnly,
        ),
        _buildModeTile(
          label: 'Vibrate only',
          value: _TestAdhanMode.vibrateOnly,
        ),
        _buildModeTile(
          label: 'Vibrate + sound',
          value: _TestAdhanMode.vibrateAndSound,
        ),
      ],
    );
  }

  Widget _buildModeTile({
    required String label,
    required _TestAdhanMode value,
  }) {
    return RadioListTile<_TestAdhanMode>(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: value,
      groupValue: _mode,
      activeColor: AppColors.teal,
      onChanged: (value) {
        if (value == null || _running) return;
        setState(() {
          _mode = value;
        });
      },
    );
  }
}

enum _TestAdhanMode { soundOnly, vibrateOnly, vibrateAndSound }
