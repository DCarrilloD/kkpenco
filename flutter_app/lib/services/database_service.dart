import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart'; // Para leer useMockData
import '../models/app_user.dart';
import '../models/event.dart';
import '../models/chat_message.dart';
import '../models/content_report.dart';
import '../models/monthly_stat.dart';
import '../repositories/admin_repository.dart';
import '../repositories/chat_repository.dart';
import '../repositories/duel_repository.dart';
import '../repositories/economy_repository.dart';
import '../repositories/event_repository.dart';
import '../repositories/firestore_admin_repository.dart';
import '../repositories/firestore_chat_repository.dart';
import '../repositories/firestore_duel_repository.dart';
import '../repositories/firestore_economy_repository.dart';
import '../repositories/firestore_event_repository.dart';
import '../repositories/firestore_moderation_repository.dart';
import '../repositories/firestore_profile_repository.dart';
import '../repositories/mock_admin_repository.dart';
import '../repositories/mock_chat_repository.dart';
import '../repositories/mock_duel_repository.dart';
import '../repositories/mock_economy_repository.dart';
import '../repositories/mock_event_repository.dart';
import '../repositories/mock_moderation_repository.dart';
import '../repositories/mock_profile_repository.dart';
import '../repositories/moderation_repository.dart';
import '../repositories/profile_repository.dart';

/// Fachada de datos: cada dominio vive en su repositorio (lib/repositories/)
/// y aquí se elige, en cada llamada, la implementación de Firestore o la
/// simulada según `useMockData`.
class DatabaseService {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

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

  // --- ADMIN: rol, lista blanca y migración de privacidad (AdminRepository) ---

  static final AdminRepository _firestoreAdmin = FirestoreAdminRepository();
  static final AdminRepository _mockAdmin =
      MockAdminRepository(currentUserEmail: () => AuthService().currentUser?.email);

  /// Se elige en cada llamada: los tests cambian `useMockData` en caliente.
  AdminRepository get _admin => useMockData ? _mockAdmin : _firestoreAdmin;

  Future<bool> isAdminUser(String? uid) => _admin.isAdminUser(uid);

  Stream<List<Map<String, dynamic>>> getAuthorizedEmails() => _admin.getAuthorizedEmails();

  Future<void> authorizeEmail(String email, String role) => _admin.authorizeEmail(email, role);

  Future<void> revokeEmail(String email) => _admin.revokeEmail(email);

  Future<Map<String, int>> migratePrivacy() => _admin.migratePrivacy();

  Future<void> deleteUserAccount(String email) => _admin.deleteUserAccount(email);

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

  // --- MODERACIÓN: bloqueos y denuncias (ModerationRepository) ---

  static final ModerationRepository _firestoreModeration = FirestoreModerationRepository();
  static final ModerationRepository _mockModeration = MockModerationRepository();

  /// Se elige en cada llamada: los tests cambian `useMockData` en caliente.
  ModerationRepository get _moderation => useMockData ? _mockModeration : _firestoreModeration;

  Stream<Map<String, String>> getBlockedUsers(String userId) =>
      _moderation.getBlockedUsers(userId);

  Future<void> blockUser(String userId, String blockedUid, String blockedName) =>
      _moderation.blockUser(userId, blockedUid, blockedName);

  Future<void> unblockUser(String userId, String blockedUid) =>
      _moderation.unblockUser(userId, blockedUid);

  Future<void> sendReport(ContentReport report) => _moderation.sendReport(report);

  Stream<List<ContentReport>> getReports() => _moderation.getReports();

  Future<void> dismissReport(String reportId) => _moderation.dismissReport(reportId);

  // --- PERFIL: título, notificaciones push, tokens FCM y términos (ProfileRepository) ---

  static final ProfileRepository _firestoreProfile = FirestoreProfileRepository();
  static final ProfileRepository _mockProfile = MockProfileRepository(
    onTitleChanged: (uid, title) => _mockEvents.setRankingTitle(uid, title),
  );

  /// Se elige en cada llamada: los tests cambian `useMockData` en caliente.
  ProfileRepository get _profile => useMockData ? _mockProfile : _firestoreProfile;

  static const Map<String, bool> defaultNotifPrefs = defaultNotificationPrefs;

  Future<Map<String, dynamic>> getUserData(String userId) => _profile.getUserData(userId);

  Future<void> updateUserTitle(String userId, String? title) =>
      _profile.updateUserTitle(userId, title);

  Future<void> saveFcmToken(String userId, String token, {String? replaces}) =>
      _profile.saveFcmToken(userId, token, replaces: replaces);

  Future<void> clearFcmToken(String userId, String token) => _profile.clearFcmToken(userId, token);

  Future<Map<String, bool>> getNotificationPrefs(String userId) =>
      _profile.getNotificationPrefs(userId);

  Future<void> updateNotificationPrefs(String userId, Map<String, bool> prefs) =>
      _profile.updateNotificationPrefs(userId, prefs);

  Future<bool> hasAcceptedTerms(String userId) => _profile.hasAcceptedTerms(userId);

  Future<void> acceptTerms(String userId) => _profile.acceptTerms(userId);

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

  // SOLO modo simulación (lo llama AuthService.deleteMyAccountRemote). En
  // producción el borrado completo lo hace la Cloud Function `deleteMyAccount`: el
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
    await prefs.remove('blocked_users_$uid');
    await prefs.remove('terms_version_$uid');
    _mockEvents.save();
  }
}
