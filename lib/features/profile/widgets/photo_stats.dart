import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/app_spacing.dart';
import '../../../models/meal_entry.dart';
import '../../../models/workout_entry.dart';
import '../../social/stories/widgets/macro_pie_chart.dart';

/// Calories and a macro donut for the corner of a meal photo.
class MealPhotoStats extends StatelessWidget {
  final MealEntry meal;

  const MealPhotoStats({super.key, required this.meal});

  @override
  Widget build(BuildContext context) {
    return _StatsPanel(
      title:
          '${NumberFormat.decimalPattern().format(meal.calories.round())} kcal',
      // Draws nothing for a meal logged with calories only.
      child: MacroPieChart(
        proteinG: meal.proteinG,
        carbG: meal.carbG,
        fatG: meal.fatG,
      ),
    );
  }
}

/// Sets, volume and PRs for the corner of a workout photo.
class WorkoutPhotoStats extends StatelessWidget {
  final WorkoutEntry workout;

  const WorkoutPhotoStats({super.key, required this.workout});

  @override
  Widget build(BuildContext context) {
    final totals = WorkoutTotals.of(workout);
    if (totals.sets == 0) return const SizedBox.shrink();
    return _StatsPanel(
      title: '${totals.sets} set${totals.sets == 1 ? '' : 's'}',
      child: Text(
        [
          if (totals.volumeKg > 0) '${totals.volumeLabel} kg lifted',
          if (totals.prs > 0)
            '🏆 ${totals.prs} PR${totals.prs == 1 ? '' : 's'}',
        ].join('\n'),
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }
}

/// Headline numbers for one workout.
class WorkoutTotals {
  final int sets;
  final int prs;

  /// Weight times reps over every set; 0 for a bodyweight-only session.
  final double volumeKg;

  const WorkoutTotals({
    required this.sets,
    required this.prs,
    required this.volumeKg,
  });

  factory WorkoutTotals.of(WorkoutEntry workout) {
    final sets = [for (final e in workout.exercises) ...e.sets];
    return WorkoutTotals(
      sets: sets.length,
      prs: workout.exercises.where((e) => e.isPr).length,
      volumeKg: sets.fold(0, (n, s) => n + s.weightKg * s.reps),
    );
  }

  String get volumeLabel =>
      NumberFormat.decimalPattern().format(volumeKg.round());
}

class _StatsPanel extends StatelessWidget {
  final String title;
  final Widget child;

  const _StatsPanel({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    // Unscaled, so large system text can't grow the panel over the photo;
    // the caption below repeats the day's figures at the user's text size.
    return MediaQuery.withNoTextScaling(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xs),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            child,
          ],
        ),
      ),
    );
  }
}
