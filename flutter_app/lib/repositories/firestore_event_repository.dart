import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../models/achievement_stats.dart';
import '../models/event.dart';
import '../models/monthly_stat.dart';
import 'duel_repository.dart';
import 'event_repository.dart';

/// Eventos sobre las colecciones `events` y `users` (con su subcolección
/// `monthly_stats`) de Firestore. Restaurar una copia pasa por la Function
/// `restoreBackup`.
class FirestoreEventRepository implements EventRepository {
  FirestoreEventRepository({
    required this.duels,
    required this.currentUserId,
    required this.isAdmin,
  });

  final DuelRepository duels;

  /// Uid de la sesión actual (null sin sesión).
  final String? Function() currentUserId;

  /// Si [uid] tiene el rol de admin (puede borrar KKs ajenas y antiguas).
  final Future<bool> Function(String? uid) isAdmin;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  CollectionReference<KKEvent> get _eventsRef => _db.collection('events').withConverter<KKEvent>(
        fromFirestore: (snapshot, _) => KKEvent.fromFirestore(snapshot),
        toFirestore: (event, _) => event.toFirestore(),
      );

  @override
  Future<KKEvent> addEvent(KKEvent event, {bool waitForServerAck = false}) async {
    // El ID se genera ANTES del batch para poder devolver el evento con su ID
    // real (la regla de borrado de 5 minutos depende de que la UI lo tenga).
    final eventRef = _eventsRef.doc();
    final persistedEvent = KKEvent(
      id: eventRef.id,
      userId: event.userId,
      displayName: event.displayName,
      timestamp: event.timestamp,
      duration: event.duration,
      consistency: event.consistency,
      color: event.color,
      location: event.location,
      difficulty: event.difficulty,
      estimatedWeight: event.estimatedWeight,
      notes: event.notes,
      // SEG-4: se guarda a ~1 km, y los logros se calculan con lo guardado
      latitude: KKEvent.roundCoordinate(event.latitude),
      longitude: KKEvent.roundCoordinate(event.longitude),
    );
    final userRef = _db.collection('users').doc(event.userId);

    final monthStr = MonthlyStat.keyOf(event.timestamp);
    final monthlyStatsRef = _db
        .collection('users')
        .doc(event.userId)
        .collection('monthly_stats')
        .doc(monthStr);

    // Leer el lastPoop PREVIO antes de que el batch lo sobrescriba: la racha
    // se compara contra el registro anterior, no contra el evento nuevo.
    final userSnap = await userRef.get();
    final userData = userSnap.data();
    final previousLastPoop = (userData?['lastPoop'] as Timestamp?)?.toDate();
    final currentStreak = userData?['currentStreak'] as int? ?? 0;
    final maxStreak = userData?['maxStreak'] as int? ?? 0;

    final newStreak = KKEvent.calculateIncrementalStreak(
      currentStreak: currentStreak,
      previousLastPoop: previousLastPoop,
      newEventDate: event.timestamp,
    );
    final newMaxStreak = newStreak > maxStreak ? newStreak : maxStreak;

    final kcoinsReward = event.kcoinsReward;

    // Logros por contadores agregados (mejora 2.1): en vez de descargar la
    // colección `events` entera en cada guardado, se parte de los contadores
    // ya leídos en el doc del usuario, se les suma este evento y se evalúan los
    // logros contra ellos. Cero lecturas extra; una sola escritura en el batch.
    final newStats = AchievementStats.fromMap(
      userData?['achStats'] as Map<String, dynamic>?,
    ).fold(persistedEvent);
    final existingAchievements =
        List<String>.from(userData?['achievements'] as Iterable? ?? const []);
    final unlockedAchievements = evaluateUnlockedAchievements(
      existing: existingAchievements,
      stats: newStats,
      currentStreak: newStreak,
      maxStreak: newMaxStreak,
      duelsCompleted: userData?['duelsCompleted'] as int? ?? 0,
      kcoins: (userData?['kcoins'] as int? ?? 0) + kcoinsReward,
    );

    final batch = _db.batch();

    // Registrar el evento con el ID ya generado
    batch.set(eventRef, persistedEvent);

    // Contador de por vida, rachas, Kakadólares, contadores de logros y los
    // logros recién desbloqueados, todo en la misma escritura atómica.
    // Nota: `achStats` se sobrescribe como mapa completo (no con increment),
    // así que dos addEvent verdaderamente simultáneos del mismo usuario podrían
    // perder un fold; poopCount/kcoins siguen con increment (seguros). Riesgo
    // muy bajo para un grupo de amigos.
    batch.update(userRef, {
      'poopCount': FieldValue.increment(1),
      'lastPoop': Timestamp.fromDate(event.timestamp),
      'currentStreak': newStreak,
      'maxStreak': newMaxStreak,
      'kcoins': FieldValue.increment(kcoinsReward),
      'achStats': newStats.toMap(),
      if (unlockedAchievements.isNotEmpty)
        'achievements': FieldValue.arrayUnion(unlockedAchievements),
    });

    // Incrementar estadísticas mensuales de forma atómica
    batch.set(monthlyStatsRef, {
      'count': FieldValue.increment(1),
      'estimatedWeight': FieldValue.increment(event.estimatedWeight),
      'month': monthStr,
    }, SetOptions(merge: true));

    // Lógica secundaria: solo el recuento de duelos activos (consulta la
    // colección `duels`). Los logros ya van resueltos en el batch.
    Future<void> runSecondaryLogic() async {
      await duels.scoreNewEvent(event.userId);
    }

    if (waitForServerAck) {
      await batch.commit();
      await runSecondaryLogic();
    } else {
      // Escritura optimista: la persistencia deja la escritura encolada y
      // visible localmente al instante; no se bloquea la UI esperando el ack
      unawaited(batch.commit().catchError((Object e) {
        debugPrint('Error al confirmar el guardado del evento: $e');
      }));
      unawaited(runSecondaryLogic().catchError((Object e) {
        debugPrint('Error en la lógica secundaria de addEvent: $e');
      }));
    }
    return persistedEvent;
  }

