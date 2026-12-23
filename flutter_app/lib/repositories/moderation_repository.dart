import '../models/chat_message.dart';
import '../models/content_report.dart';

/// Dominio Moderación: los usuarios que cada uno bloquea y las denuncias de
/// mensajes y usuarios, que revisa el admin. Lo exige Google Play a las apps
/// con contenido de los usuarios.
///
/// Hay dos implementaciones: `FirestoreModerationRepository` y, para Windows y
/// los tests, `MockModerationRepository`. `DatabaseService` hace de fachada y
/// elige una u otra según `useMockData`.
abstract class ModerationRepository {
  /// Los usuarios que ha bloqueado [userId] (uid → nombre), en tiempo real.
  Stream<Map<String, String>> getBlockedUsers(String userId);

  Future<void> blockUser(String userId, String blockedUid, String blockedName);

  Future<void> unblockUser(String userId, String blockedUid);

  /// Envía la denuncia al admin. Repetirla sustituye a la anterior.
  Future<void> sendReport(ContentReport report);

  /// Las denuncias sin revisar, de la más reciente a la más antigua (solo
  /// admin).
  Stream<List<ContentReport>> getReports();

  /// Quita una denuncia ya revisada (solo admin).
  Future<void> dismissReport(String reportId);
}

/// Si [message] es de un usuario bloqueado. Los avisos del sistema (retos,
/// empujones, logros) cuentan como de quien los provocó.
bool isFromBlockedUser(ChatMessage message, Map<String, String> blocked) =>
    blocked.containsKey(message.userId) || blocked.containsKey(message.senderUid);
