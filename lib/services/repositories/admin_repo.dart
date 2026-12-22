import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../models/admin_overview.dart';

class AdminRepo {
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  AdminRepo({FirebaseFirestore? db, FirebaseFunctions? functions})
    : _db = db ?? FirebaseFirestore.instance,
      _functions = functions ?? FirebaseFunctions.instance;

  /// Whether `admins/{uid}` exists. Only decides what the UI shows — the
  /// `adminOverview` function checks again before returning anything.
  Stream<bool> watchIsAdmin(String uid) =>
      _db.collection('admins').doc(uid).snapshots().map((snap) => snap.exists);

  Future<AdminOverview> fetchOverview() async {
    final result = await _functions.httpsCallable('adminOverview').call();
    return AdminOverview.fromJson(
      Map<String, dynamic>.from(result.data as Map),
    );
  }
}