  @override
  Future<void> deleteEvent(KKEvent event) async {
    // Validar seguridad de usuario y tiempo límite de 5 minutos (excepto si es administrador)
    final uid = currentUserId();
    ensureCanDeleteEvent(event, currentUserId: uid, isAdmin: await isAdmin(uid));

    final eventRef = _db.collection('events').doc(event.id);
    final userRef = _db.collection('users').doc(event.userId);

    final monthlyStatsRef = _db
        .collection('users')
        .doc(event.userId)
        .collection('monthly_stats')
        .doc(MonthlyStat.keyOf(event.timestamp));

    // BUG-4: el historial del usuario permite recalcular sin la KK todo lo
    // que addEvent le sumó (achStats, lastPoop, rachas, logros). Cuesta una
    // lectura por evento, pero borrar solo se puede en los primeros 5 minutos
    // (o lo hace el admin), así que es una operación rara.
    final history = (await _eventsRef.where('userId', isEqualTo: event.userId).get())
        .docs
        .map((d) => d.data())
        .toList();
    final deleted = history.firstWhere((e) => e.id == event.id, orElse: () => event);
    final withoutEvent = chronologicalEvents(history.where((e) => e.id != event.id), event.userId);
    final withEvent = chronologicalEvents([...withoutEvent, deleted], event.userId);
    final statsWithout = statsOf(withoutEvent);
    final newStreak = KKEvent.calculateStreak(withoutEvent.reversed.toList());

    // Transacción: si el evento ya no existe (doble toque, otro dispositivo)
    // no se revierte nada dos veces.
    final deletedNow = await _db.runTransaction<bool>((tx) async {
      final eventSnap = await tx.get(eventRef);
      if (!eventSnap.exists) return false;
      final user = (await tx.get(userRef)).data() ?? const <String, dynamic>{};
      final kcoins = user['kcoins'] as int? ?? 0;
      final storedMax = user['maxStreak'] as int? ?? 0;
      final revoke = achievementsLostOnDelete(
        withEvent: withEvent,
        withoutEvent: withoutEvent,
        currentStreak: user['currentStreak'] as int? ?? 0,
        maxStreak: storedMax,
        duelsCompleted: user['duelsCompleted'] as int? ?? 0,
        kcoins: kcoins,
      );

      tx.delete(eventRef);
      tx.update(userRef, {
        'poopCount': FieldValue.increment(-1),
        'kcoins': max(0, kcoins - refundFor(deleted)),
        'achStats': statsWithout.toMap(),
        'lastPoop': withoutEvent.isEmpty
            ? FieldValue.delete()
            : Timestamp.fromDate(withoutEvent.last.timestamp),
        'currentStreak': newStreak,
        'maxStreak': maxStreakAfterDelete(storedMax, withEvent, withoutEvent),
        if (revoke.isNotEmpty) 'achievements': FieldValue.arrayRemove(revoke),
      });
      tx.set(monthlyStatsRef, {
        'count': FieldValue.increment(-1),
        'estimatedWeight': FieldValue.increment(-deleted.estimatedWeight),
      }, SetOptions(merge: true));
      return true;
    });

    if (!deletedNow) {
      throw Exception(eventNotSyncedMessage);
    }
    await duels.revertEventPoint(deleted);
  }

