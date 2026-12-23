import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'admin_repository.dart';

/// Admin sobre Firestore: el rol está en `users/{uid}.role` y la lista blanca
/// en `authorized_emails/{email}` (la lee la blocking function
/// `checkWhitelist` al registrarse). La migración es la Function
/// `migratePrivacy`, y el borrado de cuentas ajenas, `deleteUserAccount`.
class FirestoreAdminRepository implements AdminRepository {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  @override
  Future<bool> isAdminUser(String? uid) async {
    if (uid == null) return false;
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (!doc.exists) return false;
      final data = doc.data();
      return data?['role'] == 'admin';
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> getAuthorizedEmails() {
    return _db
        .collection('authorized_emails')
        .orderBy('addedAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
              final data = doc.data();
              return {
                'email': doc.id,
                'role': data['role'] ?? 'user',
                'registered': data['registered'] ?? false,
                'addedAt': data['addedAt'] != null
                    ? (data['addedAt'] as Timestamp).toDate()
                    : null,
              };
            }).toList());
  }

  @override
  Future<void> authorizeEmail(String email, String role) async {
    final cleanEmail = requireWhitelistEmail(email);

    final docRef = _db.collection('authorized_emails').doc(cleanEmail);
    final doc = await docRef.get();
    if (doc.exists) {
      throw Exception(alreadyWhitelistedMessage);
    }

    await docRef.set({
      'role': role,
      'registered': false,
      'addedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> revokeEmail(String email) async {
    await _db.collection('authorized_emails').doc(normalizeWhitelistEmail(email)).delete();
  }

  @override
  Future<Map<String, int>> migratePrivacy() async {
    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('migratePrivacy')
          .call<Object?>();
      final data = (result.data as Map?) ?? const {};
      return {
        for (final key in ['users', 'events', 'chat', 'failed'])
          key: (data[key] as num?)?.toInt() ?? 0,
      };
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'No se pudo completar la migración.');
    }
  }

  @override
  Future<void> deleteUserAccount(String email) async {
    try {
      await FirebaseFunctions.instance
          .httpsCallable('deleteUserAccount')
          .call<Object?>({'email': requireWhitelistEmail(email)});
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'No se pudo completar el borrado de la cuenta.');
    }
  }
}
