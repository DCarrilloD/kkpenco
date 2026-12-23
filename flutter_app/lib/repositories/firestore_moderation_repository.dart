import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/content_report.dart';
import 'moderation_repository.dart';

/// Moderación sobre Firestore: los bloqueos en `users/{uid}/private/data`
/// (campo `blockedUsers`, que solo lee su dueño y que las Cloud Functions
/// respetan al mandar avisos) y las denuncias en `reports`.
class FirestoreModerationRepository implements ModerationRepository {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _privateDataRef(String userId) =>
      _db.collection('users').doc(userId).collection('private').doc('data');

  @override
  Stream<Map<String, String>> getBlockedUsers(String userId) {
    return _privateDataRef(userId).snapshots().map((doc) {
      final blocked = doc.data()?['blockedUsers'] as Map<String, dynamic>? ?? {};
      return blocked.map((uid, name) => MapEntry(uid, name as String? ?? 'Usuario'));
    });
  }

  @override
  Future<void> blockUser(String userId, String blockedUid, String blockedName) async {
    await _privateDataRef(userId).set({
      'blockedUsers': {blockedUid: blockedName},
    }, SetOptions(merge: true));
  }

  @override
  Future<void> unblockUser(String userId, String blockedUid) async {
    await _privateDataRef(userId).set({
      'blockedUsers': {blockedUid: FieldValue.delete()},
    }, SetOptions(merge: true));
  }

  @override
  Future<void> sendReport(ContentReport report) async {
    await _db.collection('reports').doc(report.id).set(report.toFirestore());
  }

  @override
  Stream<List<ContentReport>> getReports() {
    return _db
        .collection('reports')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(ContentReport.fromFirestore).toList());
  }

  @override
  Future<void> dismissReport(String reportId) async {
    await _db.collection('reports').doc(reportId).delete();
  }
}
