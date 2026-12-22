import '../../../core/utils/date_utils.dart';
import '../../../models/meal_entry.dart';
import '../../../models/weight_entry.dart';
import '../../../models/workout_entry.dart';

enum ProgressPhotoKind { weight, workout, meal }

/// One slide of a day's carousel.
class ProgressPhoto {
  final String url;
  final ProgressPhotoKind kind;
  final DateTime date;

  /// What the photo is of, e.g. "Lunch · Paneer bowl" or "71.2 kg".
  final String label;

  const ProgressPhoto({
    required this.url,
    required this.kind,
    required this.date,
    required this.label,
  });
}

/// One post in the progress feed: every photo logged on one calendar day.
class ProgressDay {
  final DateTime date;

  /// Oldest first, never empty.
  final List<ProgressPhoto> photos;

  const ProgressDay({required this.date, required this.photos});
}

/// Everything logged on one day, with or without a photo — the caption.
class DayLog {
  final List<WorkoutEntry> workouts;
  final List<MealEntry> meals;
  final List<WeightEntry> weights;

  const DayLog({
    this.workouts = const [],
    this.meals = const [],
    this.weights = const [],
  });
}

/// Groups logged photos into one post per calendar day, newest day first.
///
/// Works from the logs rather than the `stories` collection because story
/// docs are physically deleted after 24h, while the same photo URL stays on
/// the weight/meal/workout doc it was attached to.
List<ProgressDay> buildProgressDays({
  List<MealEntry> meals = const [],
  List<WorkoutEntry> workouts = const [],
  List<WeightEntry> weights = const [],
}) {
  final photos = <ProgressPhoto>[
    for (final m in meals)
      if (m.photoUrl != null)
        ProgressPhoto(
          url: m.photoUrl!,
          kind: ProgressPhotoKind.meal,
          date: m.date,
          label: [
            m.mealType.label,
            if (m.foodName != null) m.foodName!,
          ].join(' · '),
        ),
    for (final w in workouts)
      if (w.photoUrl != null)
        ProgressPhoto(
          url: w.photoUrl!,
          kind: ProgressPhotoKind.workout,
          date: w.date,
          label:
              'Workout · ${w.exercises.length} '
              'exercise${w.exercises.length == 1 ? '' : 's'}',
        ),
    for (final w in weights)
      if (w.photoUrl != null)
        ProgressPhoto(
          url: w.photoUrl!,
          kind: ProgressPhotoKind.weight,
          date: w.date,
          label: '${w.weightKg.toStringAsFixed(1)} kg',
        ),
  ]..sort((a, b) => a.date.compareTo(b.date));

  final byDay = <DateTime, List<ProgressPhoto>>{};
  for (final photo in photos) {
    byDay.putIfAbsent(dateOnly(photo.date), () => []).add(photo);
  }
  return [
    for (final entry in byDay.entries)
      ProgressDay(date: entry.key, photos: entry.value),
  ].reversed.toList();
}
