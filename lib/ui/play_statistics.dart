import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';

Future<void> showPlayStatistics(
  BuildContext context,
  AppController app,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  builder: (_) => _PlayStatisticsSheet(app: app),
);

class _PlayStatisticsSheet extends StatelessWidget {
  const _PlayStatisticsSheet({required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final songs = [...app.tracks]
        ..sort((a, b) {
          final score = b.playScore.compareTo(a.playScore);
          if (score != 0) return score;
          final count = b.playCount.compareTo(a.playCount);
          return count == 0
              ? a.title.toLowerCase().compareTo(b.title.toLowerCase())
              : count;
        });
      final total = songs.fold<int>(0, (sum, track) => sum + track.playCount);

      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: .82,
        minChildSize: .10,
        maxChildSize: .96,
        shouldCloseOnMinExtent: true,
        builder: (context, scrollController) => Glass(
          radius: 28,
          role: GlassRole.floating,
          elevation: true,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.onSurfaceVariant.withValues(alpha: .35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 17, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.t('Play statistics'),
                            style: context.type.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            context.t('Total plays'),
                            style: context.muted,
                          ),
                        ],
                      ),
                    ),
                    MetricPill(context.count(
                      total,
                      total == 1 ? 'play' : 'plays',
                    ), active: true),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: context.t('Close'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (songs.isEmpty)
                Expanded(
                  child: Center(
                    child: BlankState(
                      icon: Icons.bar_chart_rounded,
                      title: context.t('No plays yet'),
                      detail: context.t(
                        'Your listening history will appear here as you play music.',
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 22),
                    itemCount: songs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 2),
                    itemBuilder: (context, index) {
                      final track = songs[index];
                      return _PlayCountRow(
                        track: track,
                        rank: index + 1,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _PlayCountRow extends StatelessWidget {
  const _PlayCountRow({
    required this.track,
    required this.rank,
  });

  final Track track;
  final int rank;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
    leading: SizedBox(
      width: 52,
      child: Row(
        children: [
          SizedBox(
            width: 18,
            child: Text(
              context.digits(rank),
              textAlign: TextAlign.center,
              style: context.type.labelSmall?.copyWith(
                color: context.colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Artwork(
              path: track.artworkPath,
              decodeSize: 120,
            ),
          ),
        ],
      ),
    ),
    title: Text(
      track.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Text(
      context.artist(track.artist),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.muted,
    ),
    trailing: SizedBox(
      width: 64,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            context.digits(track.playCount),
            style: context.type.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: context.colors.primary,
            ),
          ),
          Text(
            context.t(track.playCount == 1 ? 'play' : 'plays'),
            style: context.type.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}
