import '../../../core/utils/date_utils.dart';
import '../../../models/meal_entry.dart';
import '../../../models/weight_entry.dart';
import '../../../models/workout_entry.dart';

enum ProgressSlideKind { weight, workout, meal }

/// One slide of a day's carousel: a logged photo, or a drawn summary when a
/// workout had none.
class ProgressSlide {
  final ProgressSlideKind kind;
  final DateTime date;

  /// Null only for a workout logged without a photo.
  final String? photoUrl;

  /// Small copy of [photoUrl], if one has been made.
  final String? thumbUrl;

  /// Id of the meal, workout or weight log behind the slide.
  final String logId;

  /// What the slide is of, e.g. "Lunch · Paneer bowl" or "71.2 kg".
  final String label;

  /// The log behind the slide, for the figures drawn over it.
  final MealEntry? meal;
  final WorkoutEntry? workout;

  const ProgressSlide({
    required this.kind,
    required this.date,
    this.photoUrl,
    this.thumbUrl,
    required this.logId,
    required this.label,
    this.meal,
    this.workout,
  });
}

/// One post in the progress feed: every slide from one calendar day.
class ProgressDay {
  final DateTime date;

  /// Photos first, then workout summaries, each oldest first. Never empty.
  final List<ProgressSlide> slides;

  const ProgressDay({required this.date, required this.slides});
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

/// Groups photos and workouts into one post per calendar day, newest first.
/// Meals and weigh-ins need a photo to appear; workouts always do.
///
/// Works from the logs rather than the `stories` collection because story
/// docs are physically deleted after 24h, while the same photo URL stays on
/// the weight/meal/workout doc it was attached to.
List<ProgressDay> buildProgressDays({
  List<MealEntry> meals = const [],
  List<WorkoutEntry> workouts = const [],
  List<WeightEntry> weights = const [],
}) {
  final slides = <ProgressSlide>[
    for (final m in meals)
      if (m.photoUrl != null)
        ProgressSlide(
          photoUrl: m.photoUrl,
          thumbUrl: m.thumbUrl,
          logId: m.id,
          kind: ProgressSlideKind.meal,
          date: m.date,
          label: [
            m.mealType.label,
            if (m.foodName != null) m.foodName!,
          ].join(' · '),
          meal: m,
        ),
    for (final w in workouts)
      if (w.photoUrl != null || w.exercises.isNotEmpty)
        ProgressSlide(
          photoUrl: w.photoUrl,
          thumbUrl: w.thumbUrl,
          logId: w.id,
          kind: ProgressSlideKind.workout,
          date: w.date,
          label:
              'Workout · ${w.exercises.length} '
              'exercise${w.exercises.length == 1 ? '' : 's'}',
          workout: w,
        ),
    for (final w in weights)
      if (w.photoUrl != null)
        ProgressSlide(
          photoUrl: w.photoUrl,
          thumbUrl: w.thumbUrl,
          logId: w.id,
          kind: ProgressSlideKind.weight,
          date: w.date,
          label: '${w.weightKg.toStringAsFixed(1)} kg',
        ),
  ]..sort((a, b) => a.date.compareTo(b.date));

  final byDay = <DateTime, List<ProgressSlide>>{};
  for (final slide in slides) {
    byDay.putIfAbsent(dateOnly(slide.date), () => []).add(slide);
  }
  return [
    for (final MapEntry(key: date, value: slides) in byDay.entries)
      ProgressDay(
        date: date,
        slides: [
          ...slides.where((s) => s.photoUrl != null),
          ...slides.where((s) => s.photoUrl == null),
        ],
      ),
  ]..sort((a, b) => b.date.compareTo(a.date));
}
