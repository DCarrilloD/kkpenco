import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/achievement_stats.dart';
import '../models/event.dart';
import '../models/monthly_stat.dart';
import 'economy_repository.dart';
import 'event_repository.dart';
import 'mock_duel_repository.dart';

/// Eventos y ranking simulados (Windows y tests), en memoria y guardados en
/// SharedPreferences (`mock_events` y `mock_rankings`) para que sobrevivan a
/// un reinicio.
class MockEventRepository implements EventRepository {
  MockEventRepository({
    required this.economy,
    required this.duels,
    required this.currentUserId,
    required this.isAdmin,
  });

  final EconomyRepository economy;
  final MockDuelRepository duels;

  /// Uid de la sesión actual (null sin sesión).
  final String? Function() currentUserId;

  /// Si [uid] tiene el rol de admin (puede borrar KKs ajenas y antiguas).
  final Future<bool> Function(String? uid) isAdmin;

  final List<KKEvent> _events = [
    KKEvent(
      id: 'mock_1',
      userId: 'mock_uid',
      displayName: 'David',
      timestamp: DateTime.now().subtract(const Duration(hours: 2)),
      duration: 300,
      consistency: Consistency.normal,
      color: PoopColor.cafe,
      location: LocationTag.trabajo,
      difficulty: 2,
      estimatedWeight: 157.5,
      notes: 'Todo perfecto en la oficina.',
    ),
    KKEvent(
      id: 'mock_2',
      userId: 'mock_uid',
      displayName: 'David',
      timestamp: DateTime.now().subtract(const Duration(days: 1)),
      duration: 450,
      consistency: Consistency.jurasica,
      color: PoopColor.cafe,
      location: LocationTag.casa,
      difficulty: 4,
      estimatedWeight: 603.8,
      notes: 'Increíble esfuerzo. Valió la pena.',
    ),
  ];

  final List<Map<String, dynamic>> _rankings = [
    {'uid': 'mock_uid', 'username': 'David', 'poopCount': 15, 'lastPoop': DateTime.now()},
    {'uid': 'user_2', 'username': 'Carlos', 'poopCount': 12, 'lastPoop': DateTime.now().subtract(const Duration(hours: 3))},
    {'uid': 'user_3', 'username': 'Elena', 'poopCount': 9, 'lastPoop': DateTime.now().subtract(const Duration(hours: 12))},
    {'uid': 'user_4', 'username': 'Sonia', 'poopCount': 5, 'lastPoop': DateTime.now().subtract(const Duration(days: 2))},
  ];

  final _rankingController = StreamController<List<Map<String, dynamic>>>.broadcast();

  void _publishRanking() => _rankingController.add(List.from(_rankings));

  void _sortRanking() =>
      _rankings.sort((a, b) => (b['poopCount'] as int).compareTo(a['poopCount'] as int));

  static List<dynamic> _parseJsonBackground(String rawJson) {
    return jsonDecode(rawJson) as List<dynamic>;
  }

  /// Recupera los eventos y el ranking guardados por una sesión anterior. Lo
  /// llama `DatabaseService` al cargar el resto de datos simulados.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Cargar Eventos
      final eventsJson = prefs.getString('mock_events');
      if (eventsJson != null) {
        final List<dynamic> list = await compute(_parseJsonBackground, eventsJson);
        _events.clear();
        _events.addAll(list.map((m) => KKEvent(
          id: m['id'] as String? ?? '',
          userId: m['userId'] as String? ?? '',
          displayName: m['username'] as String?,
          timestamp: DateTime.tryParse(m['timestamp'] as String? ?? '') ?? DateTime.now(),
          duration: m['duration'] as int?,
          consistency: Consistency.values.firstWhere((c) => c.name == m['consistency'] || c.displayName == m['consistency'], orElse: () => Consistency.normal),
          color: PoopColor.values.firstWhere((c) => c.name == m['color'] || c.displayName == m['color'], orElse: () => PoopColor.cafe),
          location: LocationTag.values.firstWhere((c) => c.name == m['location'] || c.displayName == m['location'], orElse: () => LocationTag.casa),
          difficulty: m['difficulty'] as int? ?? 3,
          estimatedWeight: (m['estimatedWeight'] as num? ?? 150.0).toDouble(),
          notes: m['notes'] as String?,
          latitude: m['latitude'] != null ? (m['latitude'] as num).toDouble() : null,
          longitude: m['longitude'] != null ? (m['longitude'] as num).toDouble() : null,
        )));
      }

