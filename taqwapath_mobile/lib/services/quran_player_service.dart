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
        _player.pause();
      });
    } catch (e) {
      debugPrint('Error initializing audio session: $e');
    }
  }

  void _setupMediaSessionCallbacks() {
    // Set up a method channel to receive callbacks from Android media session
    const MethodChannel _mediaChannel = MethodChannel('com.taqwapath/media_control');
    _mediaChannel.setMethodCallHandler((call) async {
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

  AudioPlayer get player => _player;
  Reciter? get reciter => _reciter;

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

  Future<void> playSurah(Surah surah) async {
    final reciter = _reciter;
    if (reciter == null) {
      debugPrint('No reciter selected');
      return;
    }
    final index = _queue.indexWhere((item) => item.number == surah.number);
    if (index == -1) {
      _queue.add(surah);
      _currentIndex = _queue.length - 1;
    } else {
      _currentIndex = index;
    }
    await _loadAndPlay(surah, reciter);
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

  Future<void> _loadAndPlay(Surah surah, Reciter reciter) async {
    final url = _service.buildAudioUrl(reciter.path, surah.number);
    debugPrint('Loading audio: $url');

    AudioSource audioSource;
    File? localFile;
    try {
      localFile = await _resolveAudioFile(reciter, surah.number);
    } catch (e) {
      debugPrint('Unable to resolve local audio file: $e');
    }

    if (localFile != null && await _isValidFile(localFile)) {
      audioSource = AudioSource.uri(
        localFile.uri,
        tag: MediaItem(
          id: '${surah.number}',
          album: 'Holy Quran',
          title: surah.name,
          artist: reciter.name,
        ),
      );
    } else {
      audioSource = AudioSource.uri(
        Uri.parse(url),
        tag: MediaItem(
          id: '${surah.number}',
          album: 'Holy Quran',
          title: surah.name,
          artist: reciter.name,
        ),
      );
      if (localFile != null) {
        unawaited(_downloadIfNeeded(url, localFile));
      }
    }

    try {
      await _player.setAudioSource(audioSource);
      currentTrack.value = QuranTrack(surah: surah, reciter: reciter);
      isPlaying = true;
      showMiniPlayer();
      
      // Notify native Android media session
      await MediaControlService.playQuran(
        surahNumber: surah.number,
        surahName: surah.name,
        reciterName: reciter.name,
        url: url,
      );
      
      await _player.play();
      debugPrint('Playing: ${surah.name} by ${reciter.name}');
    } catch (e) {
      debugPrint('Error playing audio: $e');
    }
  }

  Future<File> _resolveAudioFile(Reciter reciter, int surahNumber) async {
    final baseDir = await getApplicationSupportDirectory();
    final reciterDir = Directory(
      '${baseDir.path}/quran_audio/${reciter.id}',
    );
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
