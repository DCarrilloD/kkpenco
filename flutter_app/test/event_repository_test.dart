import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/app_user.dart';
import 'package:kkpenco/models/event.dart';
import 'package:kkpenco/repositories/event_repository.dart';
import 'package:kkpenco/repositories/mock_chat_repository.dart';
import 'package:kkpenco/repositories/mock_duel_repository.dart';
import 'package:kkpenco/repositories/mock_economy_repository.dart';
import 'package:kkpenco/repositories/mock_event_repository.dart';
import 'package:kkpenco/services/auth_service.dart';

/// Fase 7.5 (ARQ-1): los eventos, el ranking y las rachas viven en
/// EventRepository. Aquí se prueba la implementación simulada instanciada a
/// mano; el cableado de la fachada lo cubren event_lifecycle_test,
/// data_integrity_test y group_events_cache_test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const yo = 'registrador_uid';
  String? sesion;
  bool esAdmin = false;
  late MockEconomyRepository economia;
  late MockEventRepository eventos;

  MockEventRepository nuevoRepositorio() {
    final chat = MockChatRepository(economy: economia, currentUserId: () => sesion);
    final duelos = MockDuelRepository(
      economy: economia,
      chat: chat,
      currentUser: () => sesion == null ? null : AppUser(uid: sesion!, displayName: 'Yo'),
    );
    return MockEventRepository(
      economy: economia,
      duels: duelos,
      currentUserId: () => sesion,
      isAdmin: (uid) async => esAdmin,
    );
  }

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    sesion = yo;
    esAdmin = false;
    economia = MockEconomyRepository(onKcoinsChanged: (uid, kcoins) {});
    eventos = nuevoRepositorio();
  });

  KKEvent kk({String userId = yo, DateTime? cuando, double? lat, double? lon}) => KKEvent(
        id: '',
        userId: userId,
        displayName: 'Yo',
        timestamp: cuando ?? DateTime.now(),
        duration: 120,
        consistency: Consistency.normal,
        color: PoopColor.cafe,
        location: LocationTag.casa,
        difficulty: 3,
        estimatedWeight: 200,
        latitude: lat,
        longitude: lon,
      );

  // El mock usa el milisegundo como id: dos altas seguidas podrían repetirlo
  Future<void> idDistinto() => Future<void>.delayed(const Duration(milliseconds: 2));

  Future<int> saldo() async => (await economia.getUserZenProfile(yo))['kcoins'] as int;

  Future<Map<String, dynamic>?> filaRanking(String uid) async {
    final ranking = await eventos.getRanking().first;
    for (final fila in ranking) {
      if (fila['uid'] == uid) return fila;
    }
    return null;
  }

  test('registrar devuelve el evento guardado, con id propio y GPS a ~1 km', () async {
    final guardado = await eventos.addEvent(kk(lat: 40.416775, lon: -3.703790));

    expect(guardado.id, startsWith('mock_'));
    expect(guardado.latitude, KKEvent.roundCoordinate(40.416775));
    expect(guardado.longitude, KKEvent.roundCoordinate(-3.703790));
    expect((await eventos.getUserEvents(yo)).single.id, guardado.id);
  });

  test('registrar da los K\$ de la KK y crea la fila del ranking con su racha', () async {
    final nueva = kk();
    await eventos.addEvent(nueva);

    expect(await saldo(), 50 + nueva.kcoinsReward);
    final fila = await filaRanking(yo);
    expect(fila?['poopCount'], 1);
    expect(fila?['currentStreak'], 1);
    expect((await eventos.getUserStreaks(yo))['currentStreak'], 1);
  });

  test('lo registrado se guarda para la próxima sesión', () async {
    final guardado = await eventos.addEvent(kk());
    await eventos.save();

    final otraSesion = nuevoRepositorio();
    await otraSesion.load();
    expect((await otraSesion.getUserEvents(yo)).single.id, guardado.id);
  });

  test('borrar devuelve los K\$ y deja el ranking como estaba', () async {
    final guardado = await eventos.addEvent(kk());
    await eventos.deleteEvent(guardado);

    expect(await eventos.getUserEvents(yo), isEmpty);
    expect(await saldo(), 50);
    expect((await filaRanking(yo))?['poopCount'], 0);
  });

  test('borrar dos veces avisa de que el registro no está', () async {
    final guardado = await eventos.addEvent(kk());
    await eventos.deleteEvent(guardado);

    await expectLater(
      eventos.deleteEvent(guardado),
      throwsA(predicate((e) => e.toString().contains(eventNotSyncedMessage))),
    );
  });

  test('solo se borran KKs propias de los últimos 5 minutos, salvo el admin', () async {
    Matcher fallaCon(String motivo) =>
        throwsA(predicate((e) => e.toString().contains(motivo)));

    final ajena = await eventos.addEvent(kk(userId: 'otro_uid'));
    await expectLater(eventos.deleteEvent(ajena), fallaCon('No tienes permisos'));

    await idDistinto();
    final antigua = await eventos.addEvent(kk(cuando: DateTime.now().subtract(const Duration(minutes: 6))));
    await expectLater(eventos.deleteEvent(antigua), fallaCon('primeros 5 minutos'));

    esAdmin = true;
    await eventos.deleteEvent(ajena);
    await eventos.deleteEvent(antigua);
    final quedan = (await eventos.getAllEvents()).map((e) => e.id);
    expect(quedan, isNot(contains(ajena.id)));
    expect(quedan, isNot(contains(antigua.id)));
  });

  test('el historial se pagina con el id del último evento como cursor', () async {
    for (var i = 0; i < 5; i++) {
      await idDistinto();
      await eventos.addEvent(kk(cuando: DateTime.now().subtract(Duration(minutes: i))));
    }

    final primera = await eventos.getEventsPaged(yo, limit: 3);
    expect(primera.events, hasLength(3));
    expect(primera.hasMore, isTrue);

    final segunda = await eventos.getEventsPaged(yo, limit: 3, cursor: primera.cursor);
    expect(segunda.events, hasLength(2));
    expect(segunda.hasMore, isFalse);
    expect({...primera.events.map((e) => e.id), ...segunda.events.map((e) => e.id)}, hasLength(5));
  });

  test('restaurar sustituye el historial propio con ids nuevos', () async {
    await eventos.addEvent(kk());
    final copia = [
      KKEvent(
        id: 'id_de_otro_doc',
        userId: 'quien_sea',
        timestamp: DateTime(2026, 11, 3, 9),
        duration: 60,
        consistency: Consistency.normal,
        color: PoopColor.cafe,
        location: LocationTag.casa,
        difficulty: 2,
        estimatedWeight: 150,
      ),
      kk(cuando: DateTime(2026, 11, 4, 9)),
    ];

    await eventos.importBackupEvents(yo, 'Yo', copia);

    final mios = await eventos.getUserEvents(yo);
    expect(mios, hasLength(2));
    expect(mios.map((e) => e.id), everyElement(startsWith('mock_')));
    // Sin nombre en la copia: el del perfil
    expect(mios.map((e) => e.displayName), everyElement('Yo'));
    expect((await filaRanking(yo))?['poopCount'], 2);
    expect((await eventos.getMonthlyStats(yo)).single.count, 2);
  });

  test('reparar nombres solo toca los «Sin Nombre» propios', () async {
    await eventos.importBackupEvents(yo, 'Sin Nombre', [kk(cuando: DateTime(2026, 11, 1))]
        .map((e) => KKEvent(
              id: e.id,
              userId: e.userId,
              displayName: 'Sin Nombre',
              timestamp: e.timestamp,
              duration: e.duration,
              consistency: e.consistency,
              color: e.color,
              location: e.location,
              difficulty: e.difficulty,
              estimatedWeight: e.estimatedWeight,
            ))
        .toList());

    expect(await eventos.backfillMissingDisplayNames(yo, 'Nombre Bueno'), 1);
    expect((await eventos.getUserEvents(yo)).single.displayName, 'Nombre Bueno');
    expect(await eventos.backfillMissingDisplayNames(yo, 'Nombre Bueno'), 0);
  });

  test('el ranking refleja K\$, título y el borrado de una cuenta', () async {
    eventos.setRankingKcoins('user_2', 321);
    eventos.setRankingTitle('user_2', 'Rey del Trono');
    final carlos = await filaRanking('user_2');
    expect(carlos?['kcoins'], 321);
    expect(carlos?['equippedTitle'], 'Rey del Trono');

    eventos.removeUser('user_2');
    expect(await filaRanking('user_2'), isNull);
  });

  group('helpers compartidos', () {
    test('refundFor: solo dentro de la ventana de 5 minutos', () {
      final reciente = kk();
      expect(refundFor(reciente), reciente.kcoinsReward);
      expect(refundFor(kk(cuando: DateTime.now().subtract(const Duration(minutes: 6)))), 0);
    });

    test('maxStreakAfterDelete conserva un máximo que el historial no explica', () {
      final dia = DateTime(2026, 12, 1, 9);
      final tres = [for (var i = 0; i < 3; i++) kk(cuando: dia.add(Duration(days: i)))];
      expect(maxStreakAfterDelete(3, tres, tres.take(2).toList()), 2);
      expect(maxStreakAfterDelete(10, tres, tres.take(2).toList()), 10);
    });
  });
}
