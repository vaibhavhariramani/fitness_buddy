import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../shared/utils/thumbnail.dart';
import '../models/progress_day.dart';

final thumbnailBackfillProvider = Provider<ThumbnailBackfill>(
  ThumbnailBackfill.new,
);

/// Makes thumbnails for photos uploaded before the app created them.
///
/// Runs only for photos the owner is looking at, reusing the copy already
/// loaded for the screen, so it costs no extra download. After that the
/// owner and their friends get the small version.
class ThumbnailBackfill {
  final Ref _ref;
  final _attempted = <String>{};
  Future<void> _queue = Future.value();

  ThumbnailBackfill(this._ref);

  void enqueue(String uid, ProgressSlide slide) {
    if (slide.photoUrl == null || slide.thumbUrl != null) return;
    // Friends can view the feed but only the owner can write to it.
    if (_ref.read(authStateProvider).valueOrNull?.uid != uid) return;
    if (!_attempted.add(slide.photoUrl!)) return;
    // One at a time, to keep encoding from making the grid stutter.
    _queue = _queue.then((_) => _create(uid, slide));
  }

  Future<void> _create(String uid, ProgressSlide slide) async {
    try {
      final image = await _load(slide.photoUrl!);
      final bytes = await thumbnailFromImage(image.image);
      image.dispose();
      final thumbUrl = await _ref
          .read(storageServiceProvider)
          .addMissingThumbnail(
            uid: uid,
            collection: switch (slide.kind) {
              ProgressSlideKind.meal => 'meals',
              ProgressSlideKind.workout => 'workouts',
              ProgressSlideKind.weight => 'weightLogs',
            },
            logId: slide.logId,
            thumbnail: bytes,
          );
      final patch = {'thumbUrl': thumbUrl};
      await switch (slide.kind) {
        ProgressSlideKind.meal => _ref
            .read(mealRepoProvider)
            .update(uid, slide.logId, patch),
        ProgressSlideKind.workout => _ref
            .read(workoutRepoProvider)
            .update(uid, slide.logId, patch),
        ProgressSlideKind.weight => _ref
            .read(weightRepoProvider)
            .update(uid, slide.logId, patch),
      };
    } catch (_) {
      // Best-effort — the full photo still shows, and the next visit retries.
    }
  }

  /// Same provider and size as the grid tile, so this shares its download.
  Future<ImageInfo> _load(String url) {
    final done = Completer<ImageInfo>();
    final stream = ResizeImage(
      CachedNetworkImageProvider(url),
      width: thumbnailWidth,
    ).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        done.isCompleted ? info.dispose() : done.complete(info);
      },
      onError: (error, stack) {
        stream.removeListener(listener);
        if (!done.isCompleted) done.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    // A stuck download must not hold up every photo queued behind it.
    return done.future.timeout(const Duration(seconds: 60));
  }
}
