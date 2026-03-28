import 'package:flutter/services.dart';

import 'logging_service.dart';

class DeviceStateService {
  DeviceStateService._();

  static const MethodChannel _channel =
      MethodChannel('com.taqwapath/device_state');

  static Future<bool> isDeviceLocked() async {
    try {
      final result = await _channel.invokeMethod<bool>('isDeviceLocked');
      return result ?? false;
    } on PlatformException {
      LoggingService.instance.warn('Device lock state check failed');
      return false;
    }
  }

  static Future<bool> consumeLaunchWasLocked() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('consumeLaunchWasLocked');
      return result ?? false;
    } on PlatformException {
      LoggingService.instance.warn('consumeLaunchWasLocked failed');
      return false;
    }
  }
}
