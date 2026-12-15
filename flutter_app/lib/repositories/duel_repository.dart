import '../models/chat_message.dart';
import '../models/event.dart';

/// Dominio Duelos (ARQ-1): los duelos 1v1 de 7 días y los empujones de racha.
///
/// Hay dos implementaciones: `FirestoreDuelRepository` y, para Windows y los
/// tests, `MockDuelRepository`. `DatabaseService` hace de fachada y elige una
/// u otra según `useMockData`. Cada implementación recibe la economía (logros
/// 'duelist', 'duel_master' y 'nudge_master') y el chat (mensajes de sistema)
/// de su mismo modo.
///
/// Un duelo es un mapa con `id`, `challengerId`/`challengerName`,
/// `challengedId`/`challengedName`, `participants`, `status` ('pending',
/// 'active' o 'finished'), `challengerCount`/`challengedCount` y las fechas
/// `startDate`, `endDate` y `finishedAt` (como `DateTime`).
abstract class DuelRepository {
  /// Duelos de [userId] en tiempo real: pendientes, activos y los terminados
  /// durante [finishedDuelVisibleHours] (ver [isDuelVisible]).
  Stream<List<Map<String, dynamic>>> getActiveDuels(String userId);

  /// La sesión actual reta a [targetUid] y lo anuncia en el chat. Sin sesión
  /// no hace nada.
  Future<void> sendDuelChallenge(String targetUid, String targetUsername);

  /// Activa el duelo [duelId]: los 7 días empiezan a contar ahora.
  Future<void> acceptDuelChallenge(String duelId);

  /// Empujón para que [targetUsername] no pierda su racha de [streak] días.
  /// El décimo empujón de la sesión actual desbloquea 'nudge_master'.
  Future<void> sendNudge(String targetUid, String targetUsername, int streak);

  /// Suma el punto de una KK nueva de [userId] en sus duelos activos y cierra
  /// los que terminen (ver [duelTargetScore]). No lanza. [now] solo lo fijan
  /// los tests.
  Future<void> scoreNewEvent(String userId, {DateTime? now});

  /// BUG-4: quita el punto que [event] sumó en los duelos ACTIVOS de su
  /// autor. Si la KK cerró el duelo no se reabre (ya se avisó del resultado).
  /// No lanza.
  Future<void> revertEventPoint(KKEvent event);
}

/// Lo que dura un duelo desde que se acepta.
const Duration duelDuration = Duration(days: 7);

/// Regla de fin de duelo, IDÉNTICA en mock y Firebase: gana el primero en
/// llegar a 5 puntos o, si nadie llega, el que vaya por delante al vencer
/// endDate (antes mock terminaba a 5 y Firebase solo por fecha, y en
/// producción un 5-0 seguía "en curso" durante días).
const int duelTargetScore = 5;

/// Un duelo terminado se sigue mostrando (como resultado) durante estas horas
/// y después desaparece del banner.
const int finishedDuelVisibleHours = 48;

/// ¿Debe aparecer el duelo en el banner? Pendientes y activos siempre; los
/// terminados solo como tarjeta de resultado durante un tiempo limitado (los
/// duelos 'finished' sin finishedAt son históricos y se ocultan).
bool isDuelVisible(Map<String, dynamic> duel) {
  if (duel['status'] != 'finished') return true;
  final finishedAt = duel['finishedAt'];
  return finishedAt is DateTime &&
      DateTime.now().difference(finishedAt).inHours < finishedDuelVisibleHours;
}

/// ¿Sumó un evento de [eventTime] punto en un duelo activo entre [start] y [end]?
bool duelCountedEvent(DateTime? start, DateTime? end, DateTime eventTime) =>
    (start == null || !eventTime.isBefore(start)) &&
    (end == null || eventTime.isBefore(end));

/// Ganador de [duel] con el marcador final: id null y nombre 'Empate' si
/// empatan.
({String? id, String name}) duelWinner(
    Map<String, dynamic> duel, int challengerCount, int challengedCount) {
  if (challengerCount > challengedCount) {
    return (id: duel['challengerId'] as String, name: duel['challengerName'] as String);
  }
  if (challengedCount > challengerCount) {
    return (id: duel['challengedId'] as String, name: duel['challengedName'] as String);
  }
  return (id: null, name: 'Empate');
}

/// Mensajes de sistema que los duelos publican en el chat COS (los mismos
/// en las dos implementaciones).
abstract final class DuelMessages {
  static ChatMessage challenge(String challengerName, String targetUsername) => _system(
        'Desafío ⚔️',
        '¡$challengerName ha desafiado a $targetUsername a un duelo de cacas de 7 días! 💩🔥',
      );

  static ChatMessage started(Map<String, dynamic> duel) => _system(
        'Duelo Activo ⚔️',
        '¡El duelo entre ${duel['challengerName']} y ${duel['challengedName']} ha comenzado! Que gane el más regular. 💩🏁',
      );

  static ChatMessage finished(
          Map<String, dynamic> duel, String winnerName, int challengerCount, int challengedCount) =>
      _system(
        'Duelo Finalizado 🏆',
        'El duelo entre ${duel['challengerName']} y ${duel['challengedName']} ha terminado. ¡El ganador es: $winnerName! con un marcador de $challengerCount a $challengedCount 💩',
      );

  static ChatMessage nudge(String fromName, String targetUsername, int streak) => _system(
        'Empujón ⚡',
        '¡$fromName le ha dado un empujón a $targetUsername para que no pierda su racha de $streak días! 💩🏃‍♂️💨',
      );

  static ChatMessage _system(String title, String content) => ChatMessage(
        id: '',
        userId: 'system',
        displayName: title,
        content: content,
        timestamp: DateTime.now(),
        type: 'system',
      );
}
