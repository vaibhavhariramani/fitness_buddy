import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_buddy/core/utils/export_format.dart';
import 'package:fitness_buddy/core/utils/hydration.dart';
import 'package:fitness_buddy/core/utils/login_redirect.dart';
import 'package:fitness_buddy/features/admin/admin_screen.dart';
import 'package:fitness_buddy/models/admin_overview.dart';
import 'package:fitness_buddy/models/body_measurement.dart';

void main() {
  group('dailyWaterGoalMl', () {
    test('scales with weight, rounded to a glass', () {
      expect(dailyWaterGoalMl(70), 2250);
    });

    test('stays within safe bounds for extreme or missing weights', () {
      expect(dailyWaterGoalMl(0), 1500);
      expect(dailyWaterGoalMl(400), 4000);
    });
  });

  group('measurementTrend', () {
    BodyMeasurement entry(int day, Map<MeasurementSite, double> values) =>
        BodyMeasurement(
          id: '$day',
          date: DateTime(2026, 1, day),
          valuesCm: values,
        );

    test('compares latest with first, skipping sessions without the site', () {
      final trend = measurementTrend([
        entry(3, {MeasurementSite.waist: 82}),
        entry(2, {MeasurementSite.arm: 35}),
        entry(1, {MeasurementSite.waist: 86}),
      ], MeasurementSite.waist);
      expect(trend, (latest: 82.0, change: -4.0));
    });

    test('has no change after one reading and is null when never taken', () {
      final entries = [
        entry(1, {MeasurementSite.waist: 86}),
      ];
      expect(measurementTrend(entries, MeasurementSite.waist)!.change, isNull);
      expect(measurementTrend(entries, MeasurementSite.neck), isNull);
    });

    test('survives a Firestore round trip', () {
      final json = entry(1, {MeasurementSite.hips: 98.5}).toJson();
      expect(BodyMeasurement.fromJson('1', json).valuesCm, {
        MeasurementSite.hips: 98.5,
      });
    });
  });

  group('export', () {
    test('CSV quotes commas, quotes and line breaks', () {
      expect(
        toCsv(
          ['food', 'kcal'],
          [
            ['Rice, "fried"', 300],
            [null, 1],
          ],
        ),
        'food,kcal\r\n"Rice, ""fried""",300\r\n,1\r\n',
      );
    });

    test('JSON turns nested timestamps into ISO strings', () {
      final date = Timestamp.fromDate(DateTime.utc(2026, 1, 2));
      expect(
        toExportJson({
          'items': [
            {'date': date},
          ],
        }),
        {
          'items': [
            {'date': '2026-01-02T00:00:00.000Z'},
          ],
        },
      );
    });
  });

  group('login redirect', () {
    test('returns to the page that was opened while signed out', () {
      final login = loginLocationFor(Uri.parse('/admin'));
      expect(afterLoginLocation(Uri.parse(login)), '/admin');
    });

    test('ignores addresses outside the app', () {
      for (final from in ['//evil.example', 'https://evil.example']) {
        final uri = Uri(path: '/login', queryParameters: {'from': from});
        expect(afterLoginLocation(uri), '/dashboard');
      }
    });
  });

  group('admin', () {
    final now = DateTime.now();
    final overview = AdminOverview(
      connectionCount: 1,
      users: [
        AdminUser(
          uid: 'a',
          name: 'Ann',
          email: 'ann@example.com',
          lastSeenAt: now,
          friendUids: const ['b'],
        ),
        AdminUser(
          uid: 'b',
          name: 'Bob',
          email: 'bob@example.com',
          lastSeenAt: now.subtract(const Duration(days: 30)),
          friendUids: const ['a'],
        ),
        const AdminUser(
          uid: 'c',
          name: '',
          email: 'cat@example.com',
          onboarded: false,
        ),
      ],
    );

    List<String> uids(AdminUserFilter filter, [String search = '']) =>
        filterAdminUsers(
          overview.users,
          filter: filter,
          search: search,
        ).map((u) => u.uid).toList();

    test('filters and searches', () {
      expect(uids(AdminUserFilter.active), ['a']);
      expect(uids(AdminUserFilter.connected), ['a', 'b']);
      expect(uids(AdminUserFilter.notOnboarded), ['c']);
      expect(uids(AdminUserFilter.all, ' BOB@'), ['b']);
    });

    testWidgets('shows who a user is connected to', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: AdminUserList(overview: overview))),
      );
      await tester.tap(find.text('Ann'));
      await tester.pumpAndSettle();
      expect(find.text('Friends: Bob'), findsOneWidget);
    });
  });
}
