import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../shared/utils/thumbnail.dart';
import '../models/progress_day.dart';
import '../providers/thumbnail_backfill.dart';
import 'workout_infographic.dart';

/// Instagram-style square thumbnails, one per day. Returns a sliver.
class ProgressGrid extends StatelessWidget {
  final String uid;
  final List<ProgressDay> days;
  final ValueChanged<int> onOpen;

  const ProgressGrid({
    super.key,
    required this.uid,
    required this.days,
    required this.onOpen,
  });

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
          (context, i) =>
              _DayTile(uid: uid, day: days[i], onTap: () => onOpen(i)),
    );
  }
}

class _DayTile extends StatelessWidget {
  final String uid;
  final ProgressDay day;
  final VoidCallback onTap;

  const _DayTile({required this.uid, required this.day, required this.onTap});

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
            ProgressPhotoImage(uid: uid, slide: cover, thumbnail: true)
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
///
/// The grid asks for the [thumbnail]. The carousel shows the thumbnail, which
/// is usually loaded already, until the full photo arrives over it.
class ProgressPhotoImage extends ConsumerStatefulWidget {
  final String uid;
  final ProgressSlide slide;
  final bool thumbnail;

  const ProgressPhotoImage({
    super.key,
    required this.uid,
    required this.slide,
    this.thumbnail = false,
  });

  /// Wide enough for the carousel on a high-density screen.
  static const _fullWidth = 1200;

  static ImageProvider fullImage(String url) =>
      ResizeImage(CachedNetworkImageProvider(url), width: _fullWidth);

  @override
  ConsumerState<ProgressPhotoImage> createState() => _ProgressPhotoImageState();
}

class _ProgressPhotoImageState extends ConsumerState<ProgressPhotoImage> {
  @override
  void initState() {
    super.initState();
    ref.read(thumbnailBackfillProvider).enqueue(widget.uid, widget.slide);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final blank = ColoredBox(color: scheme.surfaceContainerHigh);
    final photoUrl = widget.slide.photoUrl!;
    final thumbUrl = widget.slide.thumbUrl;

    CachedNetworkImage image(
      String url,
      int cacheWidth, {
      Widget? placeholder,
    }) => CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      fadeInDuration: const Duration(milliseconds: 150),
      fadeOutDuration: const Duration(milliseconds: 150),
      // Keeps the photo up when its thumbnail is made while on screen.
      useOldImageOnUrlChange: true,
      placeholder: (_, _) => placeholder ?? blank,
      errorWidget:
          (_, _, _) =>
              placeholder ??
              ColoredBox(
                color: scheme.surfaceContainerHigh,
                child: Icon(
                  Icons.broken_image_outlined,
                  color: scheme.onSurfaceVariant,
                ),
              ),
    );

    if (widget.thumbnail) return image(thumbUrl ?? photoUrl, thumbnailWidth);
    return image(
      photoUrl,
      ProgressPhotoImage._fullWidth,
      placeholder: thumbUrl == null ? null : image(thumbUrl, thumbnailWidth),
    );
  }
}
