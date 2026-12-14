import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/chat_message.dart';
import 'package:kkpenco/repositories/mock_chat_repository.dart';
import 'package:kkpenco/repositories/mock_economy_repository.dart';
import 'package:kkpenco/services/auth_service.dart';

/// Fase 7.3 (ARQ-1): el chat vive en ChatRepository. Aquí se prueba la
/// implementación simulada, que es la que usan Windows y el resto de tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const yo = 'charlatan_uid';
  String? sesion;
  late MockEconomyRepository economia;
  late MockChatRepository chat;

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    sesion = yo;
    economia = MockEconomyRepository(onKcoinsChanged: (uid, kcoins) {});
    chat = MockChatRepository(economy: economia, currentUserId: () => sesion);
  });

  ChatMessage mensaje(String contenido, {String type = 'text'}) => ChatMessage(
        id: '',
        userId: yo,
        displayName: 'Charlatán',
        content: contenido,
        timestamp: DateTime.now(),
        type: type,
      );

  Future<int> saldo() async =>
      (await economia.getUserZenProfile(yo))['kcoins'] as int;

  Future<List<String>> logros() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('unlocked_achievements_$yo') ?? const [];
  }

  test('empieza con los 3 mensajes de ejemplo y respeta el límite', () async {
    expect((await chat.getChatMessages().first).map((m) => m.id), ['c1', 'c2', 'c3']);
    // Como la query real: los últimos N, en orden cronológico
    expect((await chat.getChatMessages(limit: 2).first).map((m) => m.id), ['c2', 'c3']);
  });

  test('enviar añade el mensaje con id propio y lo guarda para la próxima sesión', () async {
    await chat.sendChatMessage(mensaje('Hola, grupo'));
    final mensajes = await chat.getChatMessages().first;
    expect(mensajes.last.content, 'Hola, grupo');
    expect(mensajes.last.id, startsWith('msg_'));

    await Future<void>.delayed(Duration.zero); // el guardado no se espera
    final otraSesion = MockChatRepository(economy: economia, currentUserId: () => yo);
    await otraSesion.load();
    expect((await otraSesion.getChatMessages().first).last.content, 'Hola, grupo');
  });

  test('borrar exige sesión', () async {
    sesion = null;
    await expectLater(chat.deleteChatMessage('c1'), throwsException);

    sesion = yo;
    await chat.deleteChatMessage('c1');
    expect((await chat.getChatMessages().first).map((m) => m.id), ['c2', 'c3']);
  });

  test('reaccionar pone y quita, y solo poner da K\$', () async {
    await chat.reactToMessage('c2', '😂', yo);
    var c2 = (await chat.getChatMessages().first).firstWhere((m) => m.id == 'c2');
    expect(c2.reactions['😂'], [yo]);
    expect(await saldo(), 52);

    await chat.reactToMessage('c2', '😂', yo);
    c2 = (await chat.getChatMessages().first).firstWhere((m) => m.id == 'c2');
    // Sin reacciones de ese emoji desaparece la clave (no queda un «😂 0»)
    expect(c2.reactions.containsKey('😂'), isFalse);
    expect(await saldo(), 52);
  });

  test('10 reacciones desbloquean critic', () async {
    final pares = [
      for (final id in ['c1', 'c2', 'c3'])
        for (final emoji in ['👍', '🔥', '😂', '❤️']) (id, emoji),
    ];
    for (final (id, emoji) in pares.take(9)) {
      await chat.reactToMessage(id, emoji, yo);
    }
    expect(await logros(), isNot(contains('critic')));
    await chat.reactToMessage(pares[9].$1, pares[9].$2, yo);
    expect(await logros(), contains('critic'));
  });

  test('compartir una KK da K\$ y el logro socializer', () async {
    await chat.sendChatMessage(mensaje('Mira mi KK', type: 'share_poop'));
    expect(await saldo(), 60);
    expect(await logros(), contains('socializer'));
  });

  test('la quinta foto da toilet_photo; los K\$ de fotos, solo 3 al día', () async {
    for (var i = 0; i < 4; i++) {
      await chat.sendChatMessage(mensaje('foto $i', type: 'image'));
    }
    expect(await logros(), isNot(contains('toilet_photo')));
    await chat.sendChatMessage(mensaje('foto 4', type: 'image'));
    expect(await logros(), contains('toilet_photo'));
    expect(await saldo(), 50 + 3 * 15);
  });

  test('quién está escribiendo', () async {
    final vistos = <Map<String, String>>[];
    final sub = chat.getTypingUsers().listen(vistos.add);
    await Future<void>.delayed(Duration.zero);

    await chat.setTypingStatus(yo, 'Charlatán', true);
    await chat.setTypingStatus(yo, 'Charlatán', false);
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(vistos, [
      <String, String>{},
      {yo: 'Charlatán'},
      <String, String>{},
    ]);
  });
}
