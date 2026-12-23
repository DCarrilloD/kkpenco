/// Dominio Admin (ARQ-1): quién es admin, la lista blanca de correos que
/// pueden registrarse y la migración de privacidad de la fase 4.
///
/// Hay dos implementaciones: `FirestoreAdminRepository` y, para Windows y los
/// tests, `MockAdminRepository`. `DatabaseService` hace de fachada y elige una
/// u otra según `useMockData`.
abstract class AdminRepository {
  /// Si [uid] tiene el rol de admin. Sin uid, o si no se puede leer, false.
  Future<bool> isAdminUser(String? uid);

  /// La lista blanca en tiempo real. Cada entrada es un mapa con `email`,
  /// `role`, `registered` y `addedAt`. En Firestore van primero las altas más
  /// recientes; el mock añade al final y sus dos correos de ejemplo no traen
  /// `addedAt`.
  Stream<List<Map<String, dynamic>>> getAuthorizedEmails();

  /// Autoriza [email] con [role]. Lanza una `Exception` con el motivo, en
  /// español, si está vacío o ya estaba en la lista.
  Future<void> authorizeEmail(String email, String role);

  /// Quita [email] de la lista blanca (no expulsa a una cuenta ya creada).
  Future<void> revokeEmail(String email);

  /// Migración de la Fase 4 (solo admin): pasa el email y el token FCM de
  /// todos a su doc privado y redondea a ~1 km las coordenadas antiguas.
  /// Devuelve cuántos usuarios, eventos y mensajes cambió, y los fallos.
  Future<Map<String, int>> migratePrivacy();

  /// Borra la cuenta que entra con [email] y todos sus datos (solo admin), y
  /// saca el correo de la lista blanca. Lanza una `Exception` con el motivo si
  /// no hay ninguna cuenta con ese correo o si es la propia.
  Future<void> deleteUserAccount(String email);
}

/// El correo tal como se guarda en la lista blanca (el id del doc).
String normalizeWhitelistEmail(String email) => email.trim().toLowerCase();

/// [normalizeWhitelistEmail], pero lanza si queda vacío.
String requireWhitelistEmail(String email) {
  final cleanEmail = normalizeWhitelistEmail(email);
  if (cleanEmail.isEmpty) throw Exception("El correo electrónico no puede estar vacío.");
  return cleanEmail;
}

/// Aviso al autorizar un correo que ya estaba.
const String alreadyWhitelistedMessage = "Este correo ya está en la lista blanca.";
