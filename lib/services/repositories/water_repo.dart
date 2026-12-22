import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

/// One document per calendar day at `users/{uid}/waterLogs/{yyyy-MM-dd}`,
/// holding that day's running total.
class WaterRepo {
  final FirebaseFirestore _db;

  WaterRepo({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _doc(String uid, DateTime day) => _db
      .collection('users')
      .doc(uid)
      .collection('waterLogs')
      .doc(DateFormat('yyyy-MM-dd', 'en_US').format(day));

  Stream<int> watchDay(String uid, DateTime day) => _doc(
    uid,
    day,
  ).snapshots().map((snap) => (snap.data()?['ml'] as num?)?.toInt() ?? 0);

  /// Uses a server-side increment so quick taps, or taps on two devices, add
  /// up instead of overwriting each other. Pass a negative [ml] to undo.
  Future<void> add(String uid, DateTime day, int ml) => _doc(uid, day).set({
    'date': Timestamp.fromDate(DateTime(day.year, day.month, day.day)),
    'ml': FieldValue.increment(ml),
  }, SetOptions(merge: true));
}
