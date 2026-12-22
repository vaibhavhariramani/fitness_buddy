import 'package:cloud_firestore/cloud_firestore.dart';

enum MeasurementSite {
  waist('Waist'),
  chest('Chest'),
  hips('Hips'),
  arm('Arm'),
  thigh('Thigh'),
  neck('Neck');

  final String label;
  const MeasurementSite(this.label);
}

/// One measuring session. Every site is optional, so someone who only tracks
/// their waist isn't asked for the rest.
class BodyMeasurement {
  final String id;
  final DateTime date;
  final Map<MeasurementSite, double> valuesCm;

  const BodyMeasurement({
    required this.id,
    required this.date,
    required this.valuesCm,
  });

  Map<String, dynamic> toJson() => {
    'date': Timestamp.fromDate(date),
    'valuesCm': {
      for (final entry in valuesCm.entries) entry.key.name: entry.value,
    },
  };

  factory BodyMeasurement.fromJson(String id, Map<String, dynamic> json) {
    final raw = json['valuesCm'] as Map? ?? const {};
    return BodyMeasurement(
      id: id,
      date: (json['date'] as Timestamp).toDate(),
      valuesCm: {
        for (final site in MeasurementSite.values)
          if (raw[site.name] case final num value) site: value.toDouble(),
      },
    );
  }
}

/// Latest reading for [site] and its change since the first one, or null when
/// it was never measured. [newestFirst] is in the repository's order.
({double latest, double? change})? measurementTrend(
  List<BodyMeasurement> newestFirst,
  MeasurementSite site,
) {
  final values = [
    for (final entry in newestFirst)
      if (entry.valuesCm[site] case final double value) value,
  ];
  if (values.isEmpty) return null;
  return (
    latest: values.first,
    change: values.length < 2 ? null : values.first - values.last,
  );
}
