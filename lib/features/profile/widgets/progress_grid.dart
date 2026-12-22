import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/progress_day.dart';
import 'workout_infographic.dart';

/// Instagram-style square thumbnails, one per day. Returns a sliver.
class ProgressGrid extends StatelessWidget {
  final List<ProgressDay> days;
  final ValueChanged<int> onOpen;

  const ProgressGrid({super.key, required this.days, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemCount: days.length,
      itemBuilder:
          (context, i) => _DayTile(day: days[i], onTap: () => onOpen(i)),
    );
  }
}

class _DayTile extends StatelessWidget {
  final ProgressDay day;
  final VoidCallback onTap;

  const _DayTile({required this.day, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final count = day.slides.length;
    final cover = day.slides.first;
    return Semantics(
      button: true,
      label:
          '${DateFormat.yMMMMd().format(day.date)}, '
          '${cover.label}${count > 1 ? ' and ${count - 1} more' : ''}',
      excludeSemantics: true,
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (cover.photoUrl != null)
            ProgressPhotoImage(url: cover.photoUrl!, cacheWidth: 480)
          else
            WorkoutThumbnail(workout: cover.workout!),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.center,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black54],
              ),
            ),
          ),
          if (count > 1)
            const Positioned(
              top: 6,
              right: 6,
              child: Icon(
                Icons.collections_rounded,
                size: 18,
                color: Colors.white,
                shadows: [Shadow(blurRadius: 6, color: Colors.black54)],
              ),
            ),
          Positioned(
            left: 8,
            bottom: 6,
            child: Text(
              DateFormat.MMMd().format(day.date),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap),
          ),
        ],
      ),
    );
  }
}

/// A logged photo with the placeholder/error treatment shared by the grid
/// and the carousel.
class ProgressPhotoImage extends StatelessWidget {
  final String url;
  final int? cacheWidth;

  const ProgressPhotoImage({super.key, required this.url, this.cacheWidth});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      placeholder:
          (context, url) => ColoredBox(color: scheme.surfaceContainerHigh),
      errorWidget:
          (context, url, error) => ColoredBox(
            color: scheme.surfaceContainerHigh,
            child: Icon(
              Icons.broken_image_outlined,
              color: scheme.onSurfaceVariant,
            ),
          ),
    );
  }
}
