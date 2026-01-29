import 'package:flutter/material.dart';

import '../services/quran_player_service.dart';
import '../theme/app_theme.dart';
import 'quran_mini_player.dart';

class QuranPlayerOverlay extends StatelessWidget {
  const QuranPlayerOverlay({
    super.key,
    required this.child,
    required this.bottomOffset,
  });

  final Widget child;
  final double bottomOffset;

  @override
  Widget build(BuildContext context) {
    final service = QuranPlayerService.instance;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          left: 16,
          right: 16,
          bottom: bottomOffset,
          child: const QuranMiniPlayer(),
        ),
        Positioned(
          right: 16,
          bottom: bottomOffset,
          child: ValueListenableBuilder<QuranTrack?>(
            valueListenable: service.currentTrack,
            builder: (context, track, _) {
              if (track == null) return const SizedBox.shrink();
              return ValueListenableBuilder<bool>(
                valueListenable: service.miniPlayerVisible,
                builder: (context, visible, __) {
                  if (visible) return const SizedBox.shrink();
                  return Row(
                    children: [
                      InkWell(
                        onTap: service.showMiniPlayer,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppColors.border),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.ink.withOpacity(0.12),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            children: const [
                              Icon(Icons.music_note, size: 16, color: AppColors.teal),
                              SizedBox(width: 6),
                              Text(
                                'Show player',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: service.stopAndClear,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Icon(Icons.close, size: 16, color: AppColors.inkMuted),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
