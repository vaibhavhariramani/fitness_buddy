import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../models/meal_entry.dart';
import '../../../models/user_profile.dart';
import '../../../models/weight_entry.dart';
import '../../../models/workout_entry.dart';
import '../models/progress_day.dart';

/// Whose feed to load, and which kinds of log the viewer may read. Asking
/// for a kind a friend doesn't share would be rejected by firestore.rules,
/// so those queries are never sent.
typedef FeedScope = ({String uid, bool weight, bool workouts, bool meals});

FeedScope ownFeedScope(String uid) => (
  uid: uid,
  weight: true,
  workouts: true,
  meals: true,
);

/// Null when this friend's feed is switched off, or shares nothing that
/// could appear in it.
FeedScope? friendFeedScope(UserProfile friend) {
  final p = friend.privacy;
  if (!p.shareProgressFeed) return null;
  if (!p.shareWeight && !p.shareWorkouts && !p.shareMeals) return null;
  return (
    uid: friend.uid,
    weight: p.shareWeight,
    workouts: p.shareWorkouts,
    meals: p.shareMeals,
  );
}

final _photoMealsProvider = StreamProvider.autoDispose
    .family<List<MealEntry>, String>(
      (ref, uid) => ref.watch(mealRepoProvider).watchWithPhotos(uid),
    );

final _photoWorkoutsProvider = StreamProvider.autoDispose
    .family<List<WorkoutEntry>, String>(
      (ref, uid) => ref.watch(workoutRepoProvider).watchWithPhotos(uid),
    );

final _photoWeightsProvider = StreamProvider.autoDispose
    .family<List<WeightEntry>, String>(
      (ref, uid) => ref.watch(weightRepoProvider).watchWithPhotos(uid),
    );

/// The feed itself: one post per day that has at least one photo.
final progressFeedProvider = Provider.autoDispose
    .family<AsyncValue<List<ProgressDay>>, FeedScope>((ref, scope) {
      final meals =
          scope.meals
              ? ref.watch(_photoMealsProvider(scope.uid))
              : const AsyncData(<MealEntry>[]);
      final workouts =
          scope.workouts
              ? ref.watch(_photoWorkoutsProvider(scope.uid))
              : const AsyncData(<WorkoutEntry>[]);
      final weights =
          scope.weight
              ? ref.watch(_photoWeightsProvider(scope.uid))
              : const AsyncData(<WeightEntry>[]);

      for (final source in <AsyncValue<Object>>[meals, workouts, weights]) {
        if (source.hasError) {
          return AsyncError(source.error!, source.stackTrace!);
        }
      }
      if (!meals.hasValue || !workouts.hasValue || !weights.hasValue) {
        return const AsyncLoading();
      }
      return AsyncData(
        buildProgressDays(
          meals: meals.requireValue,
          workouts: workouts.requireValue,
          weights: weights.requireValue,
        ),
      );
    });

typedef DayLogKey = ({FeedScope scope, DateTime day});

/// Everything logged on one day. Fetched per post as it scrolls into view,
/// so opening the feed doesn't download the user's whole meal history.
final dayLogProvider = FutureProvider.autoDispose.family<DayLog, DayLogKey>((
  ref,
  key,
) async {
  final (:scope, :day) = key;
  // Calendar arithmetic, not Duration(days: 1), so a DST change can't pull
  // in or drop an hour of the neighbouring day.
  final end = DateTime(day.year, day.month, day.day + 1);

  final (meals, workouts, weights) =
      await (
        scope.meals
            ? ref.watch(mealRepoProvider).getRange(scope.uid, day, end)
            : Future.value(const <MealEntry>[]),
        scope.workouts
            ? ref.watch(workoutRepoProvider).getRange(scope.uid, day, end)
            : Future.value(const <WorkoutEntry>[]),
        scope.weight
            ? ref.watch(weightRepoProvider).getRange(scope.uid, day, end)
            : Future.value(const <WeightEntry>[]),
      ).wait;
  return DayLog(meals: meals, workouts: workouts, weights: weights);
});
