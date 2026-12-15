import '../models/achievement_stats.dart';
import '../models/event.dart';
import '../models/monthly_stat.dart';

/// Dominio Eventos (ARQ-1): las KKs (registrar, borrar, historial y copia de
/// seguridad), el ranking, las rachas y las estadísticas mensuales.
///
/// Hay dos implementaciones: `FirestoreEventRepository` y, para Windows y los
/// tests, `MockEventRepository`. `DatabaseService` hace de fachada, elige una
/// u otra según `useMockData` y mantiene la caché de eventos del grupo (las
/// escrituras de aquí la invalidan desde la fachada).
abstract class EventRepository {
  /// Registra [event] y suma su contador, racha, K$, logros, estadística
  /// mensual y punto de duelo. Devuelve el evento PERSISTIDO, con su ID real:
  /// la UI debe insertar ese en su lista local (el que recibe puede traer un
  /// ID temporal que no coincide con el doc, y borrar por ese ID fantasma
  /// fallaba siempre).
  ///
  /// [waitForServerAck]: con la persistencia offline activada, el commit no
  /// resuelve hasta el ack del servidor; la UI usa escritura optimista
  /// (false), pero el widget de escritorio debe esperar o su isolate de
  /// background moriría con la escritura solo en la cola local.
  Future<KKEvent> addEvent(KKEvent event, {bool waitForServerAck = false});

  /// Borra [event] y revierte lo que sumó (BUG-4). Lanza una `Exception` con
  /// el motivo, en español, si no es tuyo y no eres admin, si han pasado los
  /// 5 minutos o si el registro aún no existe (ver [eventNotSyncedMessage]).
  Future<void> deleteEvent(KKEvent event);

  /// Eventos del grupo, los más recientes primero (exportación CSV de admin y
  /// estadísticas). Con [limit] se acotan las lecturas; en las exportaciones
  /// se deja nulo.
  Future<List<KKEvent>> getAllEvents({int? limit});

  /// Eventos de UN usuario (para el backup personal: exportar los del grupo
  /// entero y reasignarlos al restaurar corrompía los datos).
  Future<List<KKEvent>> getUserEvents(String userId);

  /// Totales por mes de UN usuario en orden cronológico. Cubren todo su
  /// historial (la caché del grupo solo tiene los últimos eventos).
  Future<List<MonthlyStat>> getMonthlyStats(String userId);

  /// Historial de [userId] por páginas de [limit]. [cursor] es el que devolvió
  /// la página anterior.
  Future<PagedEventsResult> getEventsPaged(String userId, {int limit = 20, Object? cursor});

  /// Usuarios ordenados por número de KKs, en tiempo real. Cada uno es un
  /// mapa con `uid`, `username`, `poopCount`, `lastPoop`, `currentStreak` (la
  /// que se muestra: 0 si está rota), `maxStreak`, `equippedTitle` y
  /// `photoURL`.
  Stream<List<Map<String, dynamic>>> getRanking();

  /// `currentStreak` (la que se muestra) y `maxStreak` de [userId].
  Future<Map<String, int>> getUserStreaks(String userId);

  /// Restaura el historial PROPIO del usuario desde un backup. El llamador
  /// (perfil) ya descarta los eventos cuyo userId original no sea el propio;
  /// aquí además se generan SIEMPRE IDs nuevos: reutilizar los del JSON podía
  /// chocar con (y sobreescribir) documentos de otros usuarios.
  Future<void> importBackupEvents(String uid, String username, List<KKEvent> events);

  /// Repara registros propios grabados como "Sin Nombre" (o sin nombre) por
  /// el desajuste entre el displayName de Auth y el username de Firestore —
  /// ver AuthService.syncDisplayNameFromFirestore. Se dispara desde "editar
  /// perfil" al confirmar el nombre; solo toca eventos del propio uid.
  /// Devuelve cuántos ha corregido.
  Future<int> backfillMissingDisplayNames(String uid, String correctName);
}

// Estructura para paginación
class PagedEventsResult {
  final List<KKEvent> events;
  final Object? cursor; // DocumentSnapshot o String
  final bool hasMore;

  PagedEventsResult({required this.events, this.cursor, required this.hasMore});
}

/// Aviso al borrar una KK que no está (o aún no está) en la base de datos.
/// Puede ser una KK recién creada cuyo guardado sigue en cola (sin
/// conexión): si se diera por borrada, reaparecería al sincronizar.
const String eventNotSyncedMessage = 'Este registro aún no se ha sincronizado o ya se borró. '
    'Inténtalo de nuevo en unos segundos.';

/// Valida que [currentUserId] pueda borrar [event]: debe ser suyo y de los
/// últimos 5 minutos, salvo que sea admin. Lanza una `Exception` si no.
void ensureCanDeleteEvent(KKEvent event,
    {required String? currentUserId, required bool isAdmin}) {
  if (event.userId != currentUserId && !isAdmin) {
    throw Exception("No tienes permisos para eliminar este registro.");
  }

  if (!isAdmin) {
    final diff = DateTime.now().difference(event.timestamp).inMinutes;
    if (diff >= 5) {
      throw Exception("Solo puedes eliminar registros durante los primeros 5 minutos.");
    }
  }
}

/// K$ que se devuelven al borrar [event]: solo si es reciente (la ventana
/// de 5 minutos en la que el usuario puede borrar). Al borrar el admin
/// registros antiguos no se descuentan: pudieron darse con otra fórmula o
/// venir de una copia restaurada, que no da K$.
int refundFor(KKEvent event) =>
    DateTime.now().difference(event.timestamp) < const Duration(minutes: 5)
        ? event.kcoinsReward
        : 0;

/// Eventos de [userId] en orden cronológico (el que necesita
/// AchievementStats.fold para los contadores anuales).
List<KKEvent> chronologicalEvents(Iterable<KKEvent> events, String userId) =>
    events.where((e) => e.userId == userId).toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

AchievementStats statsOf(List<KKEvent> chronological) {
  final stats = AchievementStats();
  for (final e in chronological) {
    stats.fold(e);
  }
  return stats;
}

/// Logros que se cumplen CON la KK borrada y no sin ella: son los que se
/// retiran. Rachas, duelos y K$ se pasan iguales a las dos evaluaciones,
/// así que solo pueden caer los que dependen de los eventos.
List<String> achievementsLostOnDelete({
  required List<KKEvent> withEvent,
  required List<KKEvent> withoutEvent,
  required int currentStreak,
  required int maxStreak,
  required int duelsCompleted,
  required int kcoins,
}) {
  List<String> satisfied(List<KKEvent> events) => evaluateUnlockedAchievements(
        existing: const [],
        stats: statsOf(events),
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
int maxStreakAfterDelete(int stored, List<KKEvent> withEvent, List<KKEvent> withoutEvent) {
  if (stored > KKEvent.calculateMaxStreak(withEvent)) return stored;
  return KKEvent.calculateMaxStreak(withoutEvent);
}
