import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/workout_entry.dart';
import '../../../shared/widgets/app_share_branding.dart';
import '../../../shared/widgets/muscle_body_diagram.dart';
import '../../exercises/providers/exercise_providers.dart';
import '../../exercises/widgets/add_to_workout_dialog.dart'
    show resolveMuscleGroup;
import 'photo_stats.dart';

/// Same green as workout stories and the shareable workout card.
const _background = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [kShareBrandDark, Color(0xFF2E7D32)],
  ),
);

const _highlight = Color(0xFFFFC107);

/// Stands in for the photo on a workout logged without one: totals, the
/// muscles trained, and each exercise.
class WorkoutInfographic extends ConsumerWidget {
  static const _maxExercises = 6;

  final WorkoutEntry workout;

  const WorkoutInfographic({super.key, required this.workout});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totals = WorkoutTotals.of(workout);
    final exercises = workout.exercises;
    final hidden = exercises.length - _maxExercises;

    final setsByGroup = <String, int>{};
    for (final e in exercises) {
      final catalogExercise =
          e.exerciseId == null
              ? null
              : ref.watch(exerciseByIdProvider(e.exerciseId!));
      final group = resolveMuscleGroup(catalogExercise, e.muscleGroup);
      setsByGroup[group] = (setsByGroup[group] ?? 0) + e.sets.length;
    }

    return DecoratedBox(
      decoration: _background,
      // Laid out once at a fixed size and scaled like a picture, so it can't
      // overflow whatever the carousel's width or the system text size.
      child: FittedBox(
        child: MediaQuery.withNoTextScaling(
          child: SizedBox(
            width: 400,
            height: 500,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Workout',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _Total('${exercises.length}', 'exercises'),
                      _Total('${totals.sets}', 'sets'),
                      if (totals.volumeKg > 0)
                        _Total(totals.volumeLabel, 'kg lifted'),
                      if (totals.prs > 0)
                        _Total(
                          '🏆 ${totals.prs}',
                          totals.prs == 1 ? 'PR' : 'PRs',
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: Row(
                      children: [
                        // The diagram paints from the ambient ColorScheme,
                        // which wouldn't read on green in light mode.
                        Theme(
                          data: ThemeData(
                            colorScheme: const ColorScheme.dark(
                              surfaceContainerHighest: Color(0x33FFFFFF),
                              outlineVariant: Color(0x66FFFFFF),
                              primary: _highlight,
                            ),
                          ),
                          child: MuscleBodyDiagram(
                            trainedSets: setsByGroup,
                            height: 270,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final e in exercises.take(_maxExercises))
                                _ExerciseRow(exercise: e),
                              if (hidden > 0)
                                Text(
                                  '+$hidden more',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  final String value;
  final String label;

  const _Total(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  final ExerciseLog exercise;

  const _ExerciseRow({required this.exercise});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            exercise.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: exercise.isPr ? _highlight : Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          // setSummary averages over the sets, so it can't take none.
          if (exercise.sets.isNotEmpty)
            Text(
              exercise.setSummary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
        ],
      ),
    );
  }
}

/// The grid-tile version of [WorkoutInfographic].
class WorkoutThumbnail extends StatelessWidget {
  final WorkoutEntry workout;

  const WorkoutThumbnail({super.key, required this.workout});

  @override
  Widget build(BuildContext context) {
    final sets = WorkoutTotals.of(workout).sets;
    return DecoratedBox(
      decoration: _background,
      child: Center(
        child: MediaQuery.withNoTextScaling(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.fitness_center, color: Colors.white, size: 30),
              const SizedBox(height: 4),
              Text(
                '$sets set${sets == 1 ? '' : 's'}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
