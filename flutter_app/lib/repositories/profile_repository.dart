/// Dominio Perfil (ARQ-1): lo del doc del usuario que no es de otro dominio
/// (el título equipado, las preferencias de notificación y los tokens FCM).
///
/// Hay dos implementaciones: `FirestoreProfileRepository` y, para Windows y
/// los tests, `MockProfileRepository`. `DatabaseService` hace de fachada y
/// elige una u otra según `useMockData`.
abstract class ProfileRepository {
  /// El doc del usuario (vacío si no existe). En el modo simulado solo trae
  /// `equippedTitle` y `achievements`.
  Future<Map<String, dynamic>> getUserData(String userId);

  /// Equipa [title] o, con null, lo quita. El ranking también lo muestra.
  Future<void> updateUserTitle(String userId, String? title);

  /// Añade el token FCM del dispositivo a los del usuario. [replaces] es el
  /// token anterior de este mismo dispositivo (renovación).
  Future<void> saveFcmToken(String userId, String token, {String? replaces});

  /// Quita el token de este dispositivo (al cerrar sesión).
  Future<void> clearFcmToken(String userId, String token);

  /// Las preferencias de notificación, con [defaultNotificationPrefs] en las
  /// que falten.
  Future<Map<String, bool>> getNotificationPrefs(String userId);

  Future<void> updateNotificationPrefs(String userId, Map<String, bool> prefs);

  /// Si [userId] ha aceptado la versión actual de los términos
  /// ([termsVersion]), en este dispositivo o en otro.
  Future<bool> hasAcceptedTerms(String userId);

  Future<void> acceptTerms(String userId);
}

/// Versión de los términos y de la política de privacidad (`legal_texts.dart`).
/// Súbela cuando cambien de forma relevante: la app volverá a pedir que se
/// acepten.
const int termsVersion = 1;

/// Preferencias por defecto: eventos activados (aviso base), duelos
/// activados, chat desactivado (opt-in desde el menú de Perfil). Las Cloud
/// Functions usan exactamente estos mismos defaults al decidir a quién enviar.
const Map<String, bool> defaultNotificationPrefs = {
  'events': true,
  'duels': true,
  'chat': false,
};
