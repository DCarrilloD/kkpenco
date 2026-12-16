import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/achievement.dart';
import 'package:kkpenco/models/chat_message.dart';
import 'package:kkpenco/repositories/economy_repository.dart';
import 'package:kkpenco/repositories/mock_economy_repository.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';

/// Fase 7.2 (ARQ-1): la economía (K$, tienda y logros) vive en
/// EconomyRepository. Aquí se prueba la implementación simulada, que es la
/// que usan Windows y el resto de tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = 'economista_uid';
  late List<(String, int)> saldosAvisados;
  late MockEconomyRepository repo;

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    saldosAvisados = [];
    repo = MockEconomyRepository(
      onKcoinsChanged: (userId, kcoins) => saldosAvisados.add((userId, kcoins)),
    );
  });

  Future<int> saldo() async =>
      (await repo.getUserZenProfile(uid))['kcoins'] as int;

  Future<List<String>> logros() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('unlocked_achievements_$uid') ?? const [];
  }

  group('K\$', () {
    test('un usuario nuevo empieza con 50 y addKcoins suma y avisa al ranking', () async {
      expect(await saldo(), 50);
      await repo.addKcoins(uid, 30);
      expect(await saldo(), 80);
      expect(saldosAvisados, [(uid, 80)]);
    });

    test('el saldo no baja de 0', () async {
      await repo.addKcoins(uid, -200);
      expect(await saldo(), 0);
    });

    test('llegar a 500 desbloquea caca_capitalist', () async {
      await repo.addKcoins(uid, 400);
      expect(await logros(), isNot(contains('caca_capitalist')));
      await repo.addKcoins(uid, 50);
      expect(await logros(), contains('caca_capitalist'));
    });
  });

  group('tienda', () {
    test('sin saldo no se compra la skin y el saldo no cambia', () async {
      expect(await repo.buySkin(uid, '👑', 150), isFalse);
      expect(await saldo(), 50);
      expect((await repo.getUserZenProfile(uid))['unlockedSkins'], ['💩']);
    });

    test('comprar una skin cobra, no se puede repetir y con 3 llega fashion_poop', () async {
      await repo.addKcoins(uid, 200); // 250

      expect(await repo.buySkin(uid, '😎', 100), isTrue);
      expect(await saldo(), 150);
      expect(await repo.buySkin(uid, '😎', 100), isFalse);
      expect(await saldo(), 150);
      expect(await logros(), isNot(contains('fashion_poop')));

      expect(await repo.buySkin(uid, '🔥', 120), isTrue); // 💩 + 😎 + 🔥
      expect(await saldo(), 30);
      expect(await logros(), contains('fashion_poop'));
    });

    test('equipar una skin se refleja en el perfil', () async {
      await repo.equipSkin(uid, '🤖');
      expect((await repo.getUserZenProfile(uid))['equippedSkin'], '🤖');
    });

    test('power-up de un uso: se compra, se ve activo y se consume', () async {
      expect(await repo.buyPowerup(uid, 'shield', 30), isTrue);
      expect(await saldo(), 20);
      expect(saldosAvisados.last, (uid, 20));
      var powerups = (await repo.getUserZenProfile(uid))['activePowerups'] as Map;
      expect(powerups['shield'], isTrue);

      await repo.consumePowerup(uid, 'shield');
      powerups = (await repo.getUserZenProfile(uid))['activePowerups'] as Map;
      expect(powerups['shield'], isFalse);
    });

    test('la mejora pasiva se guarda aparte y sin saldo no se compra', () async {
      expect(await repo.buyPowerup(uid, 'magnet', 150, isPassive: true), isFalse);
      await repo.addKcoins(uid, 100); // 150
      expect(await repo.buyPowerup(uid, 'magnet', 150, isPassive: true), isTrue);

      final powerups = (await repo.getUserZenProfile(uid))['activePowerups'] as Map;
      expect(powerups['passive_magnet'], isTrue);
      expect(powerups['magnet'], isFalse);
      expect(await saldo(), 0);
    });
  });

  group('tope diario del chat', () {
    final hoy = DateTime(2026, 12, 14, 10);
    final manana = DateTime(2026, 12, 15, 0, 5);

    test('nextChatRewards cuenta por día y corta en el tope', () {
      var guardado = nextChatRewards(null, ChatReward.share, hoy);
      expect(guardado, {'day': '2026-12-14', 'reaction': 0, 'share': 1, 'photo': 0});

      for (var i = 1; i < ChatReward.share.dailyLimit; i++) {
        guardado = nextChatRewards(guardado, ChatReward.share, hoy);
      }
      expect(guardado!['share'], 3);
      expect(nextChatRewards(guardado, ChatReward.share, hoy), isNull);
      // Las otras recompensas tienen su propio tope
      expect(nextChatRewards(guardado, ChatReward.photo, hoy)!['photo'], 1);
      // Al día siguiente vuelve a empezar, también para las demás
      expect(nextChatRewards(guardado, ChatReward.share, manana),
          {'day': '2026-12-15', 'reaction': 0, 'share': 1, 'photo': 0});
      // Un valor raro guardado no rompe nada
      expect(nextChatRewards('basura', ChatReward.photo, hoy)!['photo'], 1);
    });

    test('solo las 10 primeras reacciones del día dan K\$', () async {
      var cobradas = 0;
      for (var i = 0; i < 15; i++) {
        if (await repo.grantChatReward(uid, ChatReward.reaction, now: hoy)) cobradas++;
      }
      expect(cobradas, 10);
      expect(await saldo(), 50 + 10 * 2);

      expect(await repo.grantChatReward(uid, ChatReward.reaction, now: manana), isTrue);
      expect(await saldo(), 72);
    });

    test('en el chat, quitar y poner una reacción ya no da K\$ sin fin', () async {
      final db = DatabaseService();
      const yo = 'reaccionador_uid';
      // 20 veces poner + quitar el mismo emoji en el mismo mensaje
      for (var i = 0; i < 40; i++) {
        await db.reactToMessage('c1', '👍', yo);
      }
      expect((await db.getUserZenProfile(yo))['kcoins'], 50 + 10 * 2);
    });

    test('compartir KKs da K\$ solo 3 veces al día', () async {
      final db = DatabaseService();
      const yo = 'compartidor_uid';
      for (var i = 0; i < 5; i++) {
        await db.sendChatMessage(ChatMessage(
          id: '',
          userId: yo,
          displayName: 'Compartidor',
          content: 'Mira mi KK',
          timestamp: DateTime.now(),
          type: 'share_poop',
        ));
      }
      expect((await db.getUserZenProfile(yo))['kcoins'], 50 + 3 * 10);
    });
  });

  test('el título de rachas da +25 % sobre el total de la partida, no por moneda', () {
    // Diez cacas normales de +1: antes cada una se redondeaba a +2 (20 K$)
    expect(Achievement.kcoinsWithBuff(10, AchievementCategory.streaks), 13);
    expect(Achievement.kcoinsWithBuff(100, AchievementCategory.streaks), 125);
    expect(Achievement.kcoinsWithBuff(100, AchievementCategory.social), 100);
    expect(Achievement.kcoinsWithBuff(100, null), 100);
  });

  test('cada minijuego da su logro al pasar su umbral, y solo entonces', () {
    // Límites exactos: "más de" 50 y 100; "llegar a" 25 y 1000 m
    expect(Achievement.gameAchievementFor('caca_catch', 50), isNull);
    expect(Achievement.gameAchievementFor('caca_catch', 51), 'high_scorer');
    expect(Achievement.gameAchievementFor('flappy_poop', 24), isNull);
    expect(Achievement.gameAchievementFor('flappy_poop', 25), 'flappy_expert');
    expect(Achievement.gameAchievementFor('toilet_jump', 999), isNull);
    expect(Achievement.gameAchievementFor('toilet_jump', 1000), 'jump_master');
    expect(Achievement.gameAchievementFor('poop_invaders', 100), isNull);
    expect(Achievement.gameAchievementFor('poop_invaders', 101), 'invaders_expert');
    expect(Achievement.gameAchievementFor('otro_juego', 99999), isNull);
    // Todos los ids existen en la lista de logros, en la categoría de juegos
    for (final id in ['high_scorer', 'flappy_expert', 'jump_master', 'invaders_expert']) {
      expect(Achievement.list.singleWhere((a) => a.id == id).category, AchievementCategory.games);
    }
  });

  test('unlockAchievement no duplica y conserva first_poop por defecto', () async {
    await repo.unlockAchievement(uid, 'critic');
    await repo.unlockAchievement(uid, 'critic');
    expect(await logros(), ['first_poop', 'critic']);
  });

  test('DatabaseService delega en la economía simulada', () async {
    final db = DatabaseService();
    await db.addKcoins(uid, 100);
    expect(await db.buyPowerupTransaction(uid, 'life', 60), isTrue);
    final perfil = await db.getUserZenProfile(uid);
    expect(perfil['kcoins'], 90);
    expect((perfil['activePowerups'] as Map)['life'], isTrue);
  });
}
