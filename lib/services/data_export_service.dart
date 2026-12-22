import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:share_plus/share_plus.dart';

import '../core/utils/export_format.dart';
import '../models/body_measurement.dart';

typedef _Docs = List<Map<String, dynamic>>;

/// Builds downloadable copies of the signed-in user's own data.
class DataExportService {
  final FirebaseFirestore _db;

  DataExportService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  /// Everything the user has created. Device tokens and notifications are
  /// left out: they are plumbing, not the user's records.
  static const _collections = [
    'weightLogs',
    'meals',
    'workouts',
    'personalRecords',
    'measurements',
    'waterLogs',
    'expenses',
    'workoutPlans',
    'weeklyRoutine',
    'weekSchedule',
    'wellnessReminders',
    'customFoods',
    'favoriteFoods',
    'savedMeals',
    'userRecipes',
  ];

  Future<_Docs> _read(String uid, String name) async {
    final snap = await _db.collection('users').doc(uid).collection(name).get();
    return [
      for (final doc in snap.docs) {'id': doc.id, ...doc.data()},
    ];
  }

  Future<_Docs> _readByDate(String uid, String name) async =>
      (await _read(uid, name))..sort(
        (a, b) => (a['date'] as Timestamp).compareTo(b['date'] as Timestamp),
      );

  XFile _file(String name, String mimeType, String content) =>
      XFile.fromData(utf8.encode(content), mimeType: mimeType, name: name);

  /// The complete backup, as one JSON file.
  Future<List<XFile>> buildJson(String uid) async {
    final (profile, collections) =
        await (
          _db.collection('users').doc(uid).get(),
          Future.wait(_collections.map((name) => _read(uid, name))),
        ).wait;
    final json = prettyJson(
      toExportJson({
        'exportedAt': Timestamp.now(),
        'profile': profile.data(),
        for (final (i, name) in _collections.indexed) name: collections[i],
      }),
    );
    return [_file('fitness-buddy.json', 'application/json', json)];
  }

  /// The day-to-day logs, as one spreadsheet per kind.
  Future<List<XFile>> buildCsv(String uid) async {
    final [weights, meals, workouts, measurements, water] = await Future.wait([
      for (final name in const [
        'weightLogs',
        'meals',
        'workouts',
        'measurements',
        'waterLogs',
      ])
        _readByDate(uid, name),
    ]);
    const sites = MeasurementSite.values;
    const mealFields = [
      'date',
      'mealType',
      'foodName',
      'calories',
      'proteinG',
      'carbG',
      'fatG',
    ];
    final files = {
      'weight': toCsv(
        ['date', 'weightKg', 'note'],
        [
          for (final w in weights) [w['date'], w['weightKg'], w['note']],
        ],
      ),
      'meals': toCsv(mealFields, [
        for (final m in meals) [for (final field in mealFields) m[field]],
      ]),
      'workouts': toCsv(
        ['date', 'exercise', 'muscleGroup', 'set', 'reps', 'weightKg'],
        [
          for (final w in workouts)
            for (final e in (w['exercises'] as List? ?? const []).cast<Map>())
              for (final (i, s)
                  in (e['sets'] as List? ?? const []).cast<Map>().indexed)
                [
                  w['date'],
                  e['name'],
                  e['muscleGroup'],
                  i + 1,
                  s['reps'],
                  s['weightKg'],
                ],
        ],
      ),
      'measurements': toCsv(
        ['date', for (final site in sites) '${site.name}Cm'],
        [
          for (final m in measurements)
            [
              m['date'],
              for (final site in sites) (m['valuesCm'] as Map?)?[site.name],
            ],
        ],
      ),
      'water': toCsv(
        ['date', 'ml'],
        [
          for (final w in water) [w['date'], w['ml']],
        ],
      ),
    };
    return [
      for (final MapEntry(key: name, value: csv) in files.entries)
        _file('fitness-buddy-$name.csv', 'text/csv', csv),
    ];
  }
}
