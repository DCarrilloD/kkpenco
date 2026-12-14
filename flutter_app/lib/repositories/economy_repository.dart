/// Dominio Economía (ARQ-1): los Kakadólares (K$), la tienda del Modo Juanito
/// (skins y power-ups) y los logros desbloqueados.
///
/// Hay dos implementaciones: `FirestoreEconomyRepository` y, para Windows y
/// los tests, `MockEconomyRepository`. `DatabaseService` hace de fachada y
/// elige una u otra según `useMockData`.
///
/// Ningún método lanza: los errores se registran con `debugPrint` y se
/// devuelve un valor neutro (perfil por defecto, `false` o nada).
abstract class EconomyRepository {
  /// Perfil de la tienda: `kcoins`, `equippedSkin`, `unlockedSkins`,
  /// `equippedTitle` y `activePowerups`.
  Future<Map<String, dynamic>> getUserZenProfile(String userId);

  /// Suma [amount] K$ (o resta, si es negativo). Al llegar a 500 K$
  /// desbloquea 'caca_capitalist'.
  Future<void> addKcoins(String userId, int amount);

  /// Compra [skin] por [cost] K$ si hay saldo y aún no la tiene. Con la
  /// tercera skin desbloquea 'fashion_poop'.
  Future<bool> buySkin(String userId, String skin, int cost);

  /// Compra un power-up de un solo uso o, con [isPassive], una mejora
  /// permanente. Devuelve `false` si no hay saldo.
  Future<bool> buyPowerup(String userId, String powerupId, int cost,
      {bool isPassive = false});

  /// Gasta un power-up de un solo uso (shield/spring/magnet/life) al empezar
  /// una partida que lo aprovecha. Los pasivos no se consumen nunca.
  Future<void> consumePowerup(String userId, String powerupId);

  Future<void> equipSkin(String userId, String skin);

  /// Añade [achievementId] a los logros del usuario si aún no lo tiene.
  Future<void> unlockAchievement(String userId, String achievementId);
}
