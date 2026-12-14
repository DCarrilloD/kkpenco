import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
