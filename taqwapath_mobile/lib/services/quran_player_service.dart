import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../models/media_item.dart';
import 'media_control_service.dart';
import 'quran_service.dart';

class QuranTrack {
  const QuranTrack({required this.surah, required this.reciter});

  final Surah surah;
  final Reciter reciter;
}

enum QuranPlaybackFailureReason { connectivity, unavailable, unknown }

class QuranPlaybackResult {
  const QuranPlaybackResult._({
    required this.started,
    this.reason,
    this.debugMessage,
  });

  const QuranPlaybackResult.success() : this._(started: true);

  const QuranPlaybackResult.failure({
    required QuranPlaybackFailureReason reason,
    String? debugMessage,
  }) : this._(started: false, reason: reason, debugMessage: debugMessage);

  final bool started;
  final QuranPlaybackFailureReason? reason;
  final String? debugMessage;

  bool get isConnectivityFailure =>
      !started && reason == QuranPlaybackFailureReason.connectivity;
}

class QuranPlayerService {
  QuranPlayerService._() {
    _initAudioSession();
    _player.processingStateStream.listen((state) async {
      if (state == ProcessingState.completed) {
        await _handleCompletion();
      }
    });
  }

  static final QuranPlayerService instance = QuranPlayerService._();

  Future<void> _initAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      // Set up method call handler for media session callbacks
      _setupMediaSessionCallbacks();

      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(0.5);
              break;
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              _resumeAfterInterruption = _player.playing;
              isPlaying = false;
              _player.pause();
              // Keep Android media notification/session in sync when playback is paused externally.
              unawaited(MediaControlService.pauseQuran());
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(1.0);
              break;
            case AudioInterruptionType.pause:
              if (_resumeAfterInterruption) {
                isPlaying = true;
                _player.play();
                // Keep Android media notification/session in sync when playback resumes.
                unawaited(MediaControlService.resumeQuran());
              }
              _resumeAfterInterruption = false;
              break;
            case AudioInterruptionType.unknown:
              _resumeAfterInterruption = false;
              break;
          }
        }
      });

      session.becomingNoisyEventStream.listen((_) {
        isPlaying = false;
        _player.pause();
        // Keep Android media notification/session in sync when playback is paused externally.
        unawaited(MediaControlService.pauseQuran());
      });
    } catch (e) {
      debugPrint('Error initializing audio session: $e');
    }
  }

  void _setupMediaSessionCallbacks() {
    // Set up a method channel to receive callbacks from Android media session
    const MethodChannel mediaChannel = MethodChannel(
      'com.taqwapath/media_control',
    );
    mediaChannel.setMethodCallHandler((call) async {
      debugPrint('Media control callback: ${call.method}');
      switch (call.method) {
        case 'onPlay':
          isPlaying = true;
          await _player.play();
          await MediaControlService.resumeQuran();
          break;
        case 'onPause':
          isPlaying = false;
          await _player.pause();
          await MediaControlService.pauseQuran();
          break;
        case 'onNext':
          await playNext();
          break;
        case 'onPrevious':
          await playPrevious();
          break;
        case 'onStop':
          unawaited(stopAndClear());
          break;
        case 'onSeek':
          final position = call.arguments['position'] as int?;
          if (position != null) {
            await _player.seek(Duration(milliseconds: position));
          }
          break;
      }
    });
  }

  final AudioPlayer _player = AudioPlayer();
  final QuranService _service = QuranService();
  final ValueNotifier<QuranTrack?> currentTrack = ValueNotifier<QuranTrack?>(
    null,
  );
  final ValueNotifier<bool> miniPlayerVisible = ValueNotifier<bool>(false);
  final ValueNotifier<bool> shuffleEnabled = ValueNotifier<bool>(false);
  final ValueNotifier<bool> repeatEnabled = ValueNotifier<bool>(false);

  final List<Surah> _queue = [];
  final Random _random = Random();
  final Map<String, Future<void>> _downloadTasks = {};
  Reciter? _reciter;
  int _currentIndex = -1;
  bool isPlaying = false;
  bool _resumeAfterInterruption = false;
  QuranPlaybackResult? _lastPlaybackResult;

  AudioPlayer get player => _player;
  Reciter? get reciter => _reciter;
  QuranPlaybackResult? get lastPlaybackResult => _lastPlaybackResult;

  Future<void> initialize() async {
    // No-op - JustAudioBackground handles initialization in main.dart
  }

  void showMiniPlayer() {
    miniPlayerVisible.value = true;
  }

  void hideMiniPlayer() {
    miniPlayerVisible.value = false;
  }

  Future<void> stopAndClear() async {
    await _player.stop();
    isPlaying = false;
    _resumeAfterInterruption = false;
    await MediaControlService.stopQuran();
    currentTrack.value = null;
    miniPlayerVisible.value = false;
    _currentIndex = -1;
  }

  void setReciter(Reciter? reciter) {
    _reciter = reciter;
  }

  void setQueue(List<Surah> surahs) {
    _queue
      ..clear()
      ..addAll(surahs);
  }

  Future<QuranPlaybackResult> playSurah(Surah surah) async {
    final reciter = _reciter;
    if (reciter == null) {
      debugPrint('No reciter selected');
      const result = QuranPlaybackResult.failure(
        reason: QuranPlaybackFailureReason.unavailable,
        debugMessage: 'No reciter selected',
      );
      _lastPlaybackResult = result;
      return result;
    }
    final index = _queue.indexWhere((item) => item.number == surah.number);
    if (index == -1) {
      _queue.add(surah);
      _currentIndex = _queue.length - 1;
    } else {
      _currentIndex = index;
    }
    return _loadAndPlay(surah, reciter);
  }

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      isPlaying = false;
      await _player.pause();
      await MediaControlService.pauseQuran();
    } else {
      isPlaying = true;
      await _player.play();
      await MediaControlService.resumeQuran();
    }
  }

  Future<void> playNext() async {
    if (_queue.isEmpty) return;
    final nextIndex = _getNextIndex();
    if (nextIndex == null) return;
    _currentIndex = nextIndex;
    final surah = _queue[_currentIndex];
    final reciter = _reciter;
    if (reciter == null) return;
    await _loadAndPlay(surah, reciter);
  }

  Future<void> playPrevious() async {
    if (_queue.isEmpty) return;
    final prevIndex = _getPreviousIndex();
    if (prevIndex == null) return;
    _currentIndex = prevIndex;
    final surah = _queue[_currentIndex];
    final reciter = _reciter;
    if (reciter == null) return;
    await _loadAndPlay(surah, reciter);
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  void toggleShuffle() {
    shuffleEnabled.value = !shuffleEnabled.value;
  }

  void toggleRepeat() {
    repeatEnabled.value = !repeatEnabled.value;
  }

  Future<void> _handleCompletion() async {
    if (repeatEnabled.value) {
      await _player.seek(Duration.zero);
      await _player.play();
      return;
    }
    // Clear notification when playback completes and no repeat
    if (!repeatEnabled.value) {
      await MediaControlService.stopQuran();
      hideMiniPlayer();
    }
    await playNext();
  }

  int? _getNextIndex() {
    if (_queue.isEmpty) return null;
    if (shuffleEnabled.value) {
      if (_queue.length == 1) return _currentIndex;
      var index = _currentIndex;
      while (index == _currentIndex) {
        index = _random.nextInt(_queue.length);
      }
      return index;
    }
    if (_currentIndex < 0) return 0;
    return (_currentIndex + 1) % _queue.length;
  }

  int? _getPreviousIndex() {
    if (_queue.isEmpty) return null;
    if (shuffleEnabled.value) {
      if (_queue.length == 1) return _currentIndex;
      var index = _currentIndex;
      while (index == _currentIndex) {
        index = _random.nextInt(_queue.length);
      }
      return index;
    }
    if (_currentIndex <= 0) return _queue.length - 1;
    return _currentIndex - 1;
  }

  Future<QuranPlaybackResult> _loadAndPlay(Surah surah, Reciter reciter) async {
    final urls = _service.buildAudioUrls(reciter.path, surah.number);
    debugPrint('Loading audio candidates: ${urls.join(' | ')}');
    _lastPlaybackResult = null;

    File? localFile;
    try {
      localFile = await _resolveAudioFile(reciter, surah.number);
    } catch (e) {
      debugPrint('Unable to resolve local audio file: $e');
    }

    final tag = MediaItem(
      id: '${surah.number}',
      album: 'Holy Quran',
      title: surah.name,
      artist: reciter.name,
    );

    try {
      // Prefer already cached on-device audio if present.
      if (localFile != null && await _isValidFile(localFile)) {
        await _player.setAudioSource(AudioSource.uri(localFile.uri, tag: tag));
      } else {
        // Stream from VPS first, then fall back to Quranicaudio if needed.
        String? selectedUrl;
        Object? lastError;
        for (final url in urls) {
          try {
            await _player.setAudioSource(
              AudioSource.uri(Uri.parse(url), tag: tag),
            );
            selectedUrl = url;
            break;
          } catch (e) {
            lastError = e;
            debugPrint('Failed to load audio ($url): $e');
          }
        }
        if (selectedUrl == null) {
          throw lastError ?? Exception('Unable to load audio from any source');
        }
        if (localFile != null) {
          unawaited(_downloadIfNeeded(selectedUrl, localFile));
        }
        await MediaControlService.playQuran(
          surahNumber: surah.number,
          surahName: surah.name,
          reciterName: reciter.name,
          url: selectedUrl,
        );
      }

      currentTrack.value = QuranTrack(surah: surah, reciter: reciter);
      isPlaying = true;
      showMiniPlayer();

      // Notify native Android media session (even when playing from local cache).
      if (localFile != null && await _isValidFile(localFile)) {
        await MediaControlService.playQuran(
          surahNumber: surah.number,
          surahName: surah.name,
          reciterName: reciter.name,
          url: urls.first,
        );
      }

      await _player.play();
      debugPrint('Playing: ${surah.name} by ${reciter.name}');
      return const QuranPlaybackResult.success();
    } catch (e) {
      final reason = await _classifyPlaybackFailure(e);
      final result = QuranPlaybackResult.failure(
        reason: reason,
        debugMessage: e.toString(),
      );
      _lastPlaybackResult = result;
      isPlaying = false;
      debugPrint('Error playing audio: $e');
      return result;
    }
  }

  Future<QuranPlaybackFailureReason> _classifyPlaybackFailure(
    Object error,
  ) async {
    if (_looksLikeConnectivityFailure(error)) {
      return QuranPlaybackFailureReason.connectivity;
    }
    final online = await _hasInternetConnection();
    if (!online) {
      return QuranPlaybackFailureReason.connectivity;
    }
    return QuranPlaybackFailureReason.unknown;
  }

  bool _looksLikeConnectivityFailure(Object error) {
    if (error is SocketException ||
        error is TimeoutException ||
        error is HttpException) {
      return true;
    }
    final message = error.toString().toLowerCase();
    const connectivityHints = [
      'socketexception',
      'failed host lookup',
      'network',
      'connection',
      'timed out',
      'unable to connect',
      'source error',
    ];
    for (final hint in connectivityHints) {
      if (message.contains(hint)) return true;
    }
    return false;
  }

  Future<bool> _hasInternetConnection() async {
    const hosts = ['taqwapath.com', 'quranicaudio.com'];
    for (final host in hosts) {
      try {
        final result = await InternetAddress.lookup(
          host,
        ).timeout(const Duration(seconds: 2));
        if (result.isNotEmpty && result.first.rawAddress.isNotEmpty) {
          return true;
        }
      } catch (_) {
        // Try next host.
      }
    }
    return false;
  }

  Future<File> _resolveAudioFile(Reciter reciter, int surahNumber) async {
    final baseDir = await getApplicationSupportDirectory();
    final reciterDir = Directory('${baseDir.path}/quran_audio/${reciter.id}');
    await reciterDir.create(recursive: true);
    final fileName = '${surahNumber.toString().padLeft(3, '0')}.mp3';
    return File('${reciterDir.path}/$fileName');
  }

  Future<bool> _isValidFile(File file) async {
    try {
      if (!await file.exists()) return false;
      final length = await file.length();
      if (length > 0) return true;
      await file.delete();
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _downloadIfNeeded(String url, File file) async {
    final key = file.path;
    if (_downloadTasks.containsKey(key)) return;
    if (await _isValidFile(file)) return;
    final future = _downloadFile(url, file);
    _downloadTasks[key] = future;
    try {
      await future;
    } finally {
      _downloadTasks.remove(key);
    }
  }

  Future<void> _downloadFile(String url, File file) async {
    final tempFile = File('${file.path}.part');
    final client = http.Client();
    try {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      final request = http.Request('GET', Uri.parse(url));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw Exception('Download failed with status ${response.statusCode}');
      }
      await tempFile.parent.create(recursive: true);
      final sink = tempFile.openWrite();
      await response.stream.pipe(sink);
      await sink.close();
      if (await file.exists()) {
        await file.delete();
      }
      await tempFile.rename(file.path);
      debugPrint('Cached surah audio: ${file.path}');
    } catch (e) {
      debugPrint('Failed to cache surah audio: $e');
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    } finally {
      client.close();
    }
  }

  void dispose() {
    _player.dispose();
  }
}
