import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';
import 'package:kkpenco/models/event.dart';

/// Fase 3 del plan de desarrollo (integridad de datos).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
  });

  KKEvent evento(String uid, String nombre, {DateTime? cuando, double? lat, String? notas, int dificultad = 3, LocationTag lugar = LocationTag.casa}) =>
      KKEvent(
        id: '',
        userId: uid,
        displayName: nombre,
        timestamp: cuando ?? DateTime.now(),
        duration: 300,
        consistency: Consistency.normal,
        color: PoopColor.cafe,
        location: lugar,
        difficulty: dificultad,
        estimatedWeight: 300.0,
        notes: notas,
        latitude: lat,
        longitude: lat,
      );

  group('BUG-6 racha mostrada', () {
    final ahora = DateTime(2026, 12, 10, 12);

    test('con un registro de hoy o de ayer se conserva la racha guardada', () {
      expect(KKEvent.displayStreak(5, DateTime(2026, 12, 10, 1), now: ahora), 5);
      expect(KKEvent.displayStreak(5, DateTime(2026, 12, 9, 0, 5), now: ahora), 5);
    });

    test('si el último registro es de antes de ayer la racha está rota', () {
      expect(KKEvent.displayStreak(5, DateTime(2026, 12, 8, 23, 59), now: ahora), 0);
    });

    test('sin registros no hay racha', () {
      expect(KKEvent.displayStreak(3, null, now: ahora), 0);
    });

    test('funciona al cambiar de mes y de año', () {
      expect(KKEvent.displayStreak(4, DateTime(2026, 12, 31, 22), now: DateTime(2027, 1, 1, 9)), 4);
    });
  });

  group('utilidades de la economía y las rachas', () {
    test('calculateMaxStreak devuelve la tanda de días seguidos más larga', () {
      final dias = [1, 2, 2, 3, 5, 6].map((d) => evento('u', 'U', cuando: DateTime(2026, 11, d, 10))).toList();
      expect(KKEvent.calculateMaxStreak(dias), 3);
      expect(KKEvent.calculateMaxStreak(const []), 0);
    });

    test('kcoinsReward suma los extras de ubicación, dificultad y notas', () {
      expect(evento('u', 'U').kcoinsReward, 15);
      expect(evento('u', 'U', lat: 40.4, dificultad: 4, notas: 'una nota de más de veinte letras').kcoinsReward, 35);
    });
  });

  group('BUG-4 borrar una KK revierte lo que sumó (simulación)', () {
    Future<({String uid, String nombre})> entrar(String email) async {
      await AuthService().signIn(email: email, password: 'x');
      final u = AuthService().currentUser!;
      return (uid: u.uid, nombre: u.displayName);
    }

    Future<int> kcoins(String uid) async =>
        (await SharedPreferences.getInstance()).getInt('zen_kcoins_$uid') ?? 50;

    Future<List<String>> logros(String uid) async =>
        (await SharedPreferences.getInstance()).getStringList('unlocked_achievements_$uid') ?? const [];

    test('devuelve los K\$ y retira los logros y la racha que daba la KK', () async {
      final yo = await entrar('borradora@test.com');
      final db = DatabaseService();
      final antes = await kcoins(yo.uid);

      final kk = await db.addEvent(evento(yo.uid, yo.nombre,
          lat: 40.4, dificultad: 4, notas: 'una nota de más de veinte letras', lugar: LocationTag.naturaleza));
      expect(await kcoins(yo.uid), antes + 35);
      expect(await logros(yo.uid), contains('forest'));
      expect((await db.getUserStreaks(yo.uid))['currentStreak'], 1);

      await db.deleteEvent(kk);

      expect(await kcoins(yo.uid), antes);
      expect(await logros(yo.uid), isNot(contains('forest')));
      expect((await db.getUserStreaks(yo.uid))['currentStreak'], 0);
    });

    test('borrar dos veces la misma KK avisa y no devuelve los K\$ dos veces', () async {
      final yo = await entrar('doble@test.com');
      final db = DatabaseService();
      final antes = await kcoins(yo.uid);

      final kk = await db.addEvent(evento(yo.uid, yo.nombre));
      await db.deleteEvent(kk);
      await expectLater(db.deleteEvent(kk), throwsException);

      expect(await kcoins(yo.uid), antes);
    });

    test('el punto que la KK sumó en un duelo activo se retira', () async {
      final yo = await entrar('duelista@test.com');
      final db = DatabaseService();

      await db.sendDuelChallenge('rival_uid', 'Rival');
      final duelId = (await db.getActiveDuels(yo.uid).first).last['id'];
      await db.acceptDuelChallenge(duelId as String);

      Future<int> puntos() async => (await db.getActiveDuels(yo.uid).first)
          .firstWhere((d) => d['id'] == duelId)['challengerCount'] as int;

      final kk = await db.addEvent(evento(yo.uid, yo.nombre));
      expect(await puntos(), 1);

      await db.deleteEvent(kk);
      expect(await puntos(), 0);
    });
  });
}
