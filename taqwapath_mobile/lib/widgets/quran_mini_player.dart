import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../services/quran_player_service.dart';
import '../theme/app_theme.dart';

class QuranMiniPlayer extends StatelessWidget {
  const QuranMiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final service = QuranPlayerService.instance;
    return ValueListenableBuilder<QuranTrack?>(
      valueListenable: service.currentTrack,
      builder: (context, track, _) {
        if (track == null) return const SizedBox.shrink();
        return ValueListenableBuilder<bool>(
          valueListenable: service.miniPlayerVisible,
          builder: (context, visible, _) {
            if (!visible) return const SizedBox.shrink();
            return Dismissible(
              key: const Key('mini_player'),
              direction: DismissDirection.horizontal,
              onDismissed: (_) => service.stopAndClear(),
              background: Container(
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 20),
                child: const Icon(Icons.close, color: Colors.red),
              ),
              secondaryBackground: Container(
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                child: const Icon(Icons.close, color: Colors.red),
              ),
              child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                // Keep this fully opaque so underlying list borders don't show through.
                color: AppColors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ink.withOpacity(0.12),
                    blurRadius: 18,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _PlayerControls(service: service),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PlayerMeta(service: service),
                  ),
                  const SizedBox(width: 8),
                  _PlayerToggles(service: service),
                  const SizedBox(width: 6),
                  _CloseButton(service: service),
                ],
              ),
            ),
            );
          },
        );
      },
    );
  }
}

class _PlayerControls extends StatelessWidget {
  const _PlayerControls({required this.service});

  final QuranPlayerService service;

  @override
  Widget build(BuildContext context) {
    final player = service.player;
    return Row(
      children: [
        _pillButton(
          icon: Icons.skip_previous,
          onTap: service.playPrevious,
        ),
        const SizedBox(width: 6),
        StreamBuilder<PlayerState>(
          stream: player.playerStateStream,
          builder: (context, snapshot) {
            final playing = snapshot.data?.playing ?? false;
            return InkWell(
              onTap: service.togglePlayPause,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.teal,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.teal.withOpacity(0.4),
                      blurRadius: 10,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Icon(
                  playing ? Icons.pause : Icons.play_arrow,
                  color: AppColors.white,
                  size: 20,
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 6),
        _pillButton(
          icon: Icons.skip_next,
          onTap: service.playNext,
        ),
      ],
    );
  }

  Widget _pillButton({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.border),
        ),
        child: Icon(icon, size: 16, color: AppColors.ink),
      ),
    );
  }
}

class _PlayerMeta extends StatelessWidget {
  const _PlayerMeta({required this.service});

  final QuranPlayerService service;

  @override
  Widget build(BuildContext context) {
    final track = service.currentTrack.value;
    final title = track == null ? 'Ready to play' : 'Surah ${track.surah.name}';
    final subtitle = track == null ? '' : track.reciter.name;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        if (subtitle.isNotEmpty)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: AppColors.inkMuted),
          ),
        const SizedBox(height: 4),
        _ProgressBar(service: service),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.service});

  final QuranPlayerService service;

  @override
  Widget build(BuildContext context) {
    final player = service.player;
    return StreamBuilder<Duration?>(
      stream: player.durationStream,
      builder: (context, durationSnapshot) {
        final duration = durationSnapshot.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: player.positionStream,
          builder: (context, positionSnapshot) {
            final position = positionSnapshot.data ?? Duration.zero;
            final value = duration.inMilliseconds == 0
                ? 0.0
                : position.inMilliseconds / duration.inMilliseconds;
            return SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                activeTrackColor: AppColors.teal,
                inactiveTrackColor: AppColors.ink.withOpacity(0.12),
                thumbColor: AppColors.teal,
              ),
              child: Slider(
                value: value.clamp(0.0, 1.0),
                onChanged: (newValue) {
                  final millis = (duration.inMilliseconds * newValue).round();
                  service.seek(Duration(milliseconds: millis));
                },
              ),
            );
          },
        );
      },
    );
  }
}

class _PlayerToggles extends StatelessWidget {
  const _PlayerToggles({required this.service});

  final QuranPlayerService service;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _iconToggle(
          icon: Icons.shuffle,
          listenable: service.shuffleEnabled,
          onTap: service.toggleShuffle,
        ),
        const SizedBox(width: 6),
        _iconToggle(
          icon: Icons.repeat,
          listenable: service.repeatEnabled,
          onTap: service.toggleRepeat,
        ),
      ],
    );
  }

  Widget _iconToggle({
    required IconData icon,
    required ValueNotifier<bool> listenable,
    required VoidCallback onTap,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: listenable,
      builder: (context, active, _) {
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active ? AppColors.teal.withOpacity(0.15) : AppColors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: active ? AppColors.teal : AppColors.border),
            ),
            child: Icon(icon, size: 16, color: active ? AppColors.tealDark : AppColors.inkMuted),
          ),
        );
      },
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.service});

  final QuranPlayerService service;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: service.hideMiniPlayer,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.border),
        ),
        child: const Icon(Icons.close, size: 16, color: AppColors.inkMuted),
      ),
    );
  }
}
