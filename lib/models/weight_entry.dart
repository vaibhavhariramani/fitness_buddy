import 'package:cloud_firestore/cloud_firestore.dart';

class WeightEntry {
  final String id;
  final DateTime date;
  final double weightKg;
  final String? note;
  final String? photoUrl;

  /// Small copy of [photoUrl] for grids and lists. Null for photos uploaded
  /// before thumbnails existed, until ThumbnailBackfill gets to them.
  final String? thumbUrl;

  const WeightEntry({
    required this.id,
    required this.date,
    required this.weightKg,
    this.note,
    this.photoUrl,
    this.thumbUrl,
  });

  Map<String, dynamic> toJson() => {
    'date': Timestamp.fromDate(date),
    'weightKg': weightKg,
    'note': note,
    'photoUrl': photoUrl,
    'thumbUrl': thumbUrl,
  };

  factory WeightEntry.fromJson(String id, Map<String, dynamic> json) =>
      WeightEntry(
        id: id,
        date: (json['date'] as Timestamp).toDate(),
        weightKg: (json['weightKg'] as num).toDouble(),
        note: json['note'] as String?,
        photoUrl: json['photoUrl'] as String?,
        thumbUrl: json['thumbUrl'] as String?,
      );
}
