import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/chat_message.dart';
import 'package:kkpenco/models/content_report.dart';
import 'package:kkpenco/repositories/mock_moderation_repository.dart';
import 'package:kkpenco/repositories/moderation_repository.dart';
import 'package:kkpenco/screens/chat_screen.dart';
import 'package:kkpenco/screens/privacy_screen.dart';
import 'package:kkpenco/screens/ranking_screen.dart';
import 'package:kkpenco/screens/reports_screen.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';

/// Requisitos de Google Play para apps con contenido de los usuarios:
/// denunciar mensajes y usuarios, bloquear y revisar las denuncias.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const yo = 'ana_uid';
  // Mensaje de ejemplo del chat simulado, de Carlos (user_2)
  const mensajeDeCarlos = '¿Quién va ganando hoy?';

  setUp(() async {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    await AuthService().signIn(email: 'ana@kkpenco.com', password: '123456');
  });

  ContentReport denuncia({String motivo = 'Spam o engaño', String? mensaje = 'c1'}) => ContentReport(
        reporterUid: yo,
        reportedUid: 'user_2',
        reportedName: 'Carlos',
        reason: motivo,
        messageId: mensaje,
      );

  group('MockModerationRepository', () {
    late MockModerationRepository moderacion;
    setUp(() => moderacion = MockModerationRepository());

    test('bloquear y desbloquear avisa por el stream y se guarda para cada usuario', () async {
      final vistos = <Map<String, String>>[];
      final sub = moderacion.getBlockedUsers(yo).listen(vistos.add);
      await pumpEventQueue();

      await moderacion.blockUser(yo, 'user_2', 'Carlos');
      await moderacion.blockUser('otra_uid', 'user_3', 'Elena');
      await moderacion.unblockUser(yo, 'user_2');
      await pumpEventQueue();
      await sub.cancel();

      expect(vistos, [
        <String, String>{},
        {'user_2': 'Carlos'},
        <String, String>{},
      ]);
      // Otra instancia (otra sesión) lee lo guardado
      expect(await MockModerationRepository().getBlockedUsers('otra_uid').first, {'user_3': 'Elena'});
    });

    test('repetir una denuncia la sustituye, y se puede retirar', () async {
      await moderacion.sendReport(denuncia());
      await moderacion.sendReport(denuncia(mensaje: null));
      await moderacion.sendReport(denuncia(motivo: 'Acoso o insultos'));

      final pendientes = await moderacion.getReports().first;
      expect(pendientes.map((r) => (r.id, r.reason)), [
        ('ana_uid_c1', 'Acoso o insultos'),
        ('ana_uid_user_user_2', 'Spam o engaño'),
      ]);

      await moderacion.dismissReport('ana_uid_c1');
      expect((await moderacion.getReports().first).map((r) => r.id), ['ana_uid_user_user_2']);
    });
  });

  test('los avisos del sistema cuentan como de quien los provocó', () {
    ChatMessage mensaje(String userId, {String? senderUid}) => ChatMessage(
          id: 'm',
          userId: userId,
          displayName: 'X',
          content: '',
          timestamp: DateTime(2026),
          senderUid: senderUid,
        );
    const bloqueados = {'user_2': 'Carlos'};

    expect(isFromBlockedUser(mensaje('user_2'), bloqueados), isTrue);
    expect(isFromBlockedUser(mensaje('system', senderUid: 'user_2'), bloqueados), isTrue);
    expect(isFromBlockedUser(mensaje('system', senderUid: 'user_3'), bloqueados), isFalse);
    // Los que escribe closeExpiredDuels no llevan senderUid
    expect(isFromBlockedUser(mensaje('system'), bloqueados), isFalse);
  });

  Future<void> abrir(WidgetTester tester, Widget pantalla) async {
    await tester.pumpWidget(MaterialApp(home: pantalla));
    await tester.pumpAndSettle();
  }

  // Los tres puntos del primer mensaje, que es el de Carlos
  Future<void> abrirOpcionesDeCarlos(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Opciones del mensaje').first);
    await tester.pumpAndSettle();
  }

  testWidgets('denunciar un mensaje guarda el motivo y una copia', (tester) async {
    await abrir(tester, const ChatScreen());
    await abrirOpcionesDeCarlos(tester);
    await tester.tap(find.text('Denunciar mensaje'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acoso o insultos'));
    await tester.pumpAndSettle();

    expect(find.text('Denuncia enviada. El administrador la revisará.'), findsOneWidget);
    final report = (await tester.runAsync(() => DatabaseService().getReports().first))!.single;
    expect(report.id, 'ana_uid_c1');
    expect(report.reason, 'Acoso o insultos');
    expect(report.reportedUid, 'user_2');
    expect(report.content, mensajeDeCarlos);

    await tester.runAsync(() => DatabaseService().dismissReport(report.id));
  });

  testWidgets('los mensajes propios no se pueden denunciar', (tester) async {
    // En el chat de ejemplo, el de mock_uid es de David
    await AuthService().signIn(email: 'admin@kkpenco.com', password: '123456');
    await abrir(tester, const ChatScreen());

    await tester.longPress(find.textContaining('yo acabo de registrar una Jurásica'));
    await tester.pumpAndSettle();
    expect(find.text('Eliminar Mensaje'), findsOneWidget);
    expect(find.text('Denunciar mensaje'), findsNothing);
  });

  testWidgets('bloquear desde el chat oculta sus mensajes; desbloquear los devuelve', (tester) async {
    await abrir(tester, const ChatScreen());
    expect(find.text(mensajeDeCarlos), findsOneWidget);

    await abrirOpcionesDeCarlos(tester);
    await tester.tap(find.text('Bloquear a Carlos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquear'));
    await tester.pumpAndSettle();
    expect(find.text(mensajeDeCarlos), findsNothing);
    expect(find.text('¡Yo llevo 2 hoy!'), findsOneWidget);

    await abrir(tester, const PrivacyScreen());
    expect(find.text('Carlos'), findsOneWidget);
    await tester.tap(find.text('Desbloquear'));
    await tester.pumpAndSettle();
    expect(find.text('Carlos'), findsNothing);

    await abrir(tester, const ChatScreen());
    expect(find.text(mensajeDeCarlos), findsOneWidget);
  });

  testWidgets('en el ranking se bloquea tocando el nombre, que deja de verse', (tester) async {
    await abrir(tester, const RankingScreen());
    await tester.tap(find.text('Carlos'));
    await tester.pumpAndSettle();
    expect(find.text('Denunciar usuario'), findsOneWidget);
    await tester.tap(find.text('Bloquear'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquear'));
    await tester.pumpAndSettle();

    expect(find.text('Carlos'), findsNothing);
    expect(find.text('Usuario bloqueado'), findsOneWidget);
  });

  testWidgets('el admin borra el mensaje denunciado o descarta la denuncia', (tester) async {
    final db = DatabaseService();
    await tester.runAsync(() async {
      await db.sendReport(denuncia());
      await db.sendReport(denuncia(mensaje: null));
    });

    await abrir(tester, const ReportsScreen());
    expect(find.text('Mensaje de Carlos'), findsOneWidget);
    expect(find.text('Usuario: Carlos'), findsOneWidget);

    await tester.tap(find.text('Borrar mensaje'));
    await tester.pumpAndSettle();
    expect(find.text('Mensaje de Carlos'), findsNothing);
    final chat = (await tester.runAsync(() => db.getChatMessages().first))!;
    expect(chat.map((m) => m.id), isNot(contains('c1')));

    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('No hay denuncias pendientes.'), findsOneWidget);
  });
}
