import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:taqwapath_mobile/models/media_item.dart';

import 'logging_service.dart';

class AdhanPlayerService {
  AdhanPlayerService._();

  static final AdhanPlayerService instance = AdhanPlayerService._();

  final AudioPlayer _player = AudioPlayer(
    handleInterruptions: false,
    handleAudioSessionActivation: false,
    androidApplyAudioAttributes: false,
  );
  final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  final ValueNotifier<String?> currentPrayer = ValueNotifier<String?>(null);
  AudioSession? _session;
  bool _resumeAfterInterruption = false;
  AndroidAudioManager? _audioManager;
  Timer? _focusRetryTimer;

  AudioPlayer get player => _player;

  Future<void> initialize() async {
    try {
      LoggingService.instance.info('AdhanPlayer initialization started');
      final session = await AudioSession.instance;
      _session = session;
      _audioManager = AndroidAudioManager();
      await session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionMode: AVAudioSessionMode.defaultMode,
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.sonification,
            usage: AndroidAudioUsage.alarm,
            flags: AndroidAudioFlags.audibilityEnforced,
          ),
          androidAudioFocusGainType:
              AndroidAudioFocusGainType.gainTransientExclusive,
          androidWillPauseWhenDucked: false,
        ),
      );

      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          _resumeAfterInterruption = _player.playing;
          LoggingService.instance.warn(
            'Adhan audio interrupted',
            data: {'playing': _player.playing},
          );
        } else if (_resumeAfterInterruption) {
          _resumeAfterInterruption = false;
          LoggingService.instance.info('Resuming adhan after interruption');
          _player.play();
        }
      });

      _player.playerStateStream.listen((state) {
        isPlaying.value = state.playing;
        if (state.processingState == ProcessingState.completed) {
          stop();
        }
        LoggingService.instance.info(
          'Adhan player state changed',
          data: {
            'playing': state.playing,
            'processing': state.processingState.name,
          },
        );
      });
      LoggingService.instance.info('AdhanPlayer initialized');
    } catch (e) {
      LoggingService.instance.error(
        'Error initializing Adhan audio session',
        error: e,
      );
    }
  }

  Future<void> playAdhan({
    required String prayerName,
    required String adhanAssetKey,
  }) async {
    try {
      LoggingService.instance.info(
        'Starting adhan playback',
        data: {'prayerName': prayerName, 'adhanKey': adhanAssetKey},
      );
      final session = _session ?? await AudioSession.instance;
      await _requestAudioFocus();
      await session.setActive(
        true,
        androidAudioFocusGainType:
            AndroidAudioFocusGainType.gainTransientExclusive,
        androidAudioAttributes: const AndroidAudioAttributes(
          contentType: AndroidAudioContentType.sonification,
          usage: AndroidAudioUsage.alarm,
          flags: AndroidAudioFlags.audibilityEnforced,
        ),
        androidWillPauseWhenDucked: false,
      );
      final assetPath = 'assets/audio/$adhanAssetKey.mp3';

      final audioSource = AudioSource.asset(
        assetPath,
        tag: MediaItem(
          id: prayerName,
          album: 'Adhan',
          title: 'Adhan - $prayerName',
          artist: 'Prayer Call',
          artUri: Uri.parse(
            'https://via.placeholder.com/300x300.png?text=Adhan',
          ),
        ),
      );

      await _player.setAudioSource(audioSource);
      currentPrayer.value = prayerName;
      await _player.play();
      isPlaying.value = true;
      LoggingService.instance.info(
        'Adhan playback started',
        data: {'prayerName': prayerName},
      );
    } catch (e) {
      LoggingService.instance.error(
        'Error playing Adhan',
        data: {'prayerName': prayerName, 'adhanKey': adhanAssetKey},
        error: e,
      );
      stop();
    }
  }

  Future<void> stop() async {
    try {
      LoggingService.instance.info('Stopping adhan playback');
      await _player.stop();
      await _audioManager?.abandonAudioFocus();
      await _session?.setActive(false);
      isPlaying.value = false;
      currentPrayer.value = null;
    } catch (e) {
      LoggingService.instance.error(
        'Error stopping Adhan',
        error: e,
      );
    }
  }

  Future<void> _requestAudioFocus() async {
    final manager = _audioManager;
    if (manager == null) return;
    try {
      await manager.requestAudioFocus(
        AndroidAudioFocusRequest(
          gainType: AndroidAudioFocusGainType.gainTransientExclusive,
          audioAttributes: const AndroidAudioAttributes(
            contentType: AndroidAudioContentType.sonification,
            usage: AndroidAudioUsage.alarm,
            flags: AndroidAudioFlags.audibilityEnforced,
          ),
          willPauseWhenDucked: false,
          onAudioFocusChanged: _handleAudioFocusChange,
        ),
      );
    } catch (e) {
      LoggingService.instance.error(
        'Unable to request audio focus',
        error: e,
      );
    }
  }

  void _handleAudioFocusChange(AndroidAudioFocus focus) {
    LoggingService.instance.info(
      'Audio focus changed',
      data: {'focus': focus.toString()},
    );
    if (focus == AndroidAudioFocus.loss ||
        focus == AndroidAudioFocus.lossTransient) {
      _resumeAfterInterruption = _player.playing;
      _focusRetryTimer?.cancel();
      _focusRetryTimer = Timer(const Duration(milliseconds: 400), () {
        if (!_resumeAfterInterruption || !_player.playing) {
          _player.play();
        }
      });
      return;
    }
    if (focus == AndroidAudioFocus.gain && _resumeAfterInterruption) {
      _resumeAfterInterruption = false;
      _player.play();
    }
  }

  void dispose() {
    _player.dispose();
  }
}