  @override
  Future<List<KKEvent>> getAllEvents({int? limit}) async {
    Query<KKEvent> query = _eventsRef.orderBy('timestamp', descending: true);
    if (limit != null) {
      query = query.limit(limit);
    }
    final snapshot = await query.get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  @override
  Future<List<KKEvent>> getUserEvents(String userId) async {
    final snapshot = await _eventsRef
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  // Salen de users/{uid}/monthly_stats
  @override
  Future<List<MonthlyStat>> getMonthlyStats(String userId) async {
    final snapshot = await _db
        .collection('users')
        .doc(userId)
        .collection('monthly_stats')
        .get();
    return snapshot.docs
        .map((doc) => MonthlyStat.fromDoc(doc.id, doc.data()))
        .whereType<MonthlyStat>()
        .toList()
      ..sort((a, b) => a.month.compareTo(b.month));
  }

  // El cursor es el DocumentSnapshot del último evento de la página
  @override
  Future<PagedEventsResult> getEventsPaged(String userId, {int limit = 20, Object? cursor}) async {
    Query<KKEvent> query = _eventsRef
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .limit(limit);

    if (cursor != null && cursor is DocumentSnapshot) {
      query = query.startAfterDocument(cursor);
    }

    final snap = await query.get();
    final events = snap.docs.map((doc) => doc.data()).toList();
    final hasMore = snap.docs.length == limit;
    final nextCursor = snap.docs.isNotEmpty ? snap.docs.last : null;

    return PagedEventsResult(events: events, cursor: nextCursor, hasMore: hasMore);
  }

  @override
  Stream<List<Map<String, dynamic>>> getRanking() {
    return _db
        .collection('users')
        .orderBy('poopCount', descending: true)
        .limit(100)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
              final data = doc.data();
              return {
                'uid': doc.id,
                'username': data['username'] ?? 'Sin Nombre',
                'poopCount': data['poopCount'] ?? 0,
                'lastPoop': data['lastPoop'] != null
                    ? (data['lastPoop'] as Timestamp).toDate()
                    : null,
                // La UI del ranking también pinta racha, título y nudge; sin
                // estos campos solo aparecían en mock (por eso no se notaba).
                'currentStreak': KKEvent.displayStreak(
                  data['currentStreak'] as int? ?? 0,
                  (data['lastPoop'] as Timestamp?)?.toDate(),
                ),
                'maxStreak': data['maxStreak'] ?? 0,
                'equippedTitle': data['equippedTitle'],
                'photoURL': data['photoURL'],
              };
            }).toList());
  }

  @override
  Future<Map<String, int>> getUserStreaks(String userId) async {
    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (doc.exists) {
        final data = doc.data();
        return {
          'currentStreak': KKEvent.displayStreak(
            data?['currentStreak'] as int? ?? 0,
            (data?['lastPoop'] as Timestamp?)?.toDate(),
          ),
          'maxStreak': data?['maxStreak'] as int? ?? 0,
        };
      }
    } catch (e) {
      debugPrint('Error al obtener rachas: $e');
    }
    return {'currentStreak': 0, 'maxStreak': 0};
  }

  @override
  Future<void> importBackupEvents(String uid, String username, List<KKEvent> events) async {
    // Helper: commit en lotes de máximo 500 operaciones (límite de Firestore;
    // con historial largo un batch único revienta)
    Future<void> deleteInChunks(List<DocumentReference> refs) async {
      for (int i = 0; i < refs.length; i += 500) {
        final batch = _db.batch();
        for (final ref in refs.skip(i).take(500)) {
          batch.delete(ref);
        }
        await batch.commit();
      }
    }

    // 1-2. Sustituir los eventos (BUG-2): lo hace la Cloud Function
    // `restoreBackup` con el Admin SDK, porque las reglas no dejan al usuario
    // borrar sus eventos de más de 5 minutos. Valida y acota cada campo.
    final List<KKEvent> restored;
    try {
      final result = await FirebaseFunctions.instance.httpsCallable('restoreBackup').call<Object?>({
        'events': events
            .map((ev) => {
                  'username': ev.displayName ?? username,
                  'timestamp': ev.timestamp.millisecondsSinceEpoch,
                  if (ev.duration != null) 'duration': ev.duration,
                  'consistency': ev.consistency.displayName,
                  'color': ev.color.displayName,
                  'location': ev.location.displayName,
                  'difficulty': ev.difficulty,
                  'estimatedWeight': ev.estimatedWeight,
                  if (ev.notes != null) 'notes': ev.notes,
                  if (ev.latitude != null) 'latitude': ev.latitude,
                  if (ev.longitude != null) 'longitude': ev.longitude,
                })
            .toList(),
      });
      // Los contadores se calculan con lo que la función guardó de verdad
      // (registros descartados o acotados), no con la copia sin sanear.
      final saved = ((result.data as Map?)?['events'] as List?) ?? const [];
      restored = saved.map((raw) => _eventFromRestore(raw as Map<Object?, Object?>, uid)).toList();
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'No se pudo restaurar la copia.');
    }

    // 3. Recalcular estadísticas mensuales en users/{uid}/monthly_stats
    final monthlyStatsQuery = await _db
        .collection('users')
        .doc(uid)
        .collection('monthly_stats')
        .get();
    await deleteInChunks(monthlyStatsQuery.docs.map((d) => d.reference).toList());

    final Map<String, List<KKEvent>> groupedByMonth = {};
    for (var ev in restored) {
      groupedByMonth.putIfAbsent(MonthlyStat.keyOf(ev.timestamp), () => []).add(ev);
    }

    final statsBatch = _db.batch();
    groupedByMonth.forEach((monthStr, list) {
      final monthlyStatsRef = _db
          .collection('users')
          .doc(uid)
          .collection('monthly_stats')
          .doc(monthStr);
      final totalWeight = list.fold(0.0, (double sum, e) => sum + e.estimatedWeight);
      statsBatch.set(monthlyStatsRef, {
        'count': list.length,
        'estimatedWeight': totalWeight,
        'month': monthStr,
      }, SetOptions(merge: true));
    });

    // 4. Recalcular contadores del doc de usuario desde los eventos importados:
    // rachas y achStats (dejarlo desincronizado rompía la evaluación
    // incremental de logros de addEvent). poopCount y lastPoop ya los fijó
    // restoreBackup: las reglas no dejan al cliente mover poopCount más de uno.
    final sortedByDate = List<KKEvent>.from(restored)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final rebuiltStats = AchievementStats();
    for (final ev in sortedByDate) {
      rebuiltStats.fold(ev);
    }

    final newestFirst = sortedByDate.reversed.toList();
    final streak = KKEvent.calculateStreak(newestFirst);

    final userRef = _db.collection('users').doc(uid);
    statsBatch.update(userRef, {
      'achStats': rebuiltStats.toMap(),
      'currentStreak': streak,
      'maxStreak': KKEvent.calculateMaxStreak(sortedByDate),
    });

    await statsBatch.commit();
  }

  /// Reconstruye un evento de la respuesta de `restoreBackup` (fecha en ms).
  static KKEvent _eventFromRestore(Map<Object?, Object?> raw, String uid) => KKEvent(
        id: '',
        userId: uid,
        displayName: raw['username'] as String?,
        timestamp: DateTime.fromMillisecondsSinceEpoch((raw['timestamp'] as num).toInt()),
        duration: (raw['duration'] as num?)?.toInt(),
        consistency: Consistency.fromString(raw['consistency'] as String? ?? 'Normal'),
        color: PoopColor.fromString(raw['color'] as String? ?? 'Marrón'),
        location: LocationTag.fromString(raw['location'] as String? ?? 'Casa'),
        difficulty: (raw['difficulty'] as num?)?.toInt() ?? 3,
        estimatedWeight: (raw['estimatedWeight'] as num?)?.toDouble() ?? 0,
        notes: raw['notes'] as String?,
        latitude: (raw['latitude'] as num?)?.toDouble(),
        longitude: (raw['longitude'] as num?)?.toDouble(),
      );

  @override
  Future<int> backfillMissingDisplayNames(String uid, String correctName) async {
    final snap = await _eventsRef.where('userId', isEqualTo: uid).get();
    final toFix = snap.docs.where((doc) {
      final name = doc.data().displayName;
      return name == null || name == 'Sin Nombre';
    }).toList();

    for (int i = 0; i < toFix.length; i += 500) {
      final batch = _db.batch();
      for (final doc in toFix.skip(i).take(500)) {
        batch.update(doc.reference, {'username': correctName});
      }
      await batch.commit();
    }
    return toFix.length;
  }
}
