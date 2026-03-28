import 'dart:async';

import 'package:flutter/services.dart';

class AdhanIntentService {
  static const MethodChannel _methodChannel =
      MethodChannel('com.taqwapath/adhan_payload');
  static const EventChannel _eventChannel =
      EventChannel('com.taqwapath/adhan_events');

  static Future<String?> consumeLaunchPayload() async {
    try {
      final payload =
          await _methodChannel.invokeMethod<String>('consumeAdhanPayload');
      if (payload != null && payload.isNotEmpty) {
        return payload;
      }
    } catch (_) {}
    return null;
  }

  static Stream<String> payloadStream() {
    return _eventChannel
        .receiveBroadcastStream()
        .map((event) => event?.toString())
        .where((payload) => payload != null && payload.isNotEmpty)
        .cast<String>();
  }
}
