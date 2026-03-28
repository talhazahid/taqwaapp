import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

enum LogLevel { debug, info, warn, error, critical }

class LoggingService with WidgetsBindingObserver {
  LoggingService._();

  static final LoggingService instance = LoggingService._();

  final Duration uiHangThreshold = const Duration(milliseconds: 700);
  final Duration uiHangThrottle = const Duration(seconds: 5);

  bool _initialized = false;
  bool _initializing = false;
  bool _uiHangTracking = false;
  bool _lifecycleTracking = false;
  String? _logFilePath;
  String? _sessionId;
  DateTime? _lastUiHangLoggedAt;
  Future<void> _writeQueue = Future.value();

  Future<void> initialize({
    bool enableUiHangTracking = true,
    bool enableLifecycleTracking = true,
    bool requestStoragePermission = true,
  }) async {
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      _sessionId = _sessionId ?? _generateSessionId();
      if (requestStoragePermission) {
        await _ensureStoragePermission();
      }
      _logFilePath = _logFilePath ?? await _resolveLogFilePath();
      _initialized = true;
      _initializing = false;
      info(
        'Logger initialized',
        data: {
          'logFile': _logFilePath ?? 'unknown',
          'session': _sessionId ?? 'unknown',
        },
      );
      if (enableUiHangTracking) {
        _installUiHangTracking();
      }
      if (enableLifecycleTracking) {
        _installLifecycleTracking();
      }
    } catch (error, stackTrace) {
      _initialized = false;
      _initializing = false;
      debugPrint('LoggingService init failed: $error');
      debugPrint('$stackTrace');
    }
  }

  void installErrorHandlers() {
    FlutterError.onError = (details) {
      error(
        'FlutterError',
        error: details.exception,
        stackTrace: details.stack,
        data: {
          'library': details.library ?? '',
          'context': details.context?.toDescription() ?? '',
        },
      );
      FlutterError.presentError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      critical(
        'PlatformDispatcher unhandled error',
        error: error,
        stackTrace: stack,
      );
      return true;
    };
  }

  void dispose() {
    if (_lifecycleTracking) {
      WidgetsBinding.instance.removeObserver(this);
    }
    if (_uiHangTracking) {
      SchedulerBinding.instance.removeTimingsCallback(_handleTimings);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    info('App lifecycle change', data: {'state': state.toString()});
  }

  void debug(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _queueWrite(LogLevel.debug, message, data, error, stackTrace);
  }

  void info(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _queueWrite(LogLevel.info, message, data, error, stackTrace);
  }

  void warn(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _queueWrite(LogLevel.warn, message, data, error, stackTrace);
  }

  void error(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _queueWrite(LogLevel.error, message, data, error, stackTrace);
  }

  void critical(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _queueWrite(LogLevel.critical, message, data, error, stackTrace);
  }

  String? get logFilePath => _logFilePath;

  void _queueWrite(
    LogLevel level,
    String message,
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  ) {
    final line = _formatLine(level, message, data, error, stackTrace);
    if (!_initialized || _logFilePath == null) {
      debugPrint(line);
      return;
    }
    _writeQueue = _writeQueue.then((_) => _appendLine(line));
  }

  Future<void> _appendLine(String line) async {
    final path = _logFilePath;
    if (path == null) return;
    try {
      final file = File(path);
      await file.writeAsString('$line\n', mode: FileMode.append, flush: true);
    } catch (error) {
      debugPrint('Failed to write log line: $error');
      debugPrint(line);
    }
  }

  String _formatLine(
    LogLevel level,
    String message,
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  ) {
    final timestamp = DateTime.now().toIso8601String();
    final buffer = StringBuffer();
    buffer.write(timestamp);
    buffer.write(' [');
    buffer.write(level.name.toUpperCase());
    buffer.write(']');
    if (_sessionId != null) {
      buffer.write(' [session=');
      buffer.write(_sessionId);
      buffer.write(']');
    }
    buffer.write(' ');
    buffer.write(_sanitize(message));
    if (data != null && data.isNotEmpty) {
      buffer.write(' | ');
      buffer.write(_formatData(data));
    }
    if (error != null) {
      buffer.write(' | error=');
      buffer.write(_sanitize(error.toString()));
    }
    if (stackTrace != null) {
      buffer.write(' | stack=');
      buffer.write(_sanitize(stackTrace.toString()));
    }
    return buffer.toString();
  }

  String _formatData(Map<String, Object?> data) {
    return data.entries
        .map((entry) => '${entry.key}=${_sanitize(entry.value?.toString() ?? '')}')
        .join(', ');
  }

  String _sanitize(String value) {
    return value.replaceAll('\n', '\\n').replaceAll('\r', '\\r');
  }

  String _generateSessionId() {
    final now = DateTime.now();
    final millis = now.millisecondsSinceEpoch;
    return millis.toRadixString(36);
  }

  Future<String> _resolveLogFilePath() async {
    final dateStamp = _dateStamp();
    final fileName = 'taqwapath_log_$dateStamp.txt';
    if (!kIsWeb && Platform.isAndroid) {
      final external = await getExternalStorageDirectory();
      if (external != null) {
        final dir = Directory('${external.path}/taqwapath');
        await dir.create(recursive: true);
        return '${dir.path}/$fileName';
      }
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/taqwapath');
    await dir.create(recursive: true);
    return '${dir.path}/$fileName';
  }

  Future<void> _ensureStoragePermission() async {
    if (kIsWeb || !Platform.isAndroid) return;
    // App uses app-specific storage; no runtime storage permission required.
  }

  Future<bool> _tryCreate(Directory dir) async {
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  String _dateStamp() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  void _installUiHangTracking() {
    if (_uiHangTracking) return;
    _uiHangTracking = true;
    SchedulerBinding.instance.addTimingsCallback(_handleTimings);
  }

  void _handleTimings(List<FrameTiming> timings) {
    if (!_uiHangTracking) return;
    for (final timing in timings) {
      final total = timing.totalSpan;
      if (total < uiHangThreshold) continue;
      final now = DateTime.now();
      final last = _lastUiHangLoggedAt;
      if (last != null && now.difference(last) < uiHangThrottle) {
        continue;
      }
      _lastUiHangLoggedAt = now;
      warn(
        'UI frame took too long',
        data: {
          'totalMs': total.inMilliseconds,
          'buildMs': timing.buildDuration.inMilliseconds,
          'rasterMs': timing.rasterDuration.inMilliseconds,
          'vsyncOverheadMs': timing.vsyncOverhead.inMilliseconds,
        },
      );
    }
  }

  void _installLifecycleTracking() {
    if (_lifecycleTracking) return;
    _lifecycleTracking = true;
    WidgetsBinding.instance.addObserver(this);
  }
}
