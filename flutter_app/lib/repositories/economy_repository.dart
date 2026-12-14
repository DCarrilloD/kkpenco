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

  /// Da los K$ de [reward] si hoy aún no se ha llegado a su tope diario.
  /// Devuelve si los ha dado. [now] solo lo fijan los tests.
  Future<bool> grantChatReward(String userId, ChatReward reward, {DateTime? now});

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

/// Recompensas del chat. Dan K$ solo hasta un tope diario (balance de la
/// fase 7.2): antes no tenían límite, y quitar y volver a poner una reacción
/// daba +2 K$ cada vez.
enum ChatReward {
  reaction(kcoins: 2, dailyLimit: 10),
  share(kcoins: 10, dailyLimit: 3),
  photo(kcoins: 15, dailyLimit: 3);

  const ChatReward({required this.kcoins, required this.dailyLimit});

  final int kcoins;
  final int dailyLimit;
}

/// Aplica el tope diario de [reward] a `chatRewards` tal como está guardado
/// ([stored]: `{day: 'YYYY-MM-DD', reaction: n, share: n, photo: n}`).
/// Devuelve el mapa que hay que guardar si se puede cobrar, o null si hoy ya
/// se llegó al tope. El día es el local de [now]; al cambiar, todo vuelve a 0.
Map<String, Object>? nextChatRewards(Object? stored, ChatReward reward, DateTime now) {
  final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  final map = stored is Map ? stored : const <String, Object>{};
  final sameDay = map['day'] == day;
  int used(ChatReward r) => sameDay ? (map[r.name] as num?)?.toInt() ?? 0 : 0;

  if (used(reward) >= reward.dailyLimit) return null;
  return {
    'day': day,
    // Siempre las tres claves: con merge, una clave vieja de otro día
    // sobreviviría si no se escribe
    for (final r in ChatReward.values) r.name: used(r) + (r == reward ? 1 : 0),
  };
}
