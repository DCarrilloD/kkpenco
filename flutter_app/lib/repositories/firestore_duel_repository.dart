import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/event.dart';
import 'chat_repository.dart';
import 'duel_repository.dart';
import 'economy_repository.dart';

/// Duelos sobre la colección `duels` de Firestore. Los que vencen sin que
/// nadie registre los cierra la Function diaria `closeExpiredDuels`.
class FirestoreDuelRepository implements DuelRepository {
  FirestoreDuelRepository({
    required this.economy,
    required this.chat,
    required this.currentUser,
  });

  final EconomyRepository economy;
  final ChatRepository chat;

  /// Usuario de la sesión actual (null sin sesión).
  final AppUser? Function() currentUser;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  @override
  Stream<List<Map<String, dynamic>>> getActiveDuels(String userId) {
    return _db
        .collection('duels')
        .where('participants', arrayContains: userId)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) {
              final data = doc.data();
              return {
                'id': doc.id,
                ...data,
                'startDate': (data['startDate'] as Timestamp?)?.toDate(),
                'endDate': (data['endDate'] as Timestamp?)?.toDate(),
                'finishedAt': (data['finishedAt'] as Timestamp?)?.toDate(),
              };
            })
            .where(isDuelVisible)
            .toList());
  }

  @override
  Future<void> sendDuelChallenge(String targetUid, String targetUsername) async {
    final user = currentUser();
    if (user == null) return;

    final duelRef = _db.collection('duels').doc();
    await duelRef.set({
      'challengerId': user.uid,
      'challengerName': user.displayName,
      'challengedId': targetUid,
      'challengedName': targetUsername,
      'startDate': FieldValue.serverTimestamp(),
      'endDate': Timestamp.fromDate(DateTime.now().add(duelDuration)),
      'challengerCount': 0,
      'challengedCount': 0,
      'status': 'pending',
      'participants': [user.uid, targetUid],
    });

    await chat.sendChatMessage(DuelMessages.challenge(user.displayName, targetUsername));
  }

  @override
  Future<void> acceptDuelChallenge(String duelId) async {
    final duelRef = _db.collection('duels').doc(duelId);
    final snap = await duelRef.get();
    if (!snap.exists) return;
    final data = snap.data();
    if (data == null) return;

    await duelRef.update({
      'status': 'active',
      'startDate': FieldValue.serverTimestamp(),
      'endDate': Timestamp.fromDate(DateTime.now().add(duelDuration)),
    });

    await chat.sendChatMessage(DuelMessages.started(data));
  }

  @override
  Future<void> sendNudge(String targetUid, String targetUsername, int streak) async {
    final user = currentUser();
    if (user == null) return;

    await chat.sendChatMessage(DuelMessages.nudge(user.displayName, targetUsername, streak));

    final userRef = _db.collection('users').doc(user.uid);
    await userRef.set({
      'nudgeCount': FieldValue.increment(1),
    }, SetOptions(merge: true));
    final userSnap = await userRef.get();
    final count = userSnap.data()?['nudgeCount'] as int? ?? 0;
    if (count >= 10) {
      await economy.unlockAchievement(user.uid, 'nudge_master');
    }
  }

  @override
  Future<void> scoreNewEvent(String userId, {DateTime? now}) async {
    try {
      final at = now ?? DateTime.now();
      final query = await _db
          .collection('duels')
          .where('status', isEqualTo: 'active')
          .where('participants', arrayContains: userId)
          .get();

      // BUG-5: cada duelo se puntúa y se cierra en una transacción que vuelve
      // a leer el estado. Si los dos participantes registran a la vez, solo
      // uno lo cierra (y solo se cuenta un duelo completado por cabeza).
      for (final doc in query.docs) {
        final Map<String, dynamic>? result;
        try {
          result = await _db.runTransaction<Map<String, dynamic>?>((tx) async {
            final data = (await tx.get(doc.reference)).data();
            if (data == null || data['status'] != 'active') return null;

            final endDate = (data['endDate'] as Timestamp?)?.toDate();
            final expired = endDate != null && endDate.isBefore(at);

            int chCount = data['challengerCount'] as int? ?? 0;
            int cdCount = data['challengedCount'] as int? ?? 0;

            // El punto del evento actual solo cuenta si el duelo sigue vivo
            if (!expired) {
              if (data['challengerId'] == userId) {
                chCount++;
              } else if (data['challengedId'] == userId) {
                cdCount++;
              }
            }

            final finished =
                expired || chCount >= duelTargetScore || cdCount >= duelTargetScore;
            tx.update(doc.reference, {
              'challengerCount': chCount,
              'challengedCount': cdCount,
              if (finished) 'status': 'finished',
              if (finished) 'finishedAt': Timestamp.now(),
            });
            if (!finished) return null;

            for (final uid in [data['challengerId'], data['challengedId']]) {
              tx.set(_db.collection('users').doc(uid as String),
                  {'duelsCompleted': FieldValue.increment(1)}, SetOptions(merge: true));
            }
            return {...data, 'challengerCount': chCount, 'challengedCount': cdCount};
          });
        } on FirebaseException catch (e) {
          // Sin conexión la transacción no puede ejecutarse. Se encola el punto
          // con un incremento, que se sincroniza al recuperar la red; si con él
          // se llega a la meta, lo cerrará el siguiente registro de cualquiera
          // de los dos (o, al vencer el plazo, la tarea diaria closeExpiredDuels).
          final data = doc.data();
          final endDate = (data['endDate'] as Timestamp?)?.toDate();
          final field = data['challengerId'] == userId ? 'challengerCount' : 'challengedCount';
          if (e.code == 'unavailable' && (endDate == null || endDate.isAfter(at))) {
            unawaited(doc.reference
                .update({field: FieldValue.increment(1)})
                .catchError((Object e) => debugPrint('Punto de duelo en cola fallido: $e')));
          } else {
            debugPrint('Error al puntuar el duelo ${doc.id}: $e');
          }
          continue;
        }

        // Avisos solo para quien cerró el duelo de verdad
        if (result == null) continue;
        final chCount = result['challengerCount'] as int;
        final cdCount = result['challengedCount'] as int;
        final winner = duelWinner(result, chCount, cdCount);
        if (winner.id != null) {
          await economy.unlockAchievement(winner.id!, 'duelist');
        }

        await chat.sendChatMessage(DuelMessages.finished(result, winner.name, chCount, cdCount));
      }
    } catch (e) {
      debugPrint('Error al actualizar contadores de duelos: $e');
    }
  }

  @override
  Future<void> revertEventPoint(KKEvent event) async {
    try {
      final query = await _db
          .collection('duels')
          .where('status', isEqualTo: 'active')
          .where('participants', arrayContains: event.userId)
          .get();
      for (final doc in query.docs) {
        // Un fallo en un duelo no impide retirar el punto de los demás
        try {
          await _db.runTransaction<void>((tx) async {
            final data = (await tx.get(doc.reference)).data();
            if (data == null || data['status'] != 'active') return;
            if (!duelCountedEvent((data['startDate'] as Timestamp?)?.toDate(),
                (data['endDate'] as Timestamp?)?.toDate(), event.timestamp)) {
              return;
            }
            final field = data['challengerId'] == event.userId ? 'challengerCount' : 'challengedCount';
            final count = data[field] as int? ?? 0;
            if (count > 0) tx.update(doc.reference, {field: count - 1});
          });
        } catch (e) {
          debugPrint('Error al retirar el punto del duelo ${doc.id}: $e');
        }
      }
    } catch (e) {
      debugPrint('Error al retirar el punto de duelo: $e');
    }
  }
}
