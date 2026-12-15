import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/app_user.dart';
import 'package:kkpenco/models/chat_message.dart';
import 'package:kkpenco/models/event.dart';
import 'package:kkpenco/repositories/duel_repository.dart';
import 'package:kkpenco/repositories/mock_chat_repository.dart';
import 'package:kkpenco/repositories/mock_duel_repository.dart';
import 'package:kkpenco/repositories/mock_economy_repository.dart';
import 'package:kkpenco/services/auth_service.dart';

/// Fase 7.4 (ARQ-1): los duelos viven en DuelRepository. Aquí se prueba la
/// implementación simulada, que es la que usan Windows y el resto de tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const yo = 'retador_uid';
  const rival = 'rival_uid';
  AppUser? sesion;
  late MockChatRepository chat;
  late MockDuelRepository duelos;

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    sesion = AppUser(uid: yo, displayName: 'Retador');
    final economia = MockEconomyRepository(onKcoinsChanged: (uid, kcoins) {});
    chat = MockChatRepository(economy: economia, currentUserId: () => sesion?.uid);
    duelos = MockDuelRepository(economy: economia, chat: chat, currentUser: () => sesion);
  });

  Future<List<Map<String, dynamic>>> visibles() => duelos.getActiveDuels(yo).first;

  Future<ChatMessage> ultimoMensaje() async => (await chat.getChatMessages().first).last;

  Future<List<String>> logros(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('unlocked_achievements_$uid') ?? const [];
  }

  /// Reta a Rival, que acepta. Devuelve el duelo ya activo.
  Future<Map<String, dynamic>> retarYAceptar() async {
    await duelos.sendDuelChallenge(rival, 'Rival');
    final duelo = (await visibles()).single;
    await duelos.acceptDuelChallenge(duelo['id'] as String);
    return (await visibles()).single;
  }

  KKEvent kk(DateTime cuando) => KKEvent(
        id: 'kk',
        userId: yo,
        displayName: 'Retador',
        timestamp: cuando,
        duration: 60,
        consistency: Consistency.normal,
        color: PoopColor.cafe,
        location: LocationTag.casa,
        difficulty: 3,
        estimatedWeight: 150,
      );

  test('retar crea un duelo pendiente y lo anuncia en el chat', () async {
    await duelos.sendDuelChallenge(rival, 'Rival');

    final duelo = (await visibles()).single;
    expect(duelo['status'], 'pending');
    expect(duelo['participants'], [yo, rival]);
    expect([duelo['challengerCount'], duelo['challengedCount']], [0, 0]);

    final aviso = await ultimoMensaje();
    expect(aviso.type, 'system');
    expect(aviso.displayName, 'Desafío ⚔️');
    expect(aviso.content, contains('Retador ha desafiado a Rival'));
  });

  test('sin sesión no se reta ni se empuja', () async {
    sesion = null;
    final mensajesAntes = (await chat.getChatMessages().first).length;

    await duelos.sendDuelChallenge(rival, 'Rival');
    await duelos.sendNudge(rival, 'Rival', 3);

    expect(await visibles(), isEmpty);
    expect((await chat.getChatMessages().first).length, mensajesAntes);
  });

  test('aceptar activa el duelo durante 7 días y lo anuncia', () async {
    final duelo = await retarYAceptar();

    expect(duelo['status'], 'active');
    final dura = (duelo['endDate'] as DateTime).difference(duelo['startDate'] as DateTime);
    expect(dura.inMinutes, closeTo(duelDuration.inMinutes, 1));
    expect((await ultimoMensaje()).displayName, 'Duelo Activo ⚔️');
  });

  test('los puntos de un duelo pendiente no cuentan', () async {
    await duelos.sendDuelChallenge(rival, 'Rival');
    await duelos.scoreNewEvent(yo);
    expect((await visibles()).single['challengerCount'], 0);
  });

  test('gana el primero en llegar a 5: duelist para él y duelo completado para los dos', () async {
    await retarYAceptar();
    for (var i = 0; i < duelTargetScore - 1; i++) {
      await duelos.scoreNewEvent(yo);
    }
    await duelos.scoreNewEvent(rival);
    expect((await visibles()).single['status'], 'active');

    await duelos.scoreNewEvent(yo);

    final duelo = (await visibles()).single;
    expect(duelo['status'], 'finished');
    expect([duelo['challengerCount'], duelo['challengedCount']], [5, 1]);
    expect(duelo['finishedAt'], isA<DateTime>());
    expect(await logros(yo), contains('duelist'));
    expect(await logros(rival), isNot(contains('duelist')));
    expect(await duelos.completedDuels(yo), 1);
    expect(await duelos.completedDuels(rival), 1);

    final aviso = await ultimoMensaje();
    expect(aviso.displayName, 'Duelo Finalizado 🏆');
    expect(aviso.content, contains('¡El ganador es: Retador! con un marcador de 5 a 1'));

    // Terminado, ya no suma
    await duelos.scoreNewEvent(yo);
    expect((await visibles()).single['challengerCount'], 5);
  });

  test('también puede ganar el retado; un tercero no suma', () async {
    await retarYAceptar();
    await duelos.scoreNewEvent('otro_uid');
    await duelos.scoreNewEvent(rival);
    await duelos.revertEventPoint(KKEvent(
      id: 'kk_rival',
      userId: rival,
      timestamp: DateTime.now(),
      duration: 60,
      consistency: Consistency.normal,
      color: PoopColor.cafe,
      location: LocationTag.casa,
      difficulty: 3,
      estimatedWeight: 150,
    ));
    expect((await visibles()).single['challengedCount'], 0);

    for (var i = 0; i < duelTargetScore; i++) {
      await duelos.scoreNewEvent(rival);
    }

    final duelo = (await visibles()).single;
    expect(duelo['status'], 'finished');
    expect([duelo['challengerCount'], duelo['challengedCount']], [0, 5]);
    expect(await logros(rival), contains('duelist'));
    expect(await logros(yo), isNot(contains('duelist')));
    expect((await ultimoMensaje()).content, contains('¡El ganador es: Rival! con un marcador de 0 a 5'));
  });

  test('al vencer el plazo se cierra sin sumar el punto; si empatan no hay duelist', () async {
    await retarYAceptar();
    await duelos.scoreNewEvent(yo);
    await duelos.scoreNewEvent(rival);

    await duelos.scoreNewEvent(yo, now: DateTime.now().add(const Duration(days: 8)));

    final duelo = (await visibles()).single;
    expect(duelo['status'], 'finished');
    expect([duelo['challengerCount'], duelo['challengedCount']], [1, 1]);
    expect(await logros(yo), isNot(contains('duelist')));
    expect(await logros(rival), isNot(contains('duelist')));
    expect(await duelos.completedDuels(yo), 1);
    expect((await ultimoMensaje()).content, contains('¡El ganador es: Empate!'));
  });

  test('el quinto duelo completado da duel_master', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('duels_completed_$yo', 4);

    await retarYAceptar();
    for (var i = 0; i < duelTargetScore; i++) {
      await duelos.scoreNewEvent(yo);
    }

    expect(await duelos.completedDuels(yo), 5);
    expect(await logros(yo), contains('duel_master'));
    expect(await logros(rival), isNot(contains('duel_master')));
  });

  test('borrar una KK quita su punto solo si cayó dentro del duelo', () async {
    final duelo = await retarYAceptar();
    await duelos.scoreNewEvent(yo);
    await duelos.scoreNewEvent(yo);

    // Anterior al inicio del duelo: no sumó, no se quita
    await duelos.revertEventPoint(
        kk((duelo['startDate'] as DateTime).subtract(const Duration(hours: 1))));
    expect((await visibles()).single['challengerCount'], 2);

    await duelos.revertEventPoint(kk(DateTime.now()));
    expect((await visibles()).single['challengerCount'], 1);
  });

  test('un duelo terminado no se reabre al borrar la KK que lo cerró', () async {
    await retarYAceptar();
    for (var i = 0; i < duelTargetScore; i++) {
      await duelos.scoreNewEvent(yo);
    }

    await duelos.revertEventPoint(kk(DateTime.now()));

    final duelo = (await visibles()).single;
    expect(duelo['status'], 'finished');
    expect(duelo['challengerCount'], 5);
  });

  test('el décimo empujón da nudge_master y cada uno se anuncia', () async {
    for (var i = 0; i < 9; i++) {
      await duelos.sendNudge(rival, 'Rival', 4);
    }
    expect(await logros(yo), isNot(contains('nudge_master')));
    final aviso = await ultimoMensaje();
    expect(aviso.displayName, 'Empujón ⚡');
    expect(aviso.content, contains('a Rival para que no pierda su racha de 4 días'));

    await duelos.sendNudge(rival, 'Rival', 4);
    expect(await logros(yo), contains('nudge_master'));
  });

  group('isDuelVisible', () {
    Map<String, dynamic> terminado(Duration hace) =>
        {'status': 'finished', 'finishedAt': DateTime.now().subtract(hace)};

    test('pendientes y activos siempre; terminados durante 48 h', () {
      expect(isDuelVisible({'status': 'pending'}), isTrue);
      expect(isDuelVisible({'status': 'active'}), isTrue);
      expect(isDuelVisible(terminado(const Duration(hours: 47))), isTrue);
      expect(isDuelVisible(terminado(const Duration(hours: 49))), isFalse);
      // Históricos sin fecha de fin: ocultos
      expect(isDuelVisible({'status': 'finished'}), isFalse);
    });
  });
}
