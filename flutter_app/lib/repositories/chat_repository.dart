import '../models/chat_message.dart';

/// Dominio Chat (ARQ-1): los mensajes del chat COS, sus reacciones y quién
/// está escribiendo.
///
/// Hay dos implementaciones: `FirestoreChatRepository` y, para Windows y los
/// tests, `MockChatRepository`. `DatabaseService` hace de fachada y elige una
/// u otra según `useMockData`. Las recompensas (K$ y logros) las da el
/// repositorio de economía que recibe cada implementación.
abstract class ChatRepository {
  /// Los últimos [limit] mensajes, en orden cronológico y en tiempo real.
  Stream<List<ChatMessage>> getChatMessages({int limit = 50});

  /// Envía [message]. Compartir una KK y mandar fotos dan K$ (con tope
  /// diario) y cuentan para los logros 'socializer' y 'toilet_photo'.
  Future<void> sendChatMessage(ChatMessage message);

  /// Borra un mensaje. Lanza una `Exception` con el motivo, en español, si no
  /// hay sesión, si el mensaje no existe o si no es tuyo y no eres admin.
  Future<void> deleteChatMessage(String messageId);

  /// Pone o quita la reacción [emoji] de [userId]. Ponerla da K$ (con tope
  /// diario) y cuenta para el logro 'critic'.
  Future<void> reactToMessage(String messageId, String emoji, String userId);

  Future<void> setTypingStatus(String userId, String username, bool isTyping);

  /// Quién está escribiendo ahora mismo (uid → nombre).
  Stream<Map<String, String>> getTypingUsers();
}
