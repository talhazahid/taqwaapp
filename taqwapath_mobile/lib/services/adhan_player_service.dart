import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:taqwapath_mobile/models/media_item.dart';

class AdhanPlayerService {
  AdhanPlayerService._();

  static final AdhanPlayerService instance = AdhanPlayerService._();

  final AudioPlayer _player = AudioPlayer();
  final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  final ValueNotifier<String?> currentPrayer = ValueNotifier<String?>(null);

  AudioPlayer get player => _player;

  Future<void> initialize() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());

      _player.playerStateStream.listen((state) {
        isPlaying.value = state.playing;
        if (state.processingState == ProcessingState.completed) {
          stop();
        }
      });
    } catch (e) {
      debugPrint('Error initializing Adhan audio session: $e');
    }
  }

  Future<void> playAdhan({
    required String prayerName,
    required String adhanAssetKey,
  }) async {
    try {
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
    } catch (e) {
      debugPrint('Error playing Adhan: $e');
      stop();
    }
  }

  Future<void> stop() async {
    try {
      await _player.stop();
      isPlaying.value = false;
      currentPrayer.value = null;
    } catch (e) {
      debugPrint('Error stopping Adhan: $e');
    }
  }

  void dispose() {
    _player.dispose();
  }
}
