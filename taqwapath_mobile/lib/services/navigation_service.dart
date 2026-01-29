import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NavigationService {
  static const _methodChannel = MethodChannel('com.taqwapath/navigation');
  static const _eventChannel = EventChannel('com.taqwapath/navigation_events');

  static const _targetSalah = 'salah_screen';
  static const _targetNext = 'next_prayer';

  static Future<int> initialTabIndex() async {
    final target = await _consumeInitialTarget();
    return tabIndexForTarget(target);
  }

  static Stream<String> widgetTargetStream() {
    return _eventChannel
        .receiveBroadcastStream()
        .map((event) => event?.toString())
        .where((target) => target != null && target.isNotEmpty)
        .cast<String>();
  }

  static int tabIndexForTarget(String? target) {
    if (target == _targetSalah || target == _targetNext) {
      return 1;
    }
    return 0;
  }

  static Future<String?> _consumeInitialTarget() async {
    try {
      final target = await _methodChannel.invokeMethod<String>('getWidgetTarget');
      if (target != null && target.isNotEmpty) {
        return target;
      }
    } catch (error) {
      debugPrint('NavigationService: failed to read widget target: $error');
    }
    return null;
  }
}
