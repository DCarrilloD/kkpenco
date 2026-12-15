import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart'; // Para leer useMockData
import '../models/app_user.dart';
import '../models/event.dart';
import '../models/chat_message.dart';
import '../models/monthly_stat.dart';
import '../repositories/chat_repository.dart';
import '../repositories/duel_repository.dart';
import '../repositories/economy_repository.dart';
import '../repositories/event_repository.dart';
import '../repositories/firestore_chat_repository.dart';
import '../repositories/firestore_duel_repository.dart';
import '../repositories/firestore_economy_repository.dart';
import '../repositories/firestore_event_repository.dart';
import '../repositories/mock_chat_repository.dart';
import '../repositories/mock_duel_repository.dart';
import '../repositories/mock_economy_repository.dart';
import '../repositories/mock_event_repository.dart';

/// Fachada de datos: cada dominio vive en su repositorio (lib/repositories/)
/// y aquí se elige, en cada llamada, la implementación de Firestore o la
/// simulada según `useMockData`.
class DatabaseService {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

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

  // Los eventos, el ranking y el chat simulados se guardan entre sesiones
  static Future<void> _loadMockData() async {
    await _mockEvents.load();
    await _mockChat.load();
  }

  // --- EVENTOS, RANKING Y RACHAS: en EventRepository ---

  static final EventRepository _firestoreEvents = FirestoreEventRepository(
    duels: _firestoreDuels,
    currentUserId: _currentUserId,
    isAdmin: (uid) => DatabaseService().isAdminUser(uid),
  );
  static final MockEventRepository _mockEvents = MockEventRepository(
    economy: _mockEconomy,
    duels: _mockDuels,
    currentUserId: _currentUserId,
    isAdmin: (uid) => DatabaseService().isAdminUser(uid),
  );

  /// Se elige en cada llamada: los tests cambian `useMockData` en caliente.
  EventRepository get _events => useMockData ? _mockEvents : _firestoreEvents;

  // Registrar, borrar y restaurar invalidan la caché del grupo al terminar
  // (ver _afterOwnWrite).
  Future<KKEvent> addEvent(KKEvent event, {bool waitForServerAck = false}) =>
      _afterOwnWrite(() => _events.addEvent(event, waitForServerAck: waitForServerAck));

  Future<void> deleteEvent(KKEvent event) => _afterOwnWrite(() => _events.deleteEvent(event));

  Future<void> importBackupEvents(String uid, String username, List<KKEvent> events) =>
      _afterOwnWrite(() => _events.importBackupEvents(uid, username, events));

  Future<List<KKEvent>> getAllEvents({int? limit}) => _events.getAllEvents(limit: limit);

  Future<List<KKEvent>> getUserEvents(String userId) => _events.getUserEvents(userId);

  Future<List<MonthlyStat>> getMonthlyStats(String userId) => _events.getMonthlyStats(userId);

  Future<PagedEventsResult> getEventsPaged(String userId, {int limit = 20, Object? cursor}) =>
      _events.getEventsPaged(userId, limit: limit, cursor: cursor);

  Stream<List<Map<String, dynamic>>> getRanking() => _events.getRanking();

  Future<Map<String, int>> getUserStreaks(String userId) => _events.getUserStreaks(userId);

  Future<int> backfillMissingDisplayNames(String uid, String correctName) =>
      _events.backfillMissingDisplayNames(uid, correctName);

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

  // --- CHAT (COS): en ChatRepository ---

  static final ChatRepository _firestoreChat = FirestoreChatRepository(
    economy: _firestoreEconomy,
    currentUserId: _currentUserId,
    isAdmin: (uid) => DatabaseService().isAdminUser(uid),
  );
  static final MockChatRepository _mockChat =
      MockChatRepository(economy: _mockEconomy, currentUserId: _currentUserId);

  /// Se elige en cada llamada: los tests cambian `useMockData` en caliente.
  ChatRepository get _chat => useMockData ? _mockChat : _firestoreChat;

