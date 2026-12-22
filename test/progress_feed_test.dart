import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_buddy/core/utils/calculations.dart';
import 'package:fitness_buddy/features/profile/models/progress_day.dart';
import 'package:fitness_buddy/features/profile/providers/progress_feed_providers.dart';
import 'package:fitness_buddy/features/profile/widgets/progress_post.dart';
import 'package:fitness_buddy/models/meal_entry.dart';
import 'package:fitness_buddy/models/user_profile.dart';
import 'package:fitness_buddy/models/weight_entry.dart';
import 'package:fitness_buddy/models/workout_entry.dart';

MealEntry _meal(DateTime date, {String? photo, String name = 'Oats'}) =>
    MealEntry(
      id: '$date',
      date: date,
      mealType: MealType.breakfast,
      calories: 400,
      proteinG: 20,
      foodName: name,
      photoUrl: photo,
      createdAt: date,
    );

WorkoutEntry _workout(
  DateTime date, {
  String? photo,
  List<ExerciseSet> sets = const [ExerciseSet(reps: 8, weightKg: 60)],
}) => WorkoutEntry(
  id: '$date',
  date: date,
  createdAt: date,
  photoUrl: photo,
  exercises: [
    ExerciseLog(name: 'Bench Press', muscleGroup: 'Chest', sets: sets),
  ],
);

UserProfile _friend(PrivacySettings privacy) => UserProfile(
  uid: 'friend',
  displayName: 'Friend',
  email: '',
  age: 30,
  gender: Gender.male,
  heightCm: 175,
  currentWeightKg: 70,
  targetWeightKg: 70,
  activityLevel: ActivityLevel.sedentary,
  bmi: 22,
  bmiCategory: BmiCategory.normal,
  tdee: 2000,
  calorieTargets: FitnessCalculations.calorieTargets(2000),
  macros: FitnessCalculations.macros(calorieTarget: 2000, weightKg: 70),
  privacy: privacy,
  createdAt: DateTime(2026),
);

void main() {
  group('buildProgressDays', () {
    test('bundles every kind of photo from one day into one post', () {
      final days = buildProgressDays(
        meals: [_meal(DateTime(2026, 1, 5, 20), photo: 'meal')],
        workouts: [_workout(DateTime(2026, 1, 5, 18), photo: 'workout')],
        weights: [
          WeightEntry(
            id: 'w',
            date: DateTime(2026, 1, 5, 7),
            weightKg: 71.25,
            photoUrl: 'weight',
          ),
        ],
      );
      expect(days, hasLength(1));
      expect(days.single.date, DateTime(2026, 1, 5));
      expect(days.single.photos.map((p) => p.url), [
        'weight',
        'workout',
        'meal',
      ]);
    });

    test('puts the newest day first and splits at local midnight', () {
      final days = buildProgressDays(
        meals: [
          _meal(DateTime(2026, 1, 5, 23, 59), photo: 'a'),
          _meal(DateTime(2026, 1, 6, 0, 1), photo: 'b'),
        ],
      );
      expect(days.map((d) => d.date), [
        DateTime(2026, 1, 6),
        DateTime(2026, 1, 5),
      ]);
    });

    test('a day without photos is not a post', () {
      expect(buildProgressDays(meals: [_meal(DateTime(2026, 1, 5))]), isEmpty);
    });
  });

  group('sharing with friends', () {
    test('is off by default, including for profiles saved before it', () {
      expect(
        PrivacySettings.fromJson({'shareStories': true}).shareProgressFeed,
        isFalse,
      );
      expect(friendFeedScope(_friend(const PrivacySettings())), isNull);
    });

    test('only covers the kinds of log the friend shares', () {
      final scope = friendFeedScope(
        _friend(
          const PrivacySettings(shareProgressFeed: true, shareWeight: false),
        ),
      );
      expect(scope, (
        uid: 'friend',
        weight: false,
        workouts: true,
        meals: true,
      ));
    });

    test('survives a save and the other switches being changed', () {
      const on = PrivacySettings(shareProgressFeed: true);
      final saved = PrivacySettings.fromJson(
        on.copyWith(shareMeals: false).toJson(),
      );
      expect(saved.shareProgressFeed, isTrue);
      expect(saved.shareMeals, isFalse);
    });
  });

  group('ProgressPost', () {
    final date = DateTime(2026, 1, 5);
    final scope = ownFeedScope('me');

    Future<void> pump(WidgetTester tester, DayLog log) {
      return tester.pumpWidget(
        ProviderScope(
          overrides: [
            dayLogProvider((
              scope: scope,
              day: date,
            )).overrideWith((ref) => log),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProgressPost(
                  scope: scope,
                  ownerName: 'Me',
                  day: ProgressDay(
                    date: date,
                    photos: [
                      for (final label in ['First', 'Second'])
                        ProgressPhoto(
                          url: 'https://example.com/$label.jpg',
                          kind: ProgressPhotoKind.meal,
                          date: date,
                          label: label,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('swiping moves through the day\'s photos', (tester) async {
      await pump(tester, const DayLog());
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('First'), findsOneWidget);

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('2/2'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('the caption covers logs that had no photo', (tester) async {
      await pump(
        tester,
        DayLog(
          meals: [_meal(date), _meal(date, name: 'Banana')],
          // An exercise saved with no sets must not break the caption.
          workouts: [_workout(date), _workout(date, sets: const [])],
        ),
      );
      await tester.pump();
      expect(find.text('Breakfast: Oats, Banana'), findsOneWidget);
      expect(find.textContaining('800 kcal · 40 g protein'), findsOneWidget);
      expect(find.text('Bench Press: 1 x 60kg x 8 reps'), findsOneWidget);
      expect(find.text('Bench Press'), findsOneWidget);
    });
  });
}
