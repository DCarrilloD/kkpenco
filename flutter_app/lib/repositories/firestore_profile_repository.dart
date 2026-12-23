import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_repository.dart';

/// Perfil sobre Firestore: `users/{uid}` (lo lee todo el grupo) y
/// `users/{uid}/private/data` (solo el dueño).
class FirestoreProfileRepository implements ProfileRepository {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  // Datos que solo lee el dueño (SEG-4): email y tokens FCM. El doc de
  // `users` lo lee todo el grupo; las Cloud Functions leen este con el Admin
  // SDK.
  DocumentReference<Map<String, dynamic>> _privateDataRef(String userId) =>
      _db.collection('users').doc(userId).collection('private').doc('data');

  @override
  Future<Map<String, dynamic>> getUserData(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    return doc.data() ?? {};
  }

  @override
  Future<void> updateUserTitle(String userId, String? title) async {
    await _db.collection('users').doc(userId).set({
      'equippedTitle': title,
    }, SetOptions(merge: true));
  }

  // Con un token por cuenta (BUG-12) las push solo llegaban al último móvil
  // registrado: se guarda una lista.
  @override
  Future<void> saveFcmToken(String userId, String token, {String? replaces}) async {
    final ref = _privateDataRef(userId);
    if (replaces != null && replaces != token) {
      await ref.set({
        'fcmTokens': FieldValue.arrayRemove([replaces]),
      }, SetOptions(merge: true));
    }
    await ref.set({
      'fcmTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true));
  }

  // Sin esto el móvil seguiría recibiendo los avisos de la cuenta antigua.
  @override
  Future<void> clearFcmToken(String userId, String token) async {
    try {
      // update y no set: tras borrar la cuenta no debe recrear el doc
      await _privateDataRef(userId).update({
        'fcmTokens': FieldValue.arrayRemove([token]),
      });
    } catch (e) {
      // Cuenta recién borrada (el doc ya no existe): nada que limpiar.
      debugPrint('Error al borrar el token FCM: $e');
    }
  }

  @override
  Future<Map<String, bool>> getNotificationPrefs(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    final raw = (doc.data()?['notifPrefs'] as Map<String, dynamic>?) ?? {};
    return {
      for (final e in defaultNotificationPrefs.entries)
        e.key: raw[e.key] as bool? ?? e.value,
    };
  }

  @override
  Future<void> updateNotificationPrefs(String userId, Map<String, bool> prefs) async {
    await _db.collection('users').doc(userId).set({
      'notifPrefs': prefs,
    }, SetOptions(merge: true));
  }

  // La copia local evita esperar a la red en cada arranque
  @override
  Future<bool> hasAcceptedTerms(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getInt('terms_version_$userId') ?? 0) >= termsVersion) return true;
    final data = (await _privateDataRef(userId).get()).data();
    if ((data?['termsVersion'] as int? ?? 0) < termsVersion) return false;
    await prefs.setInt('terms_version_$userId', termsVersion);
    return true;
  }

  // No espera al servidor: sin conexión, Firestore encola la escritura
  @override
  Future<void> acceptTerms(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('terms_version_$userId', termsVersion);
    unawaited(_privateDataRef(userId).set({
      'termsVersion': termsVersion,
      'termsAcceptedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)).catchError(
        (Object e) => debugPrint('Error al guardar la aceptación de los términos: $e')));
  }
}