  static String? _currentUserId() => AuthService().currentUser?.uid;

  Stream<List<ChatMessage>> getChatMessages({int limit = 50}) =>
      _chat.getChatMessages(limit: limit);

  Future<void> sendChatMessage(ChatMessage message) => _chat.sendChatMessage(message);

  Future<void> deleteChatMessage(String messageId) => _chat.deleteChatMessage(messageId);

  Future<void> reactToMessage(String messageId, String emoji, String userId) =>
      _chat.reactToMessage(messageId, emoji, userId);

  Future<void> setTypingStatus(String userId, String username, bool isTyping) =>
      _chat.setTypingStatus(userId, username, isTyping);

  Stream<Map<String, String>> getTypingUsers() => _chat.getTypingUsers();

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
    _mockEvents.setRankingTitle(userId, title);
  }

  // --- ECONOMÍA: K$, tienda del Modo Juanito y logros (EconomyRepository) ---

  static final EconomyRepository _firestoreEconomy = FirestoreEconomyRepository();
  static final EconomyRepository _mockEconomy =
      MockEconomyRepository(onKcoinsChanged: _setMockRankingKcoins);

  /// Se elige en cada llamada: los tests cambian `useMockData` en caliente.
  EconomyRepository get _economy => useMockData ? _mockEconomy : _firestoreEconomy;

  // El ranking simulado también muestra los K$
  static void _setMockRankingKcoins(String userId, int kcoins) =>
      _mockEvents.setRankingKcoins(userId, kcoins);

  Future<Map<String, dynamic>> getUserZenProfile(String userId) =>
      _economy.getUserZenProfile(userId);

  Future<void> addKcoins(String userId, int amount) => _economy.addKcoins(userId, amount);

  Future<bool> buySkin(String userId, String skin, int cost) =>
      _economy.buySkin(userId, skin, cost);

  Future<bool> buyPowerupTransaction(String userId, String powerupId, int cost,
          {bool isPassive = false}) =>
      _economy.buyPowerup(userId, powerupId, cost, isPassive: isPassive);

  Future<void> consumePowerup(String userId, String powerupId) =>
      _economy.consumePowerup(userId, powerupId);

  Future<void> equipSkin(String userId, String skin) => _economy.equipSkin(userId, skin);

  // [username] no se usa (tampoco antes): sale cuando los llamadores pasen a
  // sus repositorios.
  Future<void> unlockAchievement(String userId, String achievementId, String? username) =>
      _economy.unlockAchievement(userId, achievementId);

  // --- DUELOS 1v1 y EMPUJONES: en DuelRepository ---

  static final DuelRepository _firestoreDuels = FirestoreDuelRepository(
    economy: _firestoreEconomy,
    chat: _firestoreChat,
    currentUser: _currentUser,
  );
  static final MockDuelRepository _mockDuels = MockDuelRepository(
    economy: _mockEconomy,
    chat: _mockChat,
    currentUser: _currentUser,
  );

  /// Se elige en cada llamada: los tests cambian `useMockData` en caliente.
  DuelRepository get _duels => useMockData ? _mockDuels : _firestoreDuels;

  static AppUser? _currentUser() => AuthService().currentUser;

  // Duelos del usuario actual (en curso + resultados recientes)
  Stream<List<Map<String, dynamic>>> getActiveDuels(String userId) =>
      _duels.getActiveDuels(userId);

  Future<void> sendDuelChallenge(String targetUid, String targetUsername) =>
      _duels.sendDuelChallenge(targetUid, targetUsername);

  Future<void> acceptDuelChallenge(String duelId) => _duels.acceptDuelChallenge(duelId);

  Future<void> sendNudge(String targetUid, String targetUsername, int streak) =>
      _duels.sendNudge(targetUid, targetUsername, streak);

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

    // 1-2. Eliminar eventos y ranking de mock
    _mockEvents.removeUser(uid);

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
    await prefs.remove('chat_rewards_$uid');
    _mockEvents.save();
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
