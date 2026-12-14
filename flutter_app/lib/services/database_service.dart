import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart'; // Para leer useMockData
import '../models/event.dart';
import '../models/chat_message.dart';
import '../models/achievement.dart';
import '../models/achievement_stats.dart';

// Estructura para paginación
class PagedEventsResult {
  final List<KKEvent> events;
  final Object? cursor; // DocumentSnapshot o String
  final bool hasMore;

  PagedEventsResult({required this.events, this.cursor, required this.hasMore});
}

class DatabaseService {
  FirebaseFirestore get _db => FirebaseFirestore.instance;



  CollectionReference<KKEvent> get _eventsRef => _db.collection('events').withConverter<KKEvent>(
        fromFirestore: (snapshot, _) => KKEvent.fromFirestore(snapshot),
        toFirestore: (event, _) => event.toFirestore(),
      );

  CollectionReference<ChatMessage> get _chatRef => _db.collection('chat').withConverter<ChatMessage>(
        fromFirestore: (snapshot, _) => ChatMessage.fromFirestore(snapshot),
        toFirestore: (msg, _) => msg.toFirestore(),
      );

  // --- MOCK STORAGE EN MEMORIA ---
  static final List<KKEvent> _mockEvents = [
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

  static final List<Map<String, dynamic>> _mockRankings = [
    {'uid': 'mock_uid', 'username': 'David', 'poopCount': 15, 'lastPoop': DateTime.now()},
    {'uid': 'user_2', 'username': 'Carlos', 'poopCount': 12, 'lastPoop': DateTime.now().subtract(const Duration(hours: 3))},
    {'uid': 'user_3', 'username': 'Elena', 'poopCount': 9, 'lastPoop': DateTime.now().subtract(const Duration(hours: 12))},
    {'uid': 'user_4', 'username': 'Sonia', 'poopCount': 5, 'lastPoop': DateTime.now().subtract(const Duration(days: 2))},
  ];

  static final List<Map<String, dynamic>> _mockMonthlyStats = [];

  static final List<ChatMessage> _mockChatMessages = [
    ChatMessage(id: 'c1', userId: 'user_2', displayName: 'Carlos', content: '¿Quién va ganando hoy?', timestamp: DateTime.now().subtract(const Duration(minutes: 10))),
    ChatMessage(id: 'c2', userId: 'user_3', displayName: 'Elena', content: '¡Yo llevo 2 hoy!', timestamp: DateTime.now().subtract(const Duration(minutes: 8))),
    ChatMessage(id: 'c3', userId: 'mock_uid', displayName: 'David', content: 'Jajaja qué locura, yo acabo de registrar una Jurásica.', timestamp: DateTime.now().subtract(const Duration(minutes: 5))),
  ];

  static final _eventsStreamController = StreamController<List<KKEvent>>.broadcast();
  static final _rankingStreamController = StreamController<List<Map<String, dynamic>>>.broadcast();
  static final _chatStreamController = StreamController<List<ChatMessage>>.broadcast();
  
  static final List<Map<String, dynamic>> _mockDuels = [];
  static final _duelsStreamController = StreamController<List<Map<String, dynamic>>>.broadcast();
  
  static final _achievementUnlockedStreamController = StreamController<String>.broadcast();
  static Stream<String> get onAchievementUnlocked => _achievementUnlockedStreamController.stream;

  // Presencia de escritura
  static final Map<String, String> _mockTypingUsers = {};
  static final _typingStreamController = StreamController<Map<String, String>>.broadcast();

  // Lista blanca Mock
  static final List<Map<String, dynamic>> _mockAuthorizedEmails = [
    {'email': 'admin@kkpenco.com', 'role': 'admin', 'registered': true},
    {'email': 'amigo@kkpenco.com', 'role': 'user', 'registered': false},
  ];
  static final _authorizedEmailsStreamController = StreamController<List<Map<String, dynamic>>>.broadcast();

  static bool _mockDataLoaded = false;

  // Los ajustes de Firestore solo pueden fijarse una vez, antes del primer uso:
  // antes se reasignaban en cada `DatabaseService()` y el error se tragaba.
  static bool _firestoreSettingsApplied = false;

  DatabaseService() {
    // Configurar persistencia offline de Firestore
    if (!useMockData && !kIsWeb && !_firestoreSettingsApplied) {
      _firestoreSettingsApplied = true;
      try {
        _db.settings = const Settings(persistenceEnabled: true);
      } catch (e) {
        debugPrint('No se pudieron aplicar los ajustes de Firestore: $e');
      }
    }
    if (useMockData && !_mockDataLoaded) {
      _mockDataLoaded = true;
      _loadMockData();
    }
  }

  static List<dynamic> _parseJsonBackground(String rawJson) {
    return jsonDecode(rawJson) as List<dynamic>;
  }

  static Future<void> _loadMockData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Cargar Eventos
      final eventsJson = prefs.getString('mock_events');
      if (eventsJson != null) {
        final List<dynamic> list = await compute(_parseJsonBackground, eventsJson);
        _mockEvents.clear();
        _mockEvents.addAll(list.map((m) => KKEvent(
          id: m['id'] ?? '',
          userId: m['userId'] ?? '',
          displayName: m['username'],
          timestamp: DateTime.tryParse(m['timestamp'] ?? '') ?? DateTime.now(),
          duration: m['duration'],
          consistency: Consistency.values.firstWhere((c) => c.name == m['consistency'] || c.displayName == m['consistency'], orElse: () => Consistency.normal),
          color: PoopColor.values.firstWhere((c) => c.name == m['color'] || c.displayName == m['color'], orElse: () => PoopColor.cafe),
          location: LocationTag.values.firstWhere((c) => c.name == m['location'] || c.displayName == m['location'], orElse: () => LocationTag.casa),
          difficulty: m['difficulty'] ?? 3,
          estimatedWeight: (m['estimatedWeight'] ?? 150.0).toDouble(),
          notes: m['notes'],
          latitude: m['latitude'] != null ? (m['latitude'] as num).toDouble() : null,
          longitude: m['longitude'] != null ? (m['longitude'] as num).toDouble() : null,
        )));
        _eventsStreamController.add(List.from(_mockEvents));
      }

      // Cargar Mensajes
      final chatJson = prefs.getString('mock_chat');
      if (chatJson != null) {
        final List<dynamic> list = await compute(_parseJsonBackground, chatJson);
        _mockChatMessages.clear();
        _mockChatMessages.addAll(list.map((m) => ChatMessage(
          id: m['id'] ?? '',
          userId: m['userId'] ?? '',
          displayName: m['username'] ?? '',
          content: m['content'] ?? '',
          timestamp: DateTime.tryParse(m['timestamp'] ?? '') ?? DateTime.now(),
          type: m['type'] ?? 'text',
          reactions: Map<String, List<String>>.from(
            (m['reactions'] as Map<String, dynamic>? ?? {}).map(
              (k, v) => MapEntry(k, List<String>.from(v ?? [])),
            ),
          ),
          metadata: m['metadata'] as Map<String, dynamic>?,
        )));
        _chatStreamController.add(List.from(_mockChatMessages));
      }

      // Cargar Rankings
      final rankingsJson = prefs.getString('mock_rankings');
      if (rankingsJson != null) {
        final List<dynamic> list = await compute(_parseJsonBackground, rankingsJson);
        _mockRankings.clear();
        _mockRankings.addAll(list.map((m) => {
          'uid': m['uid'] ?? '',
          'username': m['username'] ?? '',
          'poopCount': m['poopCount'] ?? 0,
          'lastPoop': DateTime.tryParse(m['lastPoop'] ?? '') ?? DateTime.now(),
          'currentStreak': m['currentStreak'] ?? 0,
          'maxStreak': m['maxStreak'] ?? 0,
        }));
        _rankingStreamController.add(List.from(_mockRankings));
      }
    } catch (e) {
      debugPrint('Error al cargar datos simulados: $e');
    }
  }

  static Future<void> _saveMockData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Guardar Eventos
      final eventsJson = jsonEncode(_mockEvents.map((e) => {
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

      // Guardar Mensajes
      final chatJson = jsonEncode(_mockChatMessages.map((m) => {
        'id': m.id,
        'userId': m.userId,
        'username': m.displayName,
        'content': m.content,
        'timestamp': m.timestamp.toIso8601String(),
        'type': m.type,
        'reactions': m.reactions,
        'metadata': m.metadata,
      }).toList());
      await prefs.setString('mock_chat', chatJson);

      // Guardar Rankings
      final rankingsJson = jsonEncode(_mockRankings.map((r) => {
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

  // --- EVENTOS (TRACKER) ---

  // Agregar evento e incrementar contador del usuario en una transacción.
  // Devuelve el evento PERSISTIDO, con su ID real: la UI debe insertar ese en
  // su lista local (el que recibe puede traer un ID temporal que no coincide
  // con el doc, y borrar por ese ID fantasma fallaba siempre).
  // [waitForServerAck]: con la persistencia offline activada, el commit no
  // resuelve hasta el ack del servidor; la UI usa escritura optimista (false),
  // pero el widget de escritorio debe esperar o su isolate de background
  // moriría con la escritura solo en la cola local.
  Future<KKEvent> addEvent(KKEvent event, {bool waitForServerAck = false}) =>
      _afterOwnWrite(() => _addEvent(event, waitForServerAck: waitForServerAck));

  Future<KKEvent> _addEvent(KKEvent event, {required bool waitForServerAck}) async {
    if (useMockData) {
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
      _mockEvents.insert(0, newMockEvent);
      _eventsStreamController.add(List.from(_mockEvents));

      // Incrementar contador de ranking simulado
      for (var user in _mockRankings) {
        if (user['uid'] == event.userId || user['username'] == event.displayName) {
          user['poopCount'] = (user['poopCount'] as int) + 1;
          user['lastPoop'] = event.timestamp;
          break;
        }
      }
      _mockRankings.sort((a, b) => (b['poopCount'] as int).compareTo(a['poopCount'] as int));
      _rankingStreamController.add(List.from(_mockRankings));

      // Incrementar estadísticas mensuales simuladas
      final monthStr = "${event.timestamp.year}-${event.timestamp.month.toString().padLeft(2, '0')}";
      bool found = false;
      for (var stat in _mockMonthlyStats) {
        if (stat['userId'] == event.userId && stat['month'] == monthStr) {
          stat['count'] = (stat['count'] as int) + 1;
          stat['estimatedWeight'] = (stat['estimatedWeight'] as double) + event.estimatedWeight;
          found = true;
          break;
        }
      }
      if (!found) {
        _mockMonthlyStats.add({
          'userId': event.userId,
          'month': monthStr,
          'count': 1,
          'estimatedWeight': event.estimatedWeight,
        });
      }

      final kcoinsReward = event.kcoinsReward;
      await addKcoins(event.userId, kcoinsReward);

      await _updateUserStreaks(event.userId, event.displayName);
      await _updateActiveDuelsCount(event.userId);
      await _checkAndUnlockAchievements(event);
      _saveMockData();
      return newMockEvent;
    }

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

    final monthStr = "${event.timestamp.year}-${event.timestamp.month.toString().padLeft(2, '0')}";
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
        List<String>.from(userData?['achievements'] ?? const []);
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

    // Notificar los logros desbloqueados para el popup de la UI (optimista: la
    // escritura ya está encolada y visible localmente).
    void emitUnlocked() {
      for (final id in unlockedAchievements) {
        _achievementUnlockedStreamController.add(id);
      }
    }

    // Lógica secundaria: solo el recuento de duelos activos (consulta la
    // colección `duels`). Los logros ya van resueltos en el batch.
    Future<void> runSecondaryLogic() async {
      await _updateActiveDuelsCount(event.userId);
    }

    if (waitForServerAck) {
      await batch.commit();
      emitUnlocked();
      await runSecondaryLogic();
    } else {
      // Escritura optimista: la persistencia deja la escritura encolada y
      // visible localmente al instante; no se bloquea la UI esperando el ack
      unawaited(batch.commit().catchError((Object e) {
        debugPrint('Error al confirmar el guardado del evento: $e');
      }));
      emitUnlocked();
      unawaited(runSecondaryLogic().catchError((Object e) {
        debugPrint('Error en la lógica secundaria de addEvent: $e');
      }));
    }
    return persistedEvent;
  }

  // Verificar si un usuario tiene el rol admin en Firestore o en la sesión simulada
  Future<bool> isAdminUser(String? uid) async {
    if (uid == null) return false;
    if (useMockData) {
      final email = AuthService().currentUser?.email ?? '';
      return email.contains('admin') || uid == 'mock_uid';
    }
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (!doc.exists) return false;
      final data = doc.data();
      return data?['role'] == 'admin';
    } catch (_) {
      return false;
    }
  }

  // Eliminar evento y actualizar contadores del usuario
  Future<void> deleteEvent(KKEvent event) => _afterOwnWrite(() => _deleteEvent(event));

  Future<void> _deleteEvent(KKEvent event) async {
    // Validar seguridad de usuario y tiempo límite de 5 minutos (excepto si es administrador)
    final currentUserId = AuthService().currentUser?.uid;
    final bool isAdmin = await isAdminUser(currentUserId);

    if (event.userId != currentUserId && !isAdmin) {
      throw Exception("No tienes permisos para eliminar este registro.");
    }

    if (!isAdmin) {
      final diff = DateTime.now().difference(event.timestamp).inMinutes;
      if (diff >= 5) {
        throw Exception("Solo puedes eliminar registros durante los primeros 5 minutos.");
      }
    }

    if (useMockData) {
      final mockIndex = _mockEvents.indexWhere((e) => e.id == event.id);
      if (mockIndex < 0) {
        // Mismo aviso que en Firestore: no se revierte nada dos veces
        throw Exception('Este registro aún no se ha sincronizado o ya se borró. '
            'Inténtalo de nuevo en unos segundos.');
      }
      final deleted = _mockEvents[mockIndex];
      final withEvent = _chronological(_mockEvents, event.userId);
      _mockEvents.removeAt(mockIndex);
      _eventsStreamController.add(List.from(_mockEvents));
      final withoutEvent = _chronological(_mockEvents, event.userId);

      // Decrementar contador en rankings
      Map<String, dynamic>? rankUser;
      for (var user in _mockRankings) {
        if (user['uid'] == event.userId || user['username'] == event.displayName) {
          rankUser = user;
          int count = user['poopCount'] as int;
          if (count > 0) {
            user['poopCount'] = count - 1;
          }
          break;
        }
      }

      // Decrementar estadísticas mensuales
      final monthStr = "${event.timestamp.year}-${event.timestamp.month.toString().padLeft(2, '0')}";
      for (var stat in _mockMonthlyStats) {
        if (stat['userId'] == event.userId && stat['month'] == monthStr) {
          int count = stat['count'] as int;
          if (count > 0) {
            stat['count'] = count - 1;
            stat['estimatedWeight'] = (stat['estimatedWeight'] as double) - event.estimatedWeight;
          }
          break;
        }
      }

      // BUG-4: devolver los K$ de la KK y retirar los logros que solo
      // dependían de ella (mismo criterio que la rama de Firestore)
      final prefs = await SharedPreferences.getInstance();
      final kcoinsKey = 'zen_kcoins_${event.userId}';
      final kcoins = prefs.getInt(kcoinsKey) ?? 50;
      await prefs.setInt(kcoinsKey, max(0, kcoins - _refundFor(deleted)));

      final storedMax = rankUser?['maxStreak'] as int? ?? 0;
      final achKey = 'unlocked_achievements_${event.userId}';
      final achievements = prefs.getStringList(achKey) ?? ['first_poop'];
      final revoke = _achievementsLostOnDelete(
        withEvent: withEvent,
        withoutEvent: withoutEvent,
        currentStreak: rankUser?['currentStreak'] as int? ?? 0,
        maxStreak: storedMax,
        duelsCompleted: prefs.getInt('duels_completed_${event.userId}') ?? 0,
        kcoins: kcoins,
      );
      if (revoke.isNotEmpty) {
        achievements.removeWhere(revoke.contains);
        await prefs.setStringList(achKey, achievements);
      }

      await _updateUserStreaks(event.userId, event.displayName);
      if (rankUser != null) {
        rankUser['maxStreak'] = _maxStreakAfterDelete(storedMax, withEvent, withoutEvent);
        if (withoutEvent.isNotEmpty) rankUser['lastPoop'] = withoutEvent.last.timestamp;
      }
      _mockRankings.sort((a, b) => (b['poopCount'] as int).compareTo(a['poopCount'] as int));
      _rankingStreamController.add(List.from(_mockRankings));

      await _revertDuelPoint(deleted);
      await _saveMockData();
      return;
    }

    final eventRef = _db.collection('events').doc(event.id);
    final userRef = _db.collection('users').doc(event.userId);

    final monthStr = "${event.timestamp.year}-${event.timestamp.month.toString().padLeft(2, '0')}";
    final monthlyStatsRef = _db
        .collection('users')
        .doc(event.userId)
        .collection('monthly_stats')
        .doc(monthStr);

    // BUG-4: el historial del usuario permite recalcular sin la KK todo lo
    // que addEvent le sumó (achStats, lastPoop, rachas, logros). Cuesta una
    // lectura por evento, pero borrar solo se puede en los primeros 5 minutos
    // (o lo hace el admin), así que es una operación rara.
    final history = (await _eventsRef.where('userId', isEqualTo: event.userId).get())
        .docs
        .map((d) => d.data())
        .toList();
    final deleted = history.firstWhere((e) => e.id == event.id, orElse: () => event);
    final withoutEvent = _chronological(history.where((e) => e.id != event.id), event.userId);
    final withEvent = _chronological([...withoutEvent, deleted], event.userId);
    final statsWithout = _statsOf(withoutEvent);
    final newStreak = KKEvent.calculateStreak(withoutEvent.reversed.toList());

    // Transacción: si el evento ya no existe (doble toque, otro dispositivo)
    // no se revierte nada dos veces.
    final deletedNow = await _db.runTransaction<bool>((tx) async {
      final eventSnap = await tx.get(eventRef);
      if (!eventSnap.exists) return false;
      final user = (await tx.get(userRef)).data() ?? const <String, dynamic>{};
      final kcoins = user['kcoins'] as int? ?? 0;
      final storedMax = user['maxStreak'] as int? ?? 0;
      final revoke = _achievementsLostOnDelete(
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
        'kcoins': max(0, kcoins - _refundFor(deleted)),
        'achStats': statsWithout.toMap(),
        'lastPoop': withoutEvent.isEmpty
            ? FieldValue.delete()
            : Timestamp.fromDate(withoutEvent.last.timestamp),
        'currentStreak': newStreak,
        'maxStreak': _maxStreakAfterDelete(storedMax, withEvent, withoutEvent),
        if (revoke.isNotEmpty) 'achievements': FieldValue.arrayRemove(revoke),
      });
      tx.set(monthlyStatsRef, {
        'count': FieldValue.increment(-1),
        'estimatedWeight': FieldValue.increment(-deleted.estimatedWeight),
      }, SetOptions(merge: true));
      return true;
    });

    if (!deletedNow) {
      // Puede ser una KK recién creada cuyo guardado aún está en cola (sin
      // conexión): si se diera por borrada, reaparecería al sincronizar.
      throw Exception('Este registro aún no se ha sincronizado o ya se borró. '
          'Inténtalo de nuevo en unos segundos.');
    }
    await _revertDuelPoint(deleted);
  }

  /// K$ que se devuelven al borrar [event]: solo si es reciente (la ventana
  /// de 5 minutos en la que el usuario puede borrar). Al borrar el admin
  /// registros antiguos no se descuentan: pudieron darse con otra fórmula o
  /// venir de una copia restaurada, que no da K$.
  static int _refundFor(KKEvent event) =>
      DateTime.now().difference(event.timestamp) < const Duration(minutes: 5)
          ? event.kcoinsReward
          : 0;

  /// Eventos de [userId] en orden cronológico (el que necesita
  /// AchievementStats.fold para los contadores anuales).
  static List<KKEvent> _chronological(Iterable<KKEvent> events, String userId) =>
      events.where((e) => e.userId == userId).toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

  static AchievementStats _statsOf(List<KKEvent> chronological) {
    final stats = AchievementStats();
    for (final e in chronological) {
      stats.fold(e);
    }
    return stats;
  }

  /// Logros que se cumplen CON la KK borrada y no sin ella: son los que se
  /// retiran. Rachas, duelos y K$ se pasan iguales a las dos evaluaciones,
  /// así que solo pueden caer los que dependen de los eventos.
  static List<String> _achievementsLostOnDelete({
    required List<KKEvent> withEvent,
    required List<KKEvent> withoutEvent,
    required int currentStreak,
    required int maxStreak,
    required int duelsCompleted,
    required int kcoins,
  }) {
    List<String> satisfied(List<KKEvent> events) => evaluateUnlockedAchievements(
          existing: const [],
          stats: _statsOf(events),
          currentStreak: currentStreak,
          maxStreak: maxStreak,
          duelsCompleted: duelsCompleted,
          kcoins: kcoins,
        );
    final stillSatisfied = satisfied(withoutEvent).toSet();
    return satisfied(withEvent).where((id) => !stillSatisfied.contains(id)).toList();
  }

  /// maxStreak tras borrar: si el valor guardado lo explica el historial con
  /// la KK, se recalcula sin ella; si es mayor (viene de datos que el
  /// historial ya no tiene), se conserva.
  static int _maxStreakAfterDelete(int stored, List<KKEvent> withEvent, List<KKEvent> withoutEvent) {
    if (stored > KKEvent.calculateMaxStreak(withEvent)) return stored;
    return KKEvent.calculateMaxStreak(withoutEvent);
  }

  /// ¿Sumó un evento de [eventTime] punto en un duelo activo entre [start] y [end]?
  static bool _duelCountedEvent(DateTime? start, DateTime? end, DateTime eventTime) =>
      (start == null || !eventTime.isBefore(start)) &&
      (end == null || eventTime.isBefore(end));

  /// BUG-4: quita el punto que [event] sumó en los duelos ACTIVOS del autor.
  /// Si la KK cerró el duelo no se reabre (ya se avisó del resultado).
  Future<void> _revertDuelPoint(KKEvent event) async {
    try {
      if (useMockData) {
        for (final d in _mockDuels) {
          if (d['status'] != 'active' || !(d['participants'] as List).contains(event.userId)) continue;
          if (!_duelCountedEvent(d['startDate'] as DateTime?, d['endDate'] as DateTime?, event.timestamp)) continue;
          final field = d['challengerId'] == event.userId ? 'challengerCount' : 'challengedCount';
          final count = d[field] as int? ?? 0;
          if (count > 0) d[field] = count - 1;
        }
        _duelsStreamController.add(List.from(_mockDuels));
        return;
      }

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
            if (!_duelCountedEvent((data['startDate'] as Timestamp?)?.toDate(),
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

  // Obtener flujo de eventos del usuario actual
  Stream<List<KKEvent>> getEvents(String userId) {
    if (useMockData) {
      Future.microtask(() => _eventsStreamController.add(List.from(_mockEvents)));
      // Mismo filtro por usuario que la query real, para que Windows/mock no
      // muestre el historial de todo el grupo.
      return _eventsStreamController.stream.map(
        (events) => events.where((e) => e.userId == userId).toList(),
      );
    }
    return _eventsRef
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => doc.data()).toList());
  }

  // Obtener todos los eventos del grupo (SOLO para la exportación CSV de
  // admin y estadísticas). El backup personal usa getUserEvents.
  // Usa [limit] en pantallas de visualización para acotar lecturas; déjalo nulo en exportaciones.
  Future<List<KKEvent>> getAllEvents({int? limit}) async {
    if (useMockData) {
      return List.from(limit != null ? _mockEvents.take(limit) : _mockEvents);
    }
    Query<KKEvent> query = _eventsRef.orderBy('timestamp', descending: true);
    if (limit != null) {
      query = query.limit(limit);
    }
    final snapshot = await query.get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  // REN-3: el heatmap y el panel de estadísticas comparten una caché en
  // memoria de los eventos recientes del grupo. Antes cada apertura leía
  // 1500-2000 docs; ahora una lectura sirve a ambas pantallas durante
  // [_groupEventsTtl]. Registrar, borrar o restaurar KKs propias la invalida;
  // las de los demás aparecen al caducar o con el botón de refrescar. Cerrar
  // sesión también la vacía (AuthService.signOut).
  static const int groupEventsLimit = 2000;
  static const Duration _groupEventsTtl = Duration(minutes: 10);
  static List<KKEvent>? _groupEventsCache;
  static DateTime? _groupEventsCachedAt;
  // Cambia con cada invalidación: una lectura que estaba en vuelo cuando se
  // invalidó puede no incluir el cambio, así que no se guarda
  static int _groupEventsGen = 0;

  Future<List<KKEvent>> getRecentGroupEvents({bool forceRefresh = false}) async {
    final cache = _groupEventsCache;
    final cachedAt = _groupEventsCachedAt;
    if (!forceRefresh && cache != null && cachedAt != null) {
      final age = DateTime.now().difference(cachedAt);
      // Un reloj que retrocede (edad negativa) también la da por caducada
      if (!age.isNegative && age < _groupEventsTtl) return List.of(cache);
    }
    final gen = _groupEventsGen;
    // getAllEvents ya tiene su rama mock: la caché funciona igual en ambos modos
    final events = await getAllEvents(limit: groupEventsLimit);
    if (gen == _groupEventsGen) {
      _groupEventsCache = events;
      _groupEventsCachedAt = DateTime.now();
    }
    return List.of(events);
  }

  @visibleForTesting
  static bool get hasGroupEventsCache => _groupEventsCache != null;

  static void invalidateGroupEventsCache() {
    _groupEventsGen++;
    _groupEventsCache = null;
    _groupEventsCachedAt = null;
  }

  // Las escrituras propias invalidan la caché AL TERMINAR, bien o mal: así se
  // descartan también las lecturas que estaban en vuelo mientras tanto, y las
  // posteriores ya ven el cambio (Firestore aplica las escrituras locales).
  static Future<T> _afterOwnWrite<T>(Future<T> Function() write) async {
    try {
      return await write();
    } finally {
      invalidateGroupEventsCache();
    }
  }

  // Eventos de UN usuario (para el backup personal: exportar los del grupo
  // entero y reasignarlos al restaurar corrompía los datos).
  Future<List<KKEvent>> getUserEvents(String userId) async {
    if (useMockData) {
      return _mockEvents.where((e) => e.userId == userId).toList();
    }
    final snapshot = await _eventsRef
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .get();
    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  // --- PAGINACIÓN ---
  Future<PagedEventsResult> getEventsPaged(String userId, {int limit = 20, Object? cursor}) async {
    if (useMockData) {
      // Igual que la query real: solo los eventos del usuario
      final userEvents = _mockEvents.where((e) => e.userId == userId).toList();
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

  // --- RANKING ---

  // Obtener flujo de usuarios ordenados por poopCount descendente
  Stream<List<Map<String, dynamic>>> getRanking() {
    if (useMockData) {
      _mockRankings.sort((a, b) => (b['poopCount'] as int).compareTo(a['poopCount'] as int));
      Future.microtask(() => _rankingStreamController.add(List.from(_mockRankings)));
      return _rankingStreamController.stream.map((users) => users
          .map((u) => {
                ...u,
                'currentStreak': KKEvent.displayStreak(
                  u['currentStreak'] as int? ?? 0,
                  u['lastPoop'] as DateTime?,
                ),
              })
          .toList());
    }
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

  // --- CHAT (COS) ---

  // Obtener flujo de mensajes de chat en tiempo real
  Stream<List<ChatMessage>> getChatMessages({int limit = 50}) {
    if (useMockData) {
      Future.microtask(() => _chatStreamController.add(List.from(_mockChatMessages)));
      // Respetar el limit como la query real: los últimos N en orden cronológico
      return _chatStreamController.stream.map((messages) =>
          messages.length <= limit ? messages : messages.sublist(messages.length - limit));
    }
    return _chatRef
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => doc.data())
            .toList()
            .reversed // Para que se muestren en orden cronológico en la pantalla
            .toList());
  }

  // Enviar mensaje de chat
  Future<void> sendChatMessage(ChatMessage message) async {
    if (useMockData) {
      final newMockMsg = ChatMessage(
        id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
        userId: message.userId,
        displayName: message.displayName,
        content: message.content,
        timestamp: message.timestamp,
        type: message.type,
        reactions: message.reactions,
        metadata: message.metadata,
      );
      _mockChatMessages.add(newMockMsg);
      _chatStreamController.add(List.from(_mockChatMessages));
      _saveMockData();
      
      if (message.type == 'share_poop') {
        await addKcoins(message.userId, 10);
        await unlockAchievement(message.userId, 'socializer', message.displayName);
      }
      if (message.type == 'image') {
        await addKcoins(message.userId, 15);
        final prefs = await SharedPreferences.getInstance();
        final count = (prefs.getInt('photo_count_${message.userId}') ?? 0) + 1;
        await prefs.setInt('photo_count_${message.userId}', count);
        if (count >= 5) {
          await unlockAchievement(message.userId, 'toilet_photo', message.displayName);
        }
      }
      return;
    }
    // Los mensajes de sistema van firmados con el uid real del emisor:
    // las reglas de Firestore exigen senderUid == request.auth.uid
    var messageToSend = message;
    if (message.userId == 'system' && message.senderUid == null) {
      messageToSend = message.copyWith(senderUid: AuthService().currentUser?.uid);
    }

    // Subir la foto a Storage y guardar la URL de descarga: la ruta local
    // solo existe en el dispositivo del emisor
    final localPath = message.metadata?['imagePath'] as String?;
    if (message.type == 'image' && localPath != null && !localPath.startsWith('http')) {
      final storageRef = FirebaseStorage.instance
          .ref('chat_images/${message.userId}/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await storageRef.putFile(
        File(localPath),
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final downloadUrl = await storageRef.getDownloadURL();
      messageToSend = messageToSend.copyWith(
        metadata: {...messageToSend.metadata!, 'imagePath': downloadUrl},
      );
    }

    await _chatRef.add(messageToSend);
    if (message.type == 'share_poop') {
      await addKcoins(message.userId, 10);
      await unlockAchievement(message.userId, 'socializer', message.displayName);
    }
    if (message.type == 'image') {
      await addKcoins(message.userId, 15);
      final userRef = _db.collection('users').doc(message.userId);
      await userRef.set({
        'photoCount': FieldValue.increment(1),
      }, SetOptions(merge: true));
      final userSnap = await userRef.get();
      final count = userSnap.data()?['photoCount'] as int? ?? 0;
      if (count >= 5) {
        await unlockAchievement(message.userId, 'toilet_photo', message.displayName);
      }
    }
  }

  // Eliminar mensaje de chat (solo emisor o administrador)
  Future<void> deleteChatMessage(String messageId) async {
    final currentUserId = AuthService().currentUser?.uid;
    if (currentUserId == null) {
      throw Exception("Usuario no autenticado.");
    }

    if (useMockData) {
      _mockChatMessages.removeWhere((m) => m.id == messageId);
      _chatStreamController.add(List.from(_mockChatMessages));
      _saveMockData();
      return;
    }

    final docRef = _db.collection('chat').doc(messageId);
    final doc = await docRef.get();
    if (!doc.exists) {
      throw Exception("El mensaje no existe.");
    }

    final data = doc.data() as Map<String, dynamic>;
    final senderId = data['userId'] ?? '';
    final bool isAdmin = await isAdminUser(currentUserId);

    if (senderId == currentUserId || isAdmin) {
      await docRef.delete();
    } else {
      throw Exception("No tienes permisos para eliminar este mensaje.");
    }
  }

  // Actualizar los intentos y líderes de un reto de minijuego
  Future<void> updateChallengeAttempts(String messageId, String userId, String username, int score) async {
    if (useMockData) {
      for (int i = 0; i < _mockChatMessages.length; i++) {
        final msg = _mockChatMessages[i];
        if (msg.id == messageId) {
          final currentMeta = Map<String, dynamic>.from(msg.metadata ?? {});
          final attempts = Map<String, dynamic>.from(currentMeta['attempts'] ?? {});
          
          final currentBest = attempts[userId] as int? ?? 0;
          if (score > currentBest) {
            attempts[userId] = score;
          }
          currentMeta['attempts'] = attempts;
          
          final challengerScore = currentMeta['targetScore'] as int? ?? 0;
          final currentLeaderScore = currentMeta['leaderScore'] as int? ?? challengerScore;
          if (score > currentLeaderScore) {
            currentMeta['leaderName'] = username;
            currentMeta['leaderScore'] = score;
          }
          
          final updatedMsg = ChatMessage(
            id: msg.id,
            userId: msg.userId,
            displayName: msg.displayName,
            content: msg.content,
            timestamp: msg.timestamp,
            type: msg.type,
            reactions: msg.reactions,
            metadata: currentMeta,
          );
          _mockChatMessages[i] = updatedMsg;
          _chatStreamController.add(List.from(_mockChatMessages));
          _saveMockData();
          break;
        }
      }
      return;
    }
    
    final docRef = _db.collection('chat').doc(messageId);
    await _db.runTransaction((transaction) async {
      final snap = await transaction.get(docRef);
      if (!snap.exists) return;
      
      final data = snap.data() as Map<String, dynamic>;
      final metadata = Map<String, dynamic>.from(data['metadata'] ?? {});
      final attempts = Map<String, dynamic>.from(metadata['attempts'] ?? {});
      
      final currentBest = attempts[userId] as int? ?? 0;
      if (score > currentBest) {
        attempts[userId] = score;
      }
      metadata['attempts'] = attempts;
      
      final challengerScore = metadata['targetScore'] as int? ?? 0;
      final currentLeaderScore = metadata['leaderScore'] as int? ?? challengerScore;
      if (score > currentLeaderScore) {
        metadata['leaderName'] = username;
        metadata['leaderScore'] = score;
      }
      
      transaction.update(docRef, {'metadata': metadata});
    });
  }

  // --- REACCIONES ---
  Future<void> reactToMessage(String messageId, String emoji, String userId) async {
    if (useMockData) {
      for (var msg in _mockChatMessages) {
        if (msg.id == messageId) {
          final currentList = List<String>.from(msg.reactions[emoji] ?? []);
          bool isAdding = false;
          if (currentList.contains(userId)) {
            currentList.remove(userId);
          } else {
            currentList.add(userId);
            isAdding = true;
          }
          final newReactions = Map<String, List<String>>.from(msg.reactions);
          if (currentList.isEmpty) {
            newReactions.remove(emoji);
          } else {
            newReactions[emoji] = currentList;
          }
          final newMsg = ChatMessage(
            id: msg.id,
            userId: msg.userId,
            displayName: msg.displayName,
            content: msg.content,
            timestamp: msg.timestamp,
            type: msg.type,
            reactions: newReactions,
            metadata: msg.metadata,
          );
          final idx = _mockChatMessages.indexOf(msg);
          _mockChatMessages[idx] = newMsg;
          _chatStreamController.add(List.from(_mockChatMessages));
          
          if (isAdding) {
            await addKcoins(userId, 2);
            final prefs = await SharedPreferences.getInstance();
            final countKey = 'reaction_count_$userId';
            final count = (prefs.getInt(countKey) ?? 0) + 1;
            await prefs.setInt(countKey, count);
            if (count >= 10) {
              await unlockAchievement(userId, 'critic', null);
            }
          }
          _saveMockData();
          break;
        }
      }
      return;
    }

    bool shouldUnlockCritic = false;
    bool wasAdded = false;
    final docRef = _db.collection('chat').doc(messageId);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final data = snapshot.data() as Map<String, dynamic>;
      final reactionsData = data['reactions'] as Map<String, dynamic>? ?? {};
      
      final currentList = List<String>.from(reactionsData[emoji] ?? []);
      final bool isAdding = !currentList.contains(userId);
      wasAdded = isAdding;
      if (currentList.contains(userId)) {
        currentList.remove(userId);
      } else {
        currentList.add(userId);
      }

      // Sin reacciones de ese emoji se borra la clave (como en mock): una
      // lista vacía pintaba un chip «👍 0» en el chat.
      if (currentList.isEmpty) {
        reactionsData.remove(emoji);
      } else {
        reactionsData[emoji] = currentList;
      }
      transaction.update(docRef, {'reactions': reactionsData});

      if (isAdding) {
        final userRef = _db.collection('users').doc(userId);
        final userSnap = await transaction.get(userRef);
        int currentCount = 0;
        if (userSnap.exists) {
          currentCount = userSnap.data()?['reactionsCount'] as int? ?? 0;
        }
        final newCount = currentCount + 1;
        transaction.set(userRef, {
          'reactionsCount': newCount,
        }, SetOptions(merge: true));
        
        if (newCount >= 10) {
          shouldUnlockCritic = true;
        }
      }
    });

    if (wasAdded) {
      await addKcoins(userId, 2);
    }
    if (shouldUnlockCritic) {
      await unlockAchievement(userId, 'critic', null);
    }
  }

  // --- PRESENCIA / ESCRITURA ---
  Future<void> setTypingStatus(String userId, String username, bool isTyping) async {
    if (useMockData) {
      if (isTyping) {
        _mockTypingUsers[userId] = username;
      } else {
        _mockTypingUsers.remove(userId);
      }
      _typingStreamController.add(Map.from(_mockTypingUsers));
      return;
    }

    final docRef = _db.collection('typing').doc(userId);
    if (isTyping) {
      await docRef.set({
        'username': username,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } else {
      await docRef.delete();
    }
  }

  Stream<Map<String, String>> getTypingUsers() {
    if (useMockData) {
      Future.microtask(() => _typingStreamController.add(Map.from(_mockTypingUsers)));
      return _typingStreamController.stream;
    }

    // Combina los snapshots de Firestore con un tick periódico para reevaluar el
    // filtro de frescura (8 s) aunque no llegue un snapshot nuevo: si alguien
    // cierra la app con typing=true, su doc queda huérfano y de otro modo los
    // demás lo verían "escribiendo…" hasta que otro evento disparase un snapshot.
    QuerySnapshot<Map<String, dynamic>>? lastSnap;

    Map<String, String> build() {
      final map = <String, String>{};
      final snap = lastSnap;
      if (snap == null) return map;
      for (var doc in snap.docs) {
        final timestamp = doc.data()['timestamp'] as Timestamp?;
        if (timestamp != null &&
            DateTime.now().difference(timestamp.toDate()).inSeconds < 8) {
          map[doc.id] = doc.data()['username'] ?? 'Usuario';
        }
      }
      return map;
    }

    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
    Timer? ticker;
    late final StreamController<Map<String, String>> controller;
    controller = StreamController<Map<String, String>>(
      onListen: () {
        sub = _db.collection('typing').snapshots().listen((snap) {
          lastSnap = snap;
          controller.add(build());
        }, onError: controller.addError);
        ticker = Timer.periodic(const Duration(seconds: 3), (_) {
          if (lastSnap != null) controller.add(build());
        });
      },
      onCancel: () async {
        await sub?.cancel();
        ticker?.cancel();
      },
    );
    return controller.stream;
  }

  // Recalcular y actualizar rachas en base de datos (modo mock y borrados;
  // el alta con Firebase real actualiza la racha dentro del batch de addEvent)
  Future<void> _updateUserStreaks(String userId, String? username) async {
    try {
      if (useMockData) {
        final userEvents = _mockEvents.where((e) => e.userId == userId).toList();
        userEvents.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        final streak = KKEvent.calculateStreak(userEvents);

        // Buscar en _mockRankings
        bool found = false;
        for (var user in _mockRankings) {
          if (user['uid'] == userId) {
            final currentMax = user['maxStreak'] ?? 0;
            user['currentStreak'] = streak;
            user['maxStreak'] = streak > currentMax ? streak : currentMax;
            found = true;
            break;
          }
        }
        if (!found && username != null) {
          _mockRankings.add({
            'uid': userId,
            'username': username,
            'poopCount': 1,
            'lastPoop': DateTime.now(),
            'currentStreak': streak,
            'maxStreak': streak,
          });
        }
        return;
      }

      // Firestore real: solo se llama al borrar eventos. Al agregar, la racha
      // se calcula dentro del batch de addEvent con el lastPoop previo.
      final userRef = _db.collection('users').doc(userId);
      final userSnap = await userRef.get();
      final currentStreak = userSnap.data()?['currentStreak'] as int? ?? 0;
      final currentMax = userSnap.data()?['maxStreak'] as int? ?? 0;

      // Consultar dinámicamente limitando al tamaño de la racha actual + 2
      final limitCount = currentStreak > 0 ? (currentStreak + 2) : 5;
      final eventsSnapshot = await _db
          .collection('events')
          .where('userId', isEqualTo: userId)
          .orderBy('timestamp', descending: true)
          .limit(limitCount)
          .get();
      final events = eventsSnapshot.docs.map((doc) => KKEvent.fromFirestore(doc)).toList();
      final finalStreak = KKEvent.calculateStreak(events);
      final finalMaxStreak = finalStreak > currentMax ? finalStreak : currentMax;

      // Actualizar el documento de usuario
      await userRef.set({
        'currentStreak': finalStreak,
        'maxStreak': finalMaxStreak,
      }, SetOptions(merge: true));

    } catch (e) {
      debugPrint('Error al actualizar rachas del usuario: $e');
    }
  }

  // Obtener rachas del usuario
  Future<Map<String, int>> getUserStreaks(String userId) async {
    if (useMockData) {
      final userRank = _mockRankings.firstWhere(
        (u) => u['uid'] == userId,
        orElse: () => {'currentStreak': 0, 'maxStreak': 0},
      );
      return {
        'currentStreak': KKEvent.displayStreak(
          userRank['currentStreak'] as int? ?? 0,
          userRank['lastPoop'] as DateTime?,
        ),
        'maxStreak': userRank['maxStreak'] ?? 0,
      };
    }

    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (doc.exists) {
        final data = doc.data();
        return {
          'currentStreak': KKEvent.displayStreak(
            data?['currentStreak'] as int? ?? 0,
            (data?['lastPoop'] as Timestamp?)?.toDate(),
          ),
          'maxStreak': data?['maxStreak'] ?? 0,
        };
      }
    } catch (e) {
      debugPrint('Error al obtener rachas: $e');
    }
    return {'currentStreak': 0, 'maxStreak': 0};
  }

  Future<SharedPreferences> getSharedPreferences() async {
    return await SharedPreferences.getInstance();
  }

  Future<Map<String, dynamic>> getUserData(String userId) async {
    if (useMockData) {
      final prefs = await SharedPreferences.getInstance();
      final title = prefs.getString('equipped_title_$userId');
      final achievements = prefs.getStringList('unlocked_achievements_$userId') ?? ['first_poop'];
      return {
        'equippedTitle': title,
        'achievements': achievements,
      };
    }
    final doc = await _db.collection('users').doc(userId).get();
    return doc.data() ?? {};
  }

  // --- NOTIFICACIONES PUSH (token FCM y preferencias) ---

  // Preferencias por defecto: eventos activados (aviso base), duelos activados,
  // chat desactivado (opt-in desde el menú de Perfil). Las Cloud Functions usan
  // exactamente estos mismos defaults al decidir a quién enviar.
  static const Map<String, bool> defaultNotifPrefs = {
    'events': true,
    'duels': true,
    'chat': false,
  };

  // Datos que solo lee el dueño (SEG-4): email y tokens FCM. El doc de
  // `users` lo lee todo el grupo; las Cloud Functions leen este con el Admin
  // SDK.
  DocumentReference<Map<String, dynamic>> privateDataRef(String userId) =>
      _db.collection('users').doc(userId).collection('private').doc('data');

  // Añade el token FCM del dispositivo a la lista del usuario: con un token
  // por cuenta (BUG-12) las push solo llegaban al último móvil registrado.
  // [replaces] es el token anterior de este mismo dispositivo (renovación).
  Future<void> saveFcmToken(String userId, String token, {String? replaces}) async {
    if (useMockData) return;
    final ref = privateDataRef(userId);
    if (replaces != null && replaces != token) {
      await ref.set({
        'fcmTokens': FieldValue.arrayRemove([replaces]),
      }, SetOptions(merge: true));
    }
    await ref.set({
      'fcmTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true));
  }

  // Quita el token de este dispositivo (al cerrar sesión): sin esto el móvil
  // seguiría recibiendo los avisos de la cuenta antigua.
  Future<void> clearFcmToken(String userId, String token) async {
    if (useMockData) return;
    try {
      // update y no set: tras borrar la cuenta no debe recrear el doc
      await privateDataRef(userId).update({
        'fcmTokens': FieldValue.arrayRemove([token]),
      });
    } catch (e) {
      // Cuenta recién borrada (el doc ya no existe): nada que limpiar.
      debugPrint('Error al borrar el token FCM: $e');
    }
  }

  // Lee las preferencias de notificación, rellenando los que falten con los
  // defaults.
  Future<Map<String, bool>> getNotificationPrefs(String userId) async {
    if (useMockData) {
      final prefs = await SharedPreferences.getInstance();
      return {
        for (final e in defaultNotifPrefs.entries)
          e.key: prefs.getBool('notif_${e.key}_$userId') ?? e.value,
      };
    }
    final doc = await _db.collection('users').doc(userId).get();
    final raw = (doc.data()?['notifPrefs'] as Map<String, dynamic>?) ?? {};
    return {
      for (final e in defaultNotifPrefs.entries)
        e.key: raw[e.key] as bool? ?? e.value,
    };
  }

  // Guarda las preferencias de notificación del usuario.
  Future<void> updateNotificationPrefs(
      String userId, Map<String, bool> prefs) async {
    if (useMockData) {
      final sp = await SharedPreferences.getInstance();
      for (final e in prefs.entries) {
        await sp.setBool('notif_${e.key}_$userId', e.value);
      }
      return;
    }
    await _db.collection('users').doc(userId).set({
      'notifPrefs': prefs,
    }, SetOptions(merge: true));
  }

  Future<void> updateUserTitle(String userId, String? title) async {
    await _db.collection('users').doc(userId).set({
      'equippedTitle': title,
    }, SetOptions(merge: true));
  }

  Future<void> updateMockUserTitle(String userId, String? title) async {
    for (var r in _mockRankings) {
      if (r['uid'] == userId) {
        r['equippedTitle'] = title;
        break;
      }
    }
    _rankingStreamController.add(List.from(_mockRankings));
  }

  // --- LOOP DE MEJORA Y TIENDA ZEN (K-COINS / SKINS) ---
  Future<Map<String, dynamic>> getUserZenProfile(String userId) async {
    if (useMockData) {
      final prefs = await SharedPreferences.getInstance();
      final kcoins = prefs.getInt('zen_kcoins_$userId') ?? 50; // Inicia con 50 de regalo en mock
      final equippedSkin = prefs.getString('zen_equipped_skin_$userId') ?? '💩';
      final unlockedSkins = prefs.getStringList('zen_unlocked_skins_$userId') ?? ['💩'];
      final equippedTitle = prefs.getString('equipped_title_$userId');
      
      final activePowerups = {
        'shield': prefs.getBool('zen_powerup_shield_$userId') ?? false,
        'spring': prefs.getBool('zen_powerup_spring_$userId') ?? false,
        'magnet': prefs.getBool('zen_powerup_magnet_$userId') ?? false,
        'life': prefs.getBool('zen_powerup_life_$userId') ?? false,
        'passive_magnet': prefs.getBool('zen_passive_magnet_$userId') ?? false,
        'passive_insurance': prefs.getBool('zen_passive_insurance_$userId') ?? false,
      };

      return {
        'kcoins': kcoins,
        'equippedSkin': equippedSkin,
        'unlockedSkins': unlockedSkins,
        'equippedTitle': equippedTitle,
        'activePowerups': activePowerups,
      };
    }
    
    // Perfil por defecto: se usa si el documento no existe o si la lectura de
    // Firestore falla (sin conexión, primer arranque, etc.), para que entrar
    // al Modo Juanito nunca reviente con un error visible al usuario.
    Map<String, dynamic> defaultProfile() => {
      'kcoins': 0,
      'equippedSkin': '💩',
      'unlockedSkins': ['💩'],
      'equippedTitle': null,
      'activePowerups': <String, dynamic>{},
    };

    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return defaultProfile();
      final data = doc.data();

      List<String> unlockedSkins = ['💩'];
      if (data?['unlockedSkins'] is Iterable) {
        unlockedSkins = (data!['unlockedSkins'] as Iterable).map((e) => e.toString()).toList();
      }

      return {
        'kcoins': data?['kcoins'] ?? 0,
        'equippedSkin': data?['equippedSkin'] ?? '💩',
        'unlockedSkins': unlockedSkins,
        'equippedTitle': data?['equippedTitle'],
        'activePowerups': data?['activePowerups'] ?? <String, dynamic>{},
      };
    } catch (e) {
      debugPrint('Error leyendo perfil Zen de Firestore: $e');
      return defaultProfile();
    }
  }

  Future<void> addKcoins(String userId, int amount) async {
    try {
      if (useMockData) {
        final prefs = await SharedPreferences.getInstance();
        final key = 'zen_kcoins_$userId';
        final current = prefs.getInt(key) ?? 50;
        final newAmt = (current + amount).clamp(0, 99999);
        await prefs.setInt(key, newAmt);
        
        // Actualizar localmente en rankings mock
        for (var user in _mockRankings) {
          if (user['uid'] == userId) {
            user['kcoins'] = newAmt;
            break;
          }
        }
        _rankingStreamController.add(List.from(_mockRankings));
        
        if (newAmt >= 500) {
          await unlockAchievement(userId, 'caca_capitalist', null);
        }
        return;
      }
      
      final userRef = _db.collection('users').doc(userId);
      await userRef.set({
        'kcoins': FieldValue.increment(amount),
      }, SetOptions(merge: true));

      // El logro solo puede desbloquearse con incrementos positivos, y una vez
      // desbloqueado (o verificado en esta sesión) no hace falta releer el
      // saldo tras cada increment: los minijuegos llaman esto muy a menudo.
      if (amount > 0 && !_capitalistDone.contains(userId)) {
        final doc = await userRef.get();
        final data = doc.data();
        final achievements = List<String>.from(data?['achievements'] ?? const []);
        if (achievements.contains('caca_capitalist')) {
          _capitalistDone.add(userId);
        } else if ((data?['kcoins'] as int? ?? 0) >= 500) {
          _capitalistDone.add(userId);
          await unlockAchievement(userId, 'caca_capitalist', null);
        }
      }
    } catch (e) {
      debugPrint('Error al agregar Kcoins: $e');
    }
  }

  // Usuarios con 'caca_capitalist' ya desbloqueado en esta sesión (evita un
  // get por cada addKcoins una vez conseguido el logro).
  static final Set<String> _capitalistDone = {};

  Future<bool> buySkin(String userId, String skin, int cost) async {
    try {
      if (useMockData) {
        final profile = await getUserZenProfile(userId);
        final kcoins = (profile['kcoins'] as num?)?.toInt() ?? 0;
        final unlocked = List<String>.from(profile['unlockedSkins']);

        if (kcoins < cost || unlocked.contains(skin)) {
          return false;
        }

        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('zen_kcoins_$userId', kcoins - cost);
        unlocked.add(skin);
        await prefs.setStringList('zen_unlocked_skins_$userId', unlocked);

        if (unlocked.length >= 3) {
          await unlockAchievement(userId, 'fashion_poop', null);
        }
        return true;
      }

      // Saldo y skins se validan DENTRO de la transacción (mismo patrón que
      // buyPowerupTransaction): validar con una lectura previa permitía que
      // dos compras simultáneas dejaran el saldo en negativo.
      final userRef = _db.collection('users').doc(userId);
      int skinsAfterPurchase = 0;
      final bought = await _db.runTransaction<bool>((transaction) async {
        final snap = await transaction.get(userRef);
        if (!snap.exists) return false;

        final data = snap.data();
        final currentCoins = data?['kcoins'] as int? ?? 0;
        final unlocked = (data?['unlockedSkins'] is Iterable)
            ? (data!['unlockedSkins'] as Iterable).map((e) => e.toString()).toList()
            : <String>['💩'];

        if (currentCoins < cost || unlocked.contains(skin)) return false;

        transaction.update(userRef, {
          'kcoins': FieldValue.increment(-cost),
          'unlockedSkins': FieldValue.arrayUnion([skin]),
        });
        skinsAfterPurchase = unlocked.length + 1;
        return true;
      });

      if (!bought) return false;

      if (skinsAfterPurchase >= 3) {
        await unlockAchievement(userId, 'fashion_poop', null);
      }
      return true;
    } catch (e) {
      debugPrint('Error al comprar skin: $e');
      return false;
    }
  }

  Future<bool> buyPowerupTransaction(String userId, String powerupId, int cost, {bool isPassive = false}) async {
    try {
      if (useMockData) {
        final prefs = await SharedPreferences.getInstance();
        final currentCoins = prefs.getInt('zen_kcoins_$userId') ?? 50;
        
        if (currentCoins < cost) return false;
        
        await prefs.setInt('zen_kcoins_$userId', currentCoins - cost);
        if (isPassive) {
          await prefs.setBool('zen_passive_${powerupId}_$userId', true);
        } else {
          await prefs.setBool('zen_powerup_${powerupId}_$userId', true);
        }
        
        // Actualizar localmente en rankings mock
        for (var user in _mockRankings) {
          if (user['uid'] == userId) {
            user['kcoins'] = currentCoins - cost;
            break;
          }
        }
        _rankingStreamController.add(List.from(_mockRankings));
        return true;
      }

      final userRef = _db.collection('users').doc(userId);
      return await _db.runTransaction<bool>((transaction) async {
        final snap = await transaction.get(userRef);
        if (!snap.exists) return false;
        
        final data = snap.data();
        final currentCoins = data?['kcoins'] as int? ?? 0;
        
        if (currentCoins < cost) return false;
        
        String dbKey = isPassive ? 'activePowerups.passive_$powerupId' : 'activePowerups.$powerupId';
        
        transaction.update(userRef, {
          'kcoins': FieldValue.increment(-cost),
          dbKey: true,
        });
        
        return true;
      });
    } catch (e) {
      debugPrint('Error en transacción de powerup: $e');
      return false;
    }
  }

  /// Gasta un power-up de un solo uso (shield/spring/magnet/life) al empezar
  /// una partida que lo aprovecha. Los pasivos no se consumen nunca.
  Future<void> consumePowerup(String userId, String powerupId) async {
    try {
      if (useMockData) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('zen_powerup_${powerupId}_$userId', false);
        return;
      }
      await _db.collection('users').doc(userId).set({
        'activePowerups': {powerupId: false},
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error al consumir powerup: $e');
    }
  }

  Future<void> equipSkin(String userId, String skin) async {
    try {
      if (useMockData) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('zen_equipped_skin_$userId', skin);
        return;
      }
      await _db.collection('users').doc(userId).set({
        'equippedSkin': skin,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error al equipar skin: $e');
    }
  }


  Future<void> unlockAchievement(String userId, String achievementId, String? username) async {
    try {
      if (useMockData) {
        final prefs = await SharedPreferences.getInstance();
        final key = 'unlocked_achievements_$userId';
        final list = prefs.getStringList(key) ?? ['first_poop'];
        if (!list.contains(achievementId)) {
          list.add(achievementId);
          await prefs.setStringList(key, list);
          
          _achievementUnlockedStreamController.add(achievementId);
        }
        return;
      }

      final userRef = _db.collection('users').doc(userId);
      final snap = await userRef.get();
      final list = List<String>.from(snap.data()?['achievements'] ?? []);
      if (!list.contains(achievementId)) {
        await userRef.set({
          'achievements': FieldValue.arrayUnion([achievementId]),
        }, SetOptions(merge: true));

        _achievementUnlockedStreamController.add(achievementId);
      }
    } catch (e) {
      debugPrint('Error al desbloquear logro: $e');
    }
  }

  Future<void> shareAchievementToChat(String userId, String username, String achievementId) async {
    try {
      final ach = Achievement.list.firstWhere((a) => a.id == achievementId);
      await sendChatMessage(ChatMessage(
        id: '',
        userId: 'system',
        displayName: 'Sistema 🏆',
        content: '¡$username ha desbloqueado el logro: *"${ach.title}"*! 🌟\n"${ach.description}"',
        timestamp: DateTime.now(),
        type: 'system',
      ));
    } catch (e) {
      debugPrint('Error al compartir logro en el chat: $e');
    }
  }

  // --- DUELOS 1v1 y NUDGES ---

  // Un duelo terminado se sigue mostrando (como resultado) durante estas horas
  // y después desaparece del banner.
  static const int _finishedDuelVisibleHours = 48;

  // ¿Debe aparecer el duelo en el banner? Pendientes y activos siempre; los
  // terminados solo como tarjeta de resultado durante un tiempo limitado (los
  // duelos 'finished' sin finishedAt son históricos y se ocultan).
  static bool _isDuelVisible(Map<String, dynamic> duel) {
    if (duel['status'] != 'finished') return true;
    final finishedAt = duel['finishedAt'];
    return finishedAt is DateTime &&
        DateTime.now().difference(finishedAt).inHours < _finishedDuelVisibleHours;
  }

  // Obtener flujo de duelos del usuario actual (en curso + resultados recientes)
  Stream<List<Map<String, dynamic>>> getActiveDuels(String userId) {
    if (useMockData) {
      Future.microtask(() => _duelsStreamController.add(List.from(_mockDuels)));
      return _duelsStreamController.stream.map(
        (duels) => duels.where(_isDuelVisible).toList(),
      );
    }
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
            .where(_isDuelVisible)
            .toList());
  }

  // Enviar un desafío de duelo 1v1
  Future<void> sendDuelChallenge(String targetUid, String targetUsername) async {
    final user = AuthService().currentUser;
    if (user == null) return;
    final challengerName = user.displayName;

    if (useMockData) {
      final newDuel = {
        'id': 'duel_${DateTime.now().millisecondsSinceEpoch}',
        'challengerId': user.uid,
        'challengerName': challengerName,
        'challengedId': targetUid,
        'challengedName': targetUsername,
        'startDate': DateTime.now(),
        'endDate': DateTime.now().add(const Duration(days: 7)),
        'challengerCount': 0,
        'challengedCount': 0,
        'status': 'pending',
        'participants': [user.uid, targetUid],
      };
      _mockDuels.add(newDuel);
      _duelsStreamController.add(List.from(_mockDuels));

      await sendChatMessage(ChatMessage(
        id: '',
        userId: 'system',
        displayName: 'Desafío ⚔️',
        content: '¡$challengerName ha desafiado a $targetUsername a un duelo de cacas de 7 días! 💩🔥',
        timestamp: DateTime.now(),
        type: 'system',
      ));
      return;
    }

    final duelRef = _db.collection('duels').doc();
    await duelRef.set({
      'challengerId': user.uid,
      'challengerName': challengerName,
      'challengedId': targetUid,
      'challengedName': targetUsername,
      'startDate': FieldValue.serverTimestamp(),
      'endDate': Timestamp.fromDate(DateTime.now().add(const Duration(days: 7))),
      'challengerCount': 0,
      'challengedCount': 0,
      'status': 'pending',
      'participants': [user.uid, targetUid],
    });

    await sendChatMessage(ChatMessage(
      id: '',
      userId: 'system',
      displayName: 'Desafío ⚔️',
      content: '¡$challengerName ha desafiado a $targetUsername a un duelo de cacas de 7 días! 💩🔥',
      timestamp: DateTime.now(),
      type: 'system',
    ));
  }

  // Aceptar un desafío de duelo 1v1
  Future<void> acceptDuelChallenge(String duelId) async {
    if (useMockData) {
      for (var d in _mockDuels) {
        if (d['id'] == duelId) {
          d['status'] = 'active';
          d['startDate'] = DateTime.now();
          d['endDate'] = DateTime.now().add(const Duration(days: 7));
          
          _duelsStreamController.add(List.from(_mockDuels));

          await sendChatMessage(ChatMessage(
            id: '',
            userId: 'system',
            displayName: 'Duelo Activo ⚔️',
            content: '¡El duelo entre ${d['challengerName']} y ${d['challengedName']} ha comenzado! Que gane el más regular. 💩🏁',
            timestamp: DateTime.now(),
            type: 'system',
          ));
          break;
        }
      }
      return;
    }

    final duelRef = _db.collection('duels').doc(duelId);
    final snap = await duelRef.get();
    if (!snap.exists) return;
    final data = snap.data();
    if (data == null) return;

    await duelRef.update({
      'status': 'active',
      'startDate': FieldValue.serverTimestamp(),
      'endDate': Timestamp.fromDate(DateTime.now().add(const Duration(days: 7))),
    });

    await sendChatMessage(ChatMessage(
      id: '',
      userId: 'system',
      displayName: 'Duelo Activo ⚔️',
      content: '¡El duelo entre ${data['challengerName']} y ${data['challengedName']} ha comenzado! Que gane el más regular. 💩🏁',
      timestamp: DateTime.now(),
      type: 'system',
    ));
  }

  // Enviar un empujón de racha (Nudge)
  Future<void> sendNudge(String targetUid, String targetUsername, int streak) async {
    final user = AuthService().currentUser;
    if (user == null) return;
    final challengerName = user.displayName;

    await sendChatMessage(ChatMessage(
      id: '',
      userId: 'system',
      displayName: 'Empujón ⚡',
      content: '¡$challengerName le ha dado un empujón a $targetUsername para que no pierda su racha de $streak días! 💩🏃‍♂️💨',
      timestamp: DateTime.now(),
      type: 'system',
    ));

    if (useMockData) {
      final prefs = await SharedPreferences.getInstance();
      final countKey = 'nudge_count_${user.uid}';
      final count = (prefs.getInt(countKey) ?? 0) + 1;
      await prefs.setInt(countKey, count);
      if (count >= 10) {
        await unlockAchievement(user.uid, 'nudge_master', challengerName);
      }
    } else {
      final userRef = _db.collection('users').doc(user.uid);
      await userRef.set({
        'nudgeCount': FieldValue.increment(1),
      }, SetOptions(merge: true));
      final userSnap = await userRef.get();
      final count = userSnap.data()?['nudgeCount'] as int? ?? 0;
      if (count >= 10) {
        await unlockAchievement(user.uid, 'nudge_master', challengerName);
      }
    }
  }

  // Regla de fin de duelo, IDÉNTICA en mock y Firebase: gana el primero en
  // llegar a 5 puntos o, si nadie llega, el que vaya por delante al vencer
  // endDate (antes mock terminaba a 5 y Firebase solo por fecha, y en
  // producción un 5-0 seguía "en curso" durante días).
  static const int duelTargetScore = 5;

  Future<void> _updateActiveDuelsCount(String userId) async {
    try {
      if (useMockData) {
        final now = DateTime.now();
        for (var d in _mockDuels) {
          if (d['status'] == 'active' && d['participants'].contains(userId)) {
            final endDate = d['endDate'];
            final expired = endDate is DateTime && endDate.isBefore(now);

            // El punto del evento actual solo cuenta si el duelo sigue vivo
            if (!expired) {
              if (d['challengerId'] == userId) {
                d['challengerCount'] = (d['challengerCount'] as int) + 1;
              } else if (d['challengedId'] == userId) {
                d['challengedCount'] = (d['challengedCount'] as int) + 1;
              }
            }

            final chCount = d['challengerCount'] as int;
            final cdCount = d['challengedCount'] as int;
            if (expired || chCount >= duelTargetScore || cdCount >= duelTargetScore) {
              d['status'] = 'finished';
              d['finishedAt'] = DateTime.now();

              String winnerName = 'Empate';
              String? winnerId;
              if (chCount > cdCount) {
                winnerId = d['challengerId'];
                winnerName = d['challengerName'];
              } else if (cdCount > chCount) {
                winnerId = d['challengedId'];
                winnerName = d['challengedName'];
              }

              if (winnerId != null) {
                await unlockAchievement(winnerId, 'duelist', winnerName);
              }

              // Incrementar contador de duelos completados
              final prefs = await SharedPreferences.getInstance();
              for (var pId in d['participants']) {
                final key = 'duels_completed_$pId';
                final count = (prefs.getInt(key) ?? 0) + 1;
                await prefs.setInt(key, count);
                if (count >= 5) {
                  final pName = pId == d['challengerId'] ? d['challengerName'] : d['challengedName'];
                  await unlockAchievement(pId, 'duel_master', pName);
                }
              }

              await sendChatMessage(ChatMessage(
                id: '',
                userId: 'system',
                displayName: 'Duelo Finalizado 🏆',
                content: 'El duelo entre ${d['challengerName']} y ${d['challengedName']} ha terminado. ¡El ganador es: $winnerName! con un marcador de $chCount a $cdCount 💩',
                timestamp: DateTime.now(),
                type: 'system',
              ));
            }
          }
        }
        _duelsStreamController.add(List.from(_mockDuels));
        return;
      }

      final now = DateTime.now();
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
            final expired = endDate != null && endDate.isBefore(now);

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
          if (e.code == 'unavailable' && (endDate == null || endDate.isAfter(now))) {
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
        final chName = result['challengerName'] as String;
        final cdName = result['challengedName'] as String;

        String winnerName = 'Empate';
        String? winnerId;
        if (chCount > cdCount) {
          winnerName = chName;
          winnerId = result['challengerId'] as String;
        } else if (cdCount > chCount) {
          winnerName = cdName;
          winnerId = result['challengedId'] as String;
        }

        if (winnerId != null) {
          await unlockAchievement(winnerId, 'duelist', winnerName);
        }

        await sendChatMessage(ChatMessage(
          id: '',
          userId: 'system',
          displayName: 'Duelo Finalizado 🏆',
          content: 'El duelo entre $chName y $cdName ha terminado. ¡El ganador es: $winnerName! con un marcador de $chCount a $cdCount 💩',
          timestamp: DateTime.now(),
          type: 'system',
        ));
      }

    } catch (e) {
      debugPrint('Error al actualizar contadores de duelos: $e');
    }
  }

  // SOLO modo simulación: mismos umbrales que addEvent en Firestore
  // (evaluateUnlockedAchievements), con los contadores recalculados desde los
  // eventos simulados del usuario. Antes era una copia de ~300 líneas de las
  // reglas que se desincronizaba de la versión real (ARQ-2).
  Future<void> _checkAndUnlockAchievements(KKEvent event) async {
    try {
      final userId = event.userId;
      final prefs = await SharedPreferences.getInstance();

      final userEvents = _mockEvents.where((e) => e.userId == userId).toList()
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
        duelsCompleted: prefs.getInt('duels_completed_$userId') ?? 0,
        kcoins: prefs.getInt('zen_kcoins_$userId') ?? 50,
      );
      for (final id in unlocked) {
        await unlockAchievement(userId, id, event.displayName);
      }
    } catch (e) {
      debugPrint('Error al verificar logros: $e');
    }
  }

  // SOLO modo simulación. En producción el borrado completo lo hace la Cloud
  // Function `deleteMyAccount` (vía AuthService.deleteMyAccountRemote): el
  // antiguo batch de cliente era imposible con las reglas actuales (el dueño
  // no puede borrar su doc de `users` ni eventos de más de 5 minutos, y
  // tocaba colecciones sin reglas), así que fallaba SIEMPRE.
  Future<void> deleteAllUserData(String uid) async {
    if (!useMockData) {
      throw UnsupportedError(
        'En producción el borrado de cuenta se hace con la Cloud Function deleteMyAccount.',
      );
    }

    // 1. Eliminar eventos de mock
    _mockEvents.removeWhere((e) => e.userId == uid);
    _eventsStreamController.add(List.from(_mockEvents));

    // 2. Eliminar rankings de mock
    _mockRankings.removeWhere((r) => r['uid'] == uid);
    _rankingStreamController.add(List.from(_mockRankings));

    // 3. Limpiar SharedPreferences locales del simulador
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('high_score_caca_catch');
    await prefs.remove('high_score_flappy_poop');
    await prefs.remove('high_score_toilet_jump');
    await prefs.remove('high_score_poop_invaders');
    await prefs.remove('mock_events');
    await prefs.remove('mock_rankings');
    await prefs.remove('zen_profile_$uid');
    await prefs.remove('achievements_$uid');
    await prefs.remove('zen_kcoins_$uid');
    await prefs.remove('zen_equipped_skin_$uid');
    await prefs.remove('zen_unlocked_skins_$uid');
    await prefs.remove('unlocked_achievements_$uid');
    await prefs.remove('equipped_title_$uid');
    _saveMockData();
  }

  // Restaura el historial PROPIO del usuario desde un backup. El llamador
  // (perfil) ya descarta los eventos cuyo userId original no sea el propio;
  // aquí además se generan SIEMPRE IDs nuevos: reutilizar los del JSON podía
  // chocar con (y sobreescribir) documentos de otros usuarios.
  Future<void> importBackupEvents(String uid, String username, List<KKEvent> events) =>
      _afterOwnWrite(() => _importBackupEvents(uid, username, events));

  Future<void> _importBackupEvents(String uid, String username, List<KKEvent> events) async {
    if (useMockData) {
      // 1. Eliminar eventos antiguos de mock del usuario
      _mockEvents.removeWhere((e) => e.userId == uid);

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
        _mockEvents.add(securedEvent);
      }
      
      // Ordenar por fecha descendente
      _mockEvents.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _eventsStreamController.add(List.from(_mockEvents));

      // 3. Recalcular contadores en rankings
      bool userRankingFound = false;
      for (var user in _mockRankings) {
        if (user['uid'] == uid) {
          user['poopCount'] = events.length;
          user['lastPoop'] = events.isEmpty ? DateTime.now() : events.map((e) => e.timestamp).reduce((a, b) => a.isAfter(b) ? a : b);
          user['username'] = username;
          userRankingFound = true;
          break;
        }
      }
      if (!userRankingFound) {
        _mockRankings.add({
          'uid': uid,
          'username': username,
          'poopCount': events.length,
          'lastPoop': events.isEmpty ? DateTime.now() : events.map((e) => e.timestamp).reduce((a, b) => a.isAfter(b) ? a : b),
          'currentStreak': 0,
          'maxStreak': 0,
        });
      }
      _mockRankings.sort((a, b) => (b['poopCount'] as int).compareTo(a['poopCount'] as int));
      _rankingStreamController.add(List.from(_mockRankings));

      // 4. Recalcular estadísticas mensuales simuladas
      _mockMonthlyStats.removeWhere((stat) => stat['userId'] == uid);
      final Map<String, List<KKEvent>> groupedByMonth = {};
      for (var ev in events) {
        final monthStr = "${ev.timestamp.year}-${ev.timestamp.month.toString().padLeft(2, '0')}";
        groupedByMonth.putIfAbsent(monthStr, () => []).add(ev);
      }
      groupedByMonth.forEach((monthStr, list) {
        final totalWeight = list.fold(0.0, (double sum, e) => sum + e.estimatedWeight);
        _mockMonthlyStats.add({
          'userId': uid,
          'month': monthStr,
          'count': list.length,
          'estimatedWeight': totalWeight,
        });
      });

      _saveMockData();
      return;
    }

    // En producción (Firestore):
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
      final monthStr = "${ev.timestamp.year}-${ev.timestamp.month.toString().padLeft(2, '0')}";
      groupedByMonth.putIfAbsent(monthStr, () => []).add(ev);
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

  // Repara registros propios grabados como "Sin Nombre" (o sin nombre) por el
  // desajuste entre el displayName de Auth y el username de Firestore — ver
  // AuthService.syncDisplayNameFromFirestore. Se dispara desde "editar
  // perfil" al confirmar el nombre; solo toca eventos del propio uid.
  Future<int> backfillMissingDisplayNames(String uid, String correctName) async {
    if (useMockData) {
      int fixed = 0;
      for (var i = 0; i < _mockEvents.length; i++) {
        final ev = _mockEvents[i];
        if (ev.userId == uid && (ev.displayName == null || ev.displayName == 'Sin Nombre')) {
          _mockEvents[i] = KKEvent(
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
      if (fixed > 0) _eventsStreamController.add(List.from(_mockEvents));
      return fixed;
    }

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

  // --- GESTIÓN DE LISTA BLANCA (WHITELIST) ---
  
  // Obtener flujo de la lista blanca de correos autorizados
  Stream<List<Map<String, dynamic>>> getAuthorizedEmails() {
    if (useMockData) {
      Future.microtask(() => _authorizedEmailsStreamController.add(List.from(_mockAuthorizedEmails)));
      return _authorizedEmailsStreamController.stream;
    }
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

  // Autorizar un nuevo email en la lista blanca
  Future<void> authorizeEmail(String email, String role) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) throw Exception("El correo electrónico no puede estar vacío.");

    if (useMockData) {
      // Verificar si ya existe
      if (_mockAuthorizedEmails.any((e) => e['email'] == cleanEmail)) {
        throw Exception("Este correo ya está en la lista blanca.");
      }
      _mockAuthorizedEmails.add({
        'email': cleanEmail,
        'role': role,
        'registered': false,
        'addedAt': DateTime.now(),
      });
      _authorizedEmailsStreamController.add(List.from(_mockAuthorizedEmails));
      return;
    }

    final docRef = _db.collection('authorized_emails').doc(cleanEmail);
    final doc = await docRef.get();
    if (doc.exists) {
      throw Exception("Este correo ya está en la lista blanca.");
    }

    await docRef.set({
      'role': role,
      'registered': false,
      'addedAt': FieldValue.serverTimestamp(),
    });
  }

  // Revocar acceso a un email de la lista blanca (eliminarlo)
  Future<void> revokeEmail(String email) async {
    final cleanEmail = email.trim().toLowerCase();

    if (useMockData) {
      _mockAuthorizedEmails.removeWhere((e) => e['email'] == cleanEmail);
      _authorizedEmailsStreamController.add(List.from(_mockAuthorizedEmails));
      return;
    }

    await _db.collection('authorized_emails').doc(cleanEmail).delete();
  }

  /// Migración de la Fase 4 (solo admin): pasa el email y el token FCM de
  /// todos a su doc privado y redondea a ~1 km las coordenadas antiguas.
  /// Devuelve cuántos usuarios, eventos y mensajes cambió, y los fallos.
  Future<Map<String, int>> migratePrivacy() async {
    if (useMockData) {
      // En el mock ya se guardan redondeadas y no hay doc público con email
      return {'users': 0, 'events': 0, 'chat': 0, 'failed': 0};
    }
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
}