      // Cargar Rankings
      final rankingsJson = prefs.getString('mock_rankings');
      if (rankingsJson != null) {
        final List<dynamic> list = await compute(_parseJsonBackground, rankingsJson);
        _rankings.clear();
        _rankings.addAll(list.map((m) => {
          'uid': m['uid'] ?? '',
          'username': m['username'] ?? '',
          'poopCount': m['poopCount'] ?? 0,
          'lastPoop': DateTime.tryParse(m['lastPoop'] as String? ?? '') ?? DateTime.now(),
          'currentStreak': m['currentStreak'] ?? 0,
          'maxStreak': m['maxStreak'] ?? 0,
        }));
        _publishRanking();
      }
    } catch (e) {
      debugPrint('Error al cargar datos simulados: $e');
    }
  }

  /// Guarda los eventos y el ranking para la próxima sesión.
  Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Guardar Eventos
      final eventsJson = jsonEncode(_events.map((e) => {
        'id': e.id,
        'userId': e.userId,
        'username': e.displayName,
        'timestamp': e.timestamp.toIso8601String(),
        'duration': e.duration,
        'consistency': e.consistency.name,
        'color': e.color.name,
        'location': e.location.name,
        'difficulty': e.difficulty,
        'estimatedWeight': e.estimatedWeight,
        'notes': e.notes,
        'latitude': e.latitude,
        'longitude': e.longitude,
      }).toList());
      await prefs.setString('mock_events', eventsJson);

      // Guardar Rankings
      final rankingsJson = jsonEncode(_rankings.map((r) => {
        'uid': r['uid'],
        'username': r['username'],
        'poopCount': r['poopCount'],
        'lastPoop': (r['lastPoop'] as DateTime).toIso8601String(),
        'currentStreak': r['currentStreak'] ?? 0,
        'maxStreak': r['maxStreak'] ?? 0,
      }).toList());
      await prefs.setString('mock_rankings', rankingsJson);
    } catch (e) {
      debugPrint('Error al guardar datos simulados: $e');
    }
  }

  /// El ranking simulado también muestra los K$: los avisa la economía
  /// simulada cada vez que cambian.
  void setRankingKcoins(String userId, int kcoins) {
    for (var user in _rankings) {
      if (user['uid'] == userId) {
        user['kcoins'] = kcoins;
        break;
      }
    }
    _publishRanking();
  }

  /// Título equipado que el ranking simulado muestra junto al nombre.
  void setRankingTitle(String userId, String? title) {
    for (var r in _rankings) {
      if (r['uid'] == userId) {
        r['equippedTitle'] = title;
        break;
      }
    }
    _publishRanking();
  }

  /// Borrado de cuenta simulado: quita los eventos y la fila del ranking de
  /// [uid] (no los guarda: eso lo hace quien lo llama con [save]).
  void removeUser(String uid) {
    _events.removeWhere((e) => e.userId == uid);
    _rankings.removeWhere((r) => r['uid'] == uid);
    _publishRanking();
  }

  @override
  Future<KKEvent> addEvent(KKEvent event, {bool waitForServerAck = false}) async {
    // Agregar al mock local
    final newMockEvent = KKEvent(
      id: 'mock_${DateTime.now().millisecondsSinceEpoch}',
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
      latitude: KKEvent.roundCoordinate(event.latitude),
      longitude: KKEvent.roundCoordinate(event.longitude),
    );
    _events.insert(0, newMockEvent);

    // Incrementar contador de ranking simulado
    for (var user in _rankings) {
      if (user['uid'] == event.userId || user['username'] == event.displayName) {
        user['poopCount'] = (user['poopCount'] as int) + 1;
        user['lastPoop'] = event.timestamp;
        break;
      }
    }
    _sortRanking();
    _publishRanking();

    final kcoinsReward = event.kcoinsReward;
    await economy.addKcoins(event.userId, kcoinsReward);

    await _updateUserStreaks(event.userId, event.displayName);
    await duels.scoreNewEvent(event.userId);
    await _checkAndUnlockAchievements(event);
    save();
    return newMockEvent;
  }

  @override
  Future<void> deleteEvent(KKEvent event) async {
    // Validar seguridad de usuario y tiempo límite de 5 minutos (excepto si es administrador)
    final uid = currentUserId();
    ensureCanDeleteEvent(event, currentUserId: uid, isAdmin: await isAdmin(uid));

    final mockIndex = _events.indexWhere((e) => e.id == event.id);
    if (mockIndex < 0) {
      // Mismo aviso que en Firestore: no se revierte nada dos veces
      throw Exception(eventNotSyncedMessage);
    }
    final deleted = _events[mockIndex];
    final withEvent = chronologicalEvents(_events, event.userId);
    _events.removeAt(mockIndex);
    final withoutEvent = chronologicalEvents(_events, event.userId);

    // Decrementar contador en rankings
    Map<String, dynamic>? rankUser;
    for (var user in _rankings) {
      if (user['uid'] == event.userId || user['username'] == event.displayName) {
        rankUser = user;
        int count = user['poopCount'] as int;
        if (count > 0) {
          user['poopCount'] = count - 1;
        }
        break;
      }
    }

    // BUG-4: devolver los K$ de la KK y retirar los logros que solo
    // dependían de ella (mismo criterio que la rama de Firestore)
    final prefs = await SharedPreferences.getInstance();
    final kcoinsKey = 'zen_kcoins_${event.userId}';
    final kcoins = prefs.getInt(kcoinsKey) ?? 50;
    await prefs.setInt(kcoinsKey, max(0, kcoins - refundFor(deleted)));

    final storedMax = rankUser?['maxStreak'] as int? ?? 0;
    final achKey = 'unlocked_achievements_${event.userId}';
    final achievements = prefs.getStringList(achKey) ?? ['first_poop'];
    final revoke = achievementsLostOnDelete(
      withEvent: withEvent,
      withoutEvent: withoutEvent,
      currentStreak: rankUser?['currentStreak'] as int? ?? 0,
      maxStreak: storedMax,
      duelsCompleted: await duels.completedDuels(event.userId),
      kcoins: kcoins,
    );
    if (revoke.isNotEmpty) {
      achievements.removeWhere(revoke.contains);
      await prefs.setStringList(achKey, achievements);
    }

    await _updateUserStreaks(event.userId, event.displayName);
    if (rankUser != null) {
      rankUser['maxStreak'] = maxStreakAfterDelete(storedMax, withEvent, withoutEvent);
      if (withoutEvent.isNotEmpty) rankUser['lastPoop'] = withoutEvent.last.timestamp;
    }
    _sortRanking();
    _publishRanking();

    await duels.revertEventPoint(deleted);
    await save();
  }

  @override
  Future<List<KKEvent>> getAllEvents({int? limit}) async {
    return List.from(limit != null ? _events.take(limit) : _events);
  }

  @override
  Future<List<KKEvent>> getUserEvents(String userId) async {
    return _events.where((e) => e.userId == userId).toList();
  }

  @override
  Future<List<MonthlyStat>> getMonthlyStats(String userId) async {
    return MonthlyStat.fromEvents(_events.where((e) => e.userId == userId));
  }

  // El cursor es el ID del último evento de la página
  @override
  Future<PagedEventsResult> getEventsPaged(String userId, {int limit = 20, Object? cursor}) async {
    // Igual que la query real: solo los eventos del usuario
    final userEvents = _events.where((e) => e.userId == userId).toList();
    int startIndex = 0;
    if (cursor != null && cursor is String) {
      final idx = userEvents.indexWhere((e) => e.id == cursor);
      if (idx != -1) {
        startIndex = idx + 1;
      }
    }
    if (startIndex >= userEvents.length) {
      return PagedEventsResult(events: [], cursor: null, hasMore: false);
    }
    final endIndex = (startIndex + limit) > userEvents.length ? userEvents.length : (startIndex + limit);
    final events = userEvents.sublist(startIndex, endIndex);
    final hasMore = endIndex < userEvents.length;
    final nextCursor = events.isNotEmpty ? events.last.id : null;

    return PagedEventsResult(events: events, cursor: nextCursor, hasMore: hasMore);
  }

  @override
  Stream<List<Map<String, dynamic>>> getRanking() {
    _sortRanking();
    Future.microtask(_publishRanking);
    return _rankingController.stream.map((users) => users
        .map((u) => {
              ...u,
              'currentStreak': KKEvent.displayStreak(
                u['currentStreak'] as int? ?? 0,
                u['lastPoop'] as DateTime?,
              ),
            })
        .toList());
  }

  // Recalcula la racha desde los eventos simulados (al registrar y al borrar)
  Future<void> _updateUserStreaks(String userId, String? username) async {
    try {
      final userEvents = _events.where((e) => e.userId == userId).toList();
      userEvents.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final streak = KKEvent.calculateStreak(userEvents);

      // Buscar en el ranking
      bool found = false;
      for (var user in _rankings) {
        if (user['uid'] == userId) {
          final currentMax = user['maxStreak'] as int? ?? 0;
          user['currentStreak'] = streak;
          user['maxStreak'] = streak > currentMax ? streak : currentMax;
          found = true;
          break;
        }
      }
      if (!found && username != null) {
        _rankings.add({
          'uid': userId,
          'username': username,
          'poopCount': 1,
          'lastPoop': DateTime.now(),
          'currentStreak': streak,
          'maxStreak': streak,
        });
      }
    } catch (e) {
      debugPrint('Error al actualizar rachas del usuario: $e');
    }
  }

  @override
  Future<Map<String, int>> getUserStreaks(String userId) async {
    final userRank = _rankings.firstWhere(
      (u) => u['uid'] == userId,
      orElse: () => {'currentStreak': 0, 'maxStreak': 0},
    );
    return {
      'currentStreak': KKEvent.displayStreak(
        userRank['currentStreak'] as int? ?? 0,
        userRank['lastPoop'] as DateTime?,
      ),
      'maxStreak': userRank['maxStreak'] as int? ?? 0,
    };
  }

  // Mismos umbrales que addEvent en Firestore (evaluateUnlockedAchievements),
  // con los contadores recalculados desde los eventos simulados del usuario.
  // Antes era una copia de ~300 líneas de las reglas que se desincronizaba de
  // la versión real (ARQ-2).
  Future<void> _checkAndUnlockAchievements(KKEvent event) async {
    try {
      final userId = event.userId;
      final prefs = await SharedPreferences.getInstance();

      final userEvents = _events.where((e) => e.userId == userId).toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      final stats = AchievementStats();
      for (final ev in userEvents) {
        stats.fold(ev);
      }

      final streaks = await getUserStreaks(userId);
      final unlocked = evaluateUnlockedAchievements(
        existing: prefs.getStringList('unlocked_achievements_$userId') ??
            const ['first_poop'],
        stats: stats,
        currentStreak: streaks['currentStreak'] ?? 0,
        maxStreak: streaks['maxStreak'] ?? 0,
        duelsCompleted: await duels.completedDuels(userId),
        kcoins: prefs.getInt('zen_kcoins_$userId') ?? 50,
      );
      for (final id in unlocked) {
        await economy.unlockAchievement(userId, id);
      }
    } catch (e) {
      debugPrint('Error al verificar logros: $e');
    }
  }

  @override
  Future<void> importBackupEvents(String uid, String username, List<KKEvent> events) async {
    // 1. Eliminar eventos antiguos de mock del usuario
    _events.removeWhere((e) => e.userId == uid);

    // 2. Insertar todos los nuevos eventos
    final rand = Random();
    for (var ev in events) {
      // Sobreescribir id y userId por seguridad; el nombre se conserva del
      // propio backup (histórico) y solo cae al del perfil actual si el
      // registro no traía uno.
      final securedEvent = KKEvent(
        id: 'mock_${DateTime.now().millisecondsSinceEpoch}_${rand.nextInt(10000)}',
        userId: uid,
        displayName: ev.displayName ?? username,
        timestamp: ev.timestamp,
        duration: ev.duration,
        consistency: ev.consistency,
        color: ev.color,
        location: ev.location,
        difficulty: ev.difficulty,
        estimatedWeight: ev.estimatedWeight,
        notes: ev.notes,
        // Como restoreBackup en el servidor: a ~1 km (SEG-4)
        latitude: KKEvent.roundCoordinate(ev.latitude),
        longitude: KKEvent.roundCoordinate(ev.longitude),
      );
      _events.add(securedEvent);
    }

    // Ordenar por fecha descendente
    _events.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    // 3. Recalcular contadores en rankings
    bool userRankingFound = false;
    for (var user in _rankings) {
      if (user['uid'] == uid) {
        user['poopCount'] = events.length;
        user['lastPoop'] = events.isEmpty ? DateTime.now() : events.map((e) => e.timestamp).reduce((a, b) => a.isAfter(b) ? a : b);
        user['username'] = username;
        userRankingFound = true;
        break;
      }
    }
    if (!userRankingFound) {
      _rankings.add({
        'uid': uid,
        'username': username,
        'poopCount': events.length,
        'lastPoop': events.isEmpty ? DateTime.now() : events.map((e) => e.timestamp).reduce((a, b) => a.isAfter(b) ? a : b),
        'currentStreak': 0,
        'maxStreak': 0,
      });
    }
    _sortRanking();
    _publishRanking();

    save();
  }

  @override
  Future<int> backfillMissingDisplayNames(String uid, String correctName) async {
    int fixed = 0;
    for (var i = 0; i < _events.length; i++) {
      final ev = _events[i];
      if (ev.userId == uid && (ev.displayName == null || ev.displayName == 'Sin Nombre')) {
        _events[i] = KKEvent(
          id: ev.id,
          userId: ev.userId,
          displayName: correctName,
          timestamp: ev.timestamp,
          duration: ev.duration,
          consistency: ev.consistency,
          color: ev.color,
          location: ev.location,
          difficulty: ev.difficulty,
          estimatedWeight: ev.estimatedWeight,
          notes: ev.notes,
          latitude: ev.latitude,
          longitude: ev.longitude,
        );
        fixed++;
      }
    }
    return fixed;
  }
}
