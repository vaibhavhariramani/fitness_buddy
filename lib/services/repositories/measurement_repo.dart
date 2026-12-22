import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/body_measurement.dart';

class MeasurementRepo {
  final FirebaseFirestore _db;

  MeasurementRepo({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _db.collection('users').doc(uid).collection('measurements');

  Future<void> add(String uid, BodyMeasurement entry) =>
      _col(uid).add(entry.toJson());

  Future<void> delete(String uid, String id) => _col(uid).doc(id).delete();

  Stream<List<BodyMeasurement>> watchAll(String uid) => _col(uid)
      .orderBy('date', descending: true)
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            BodyMeasurement.fromJson(doc.id, doc.data()),
        ],
      );
}
