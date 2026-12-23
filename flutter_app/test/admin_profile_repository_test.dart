import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/repositories/admin_repository.dart';
import 'package:kkpenco/repositories/mock_admin_repository.dart';
import 'package:kkpenco/repositories/mock_profile_repository.dart';
import 'package:kkpenco/repositories/profile_repository.dart';
import 'package:kkpenco/services/auth_service.dart';

/// Fase 7.6 (ARQ-1): el rol, la lista blanca y el perfil viven en
/// AdminRepository y ProfileRepository. Aquí se prueban las implementaciones
/// simuladas, que son las que usan Windows y el resto de tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('MockAdminRepository', () {
    String? email;
    late MockAdminRepository admin;

    setUp(() {
      email = 'amigo@kkpenco.com';
      admin = MockAdminRepository(currentUserEmail: () => email);
    });

    test('es admin la cuenta de ejemplo o quien tenga «admin» en el email', () async {
      expect(await admin.isAdminUser(null), isFalse);
      expect(await admin.isAdminUser('otro_uid'), isFalse);
      expect(await admin.isAdminUser('mock_uid'), isTrue);

      email = 'jefa.admin@kkpenco.com';
      expect(await admin.isAdminUser('otro_uid'), isTrue);

      email = null;
      expect(await admin.isAdminUser('otro_uid'), isFalse);
    });

    test('borrar una cuenta exige que exista y que no sea la propia', () async {
      email = 'admin@kkpenco.com';
      await admin.deleteUserAccount(' Amigo@KKpenco.com ');
      expect(
        (await admin.getAuthorizedEmails().first).map((e) => e['email']),
        ['admin@kkpenco.com'],
      );

      await expectLater(
        admin.deleteUserAccount('amigo@kkpenco.com'),
        throwsA(predicate((e) => e.toString().contains('No hay ninguna cuenta'))),
      );
      await expectLater(
        admin.deleteUserAccount('admin@kkpenco.com'),
        throwsA(predicate((e) => e.toString().contains('Esa es tu cuenta'))),
      );
    });

    test('autorizar normaliza el correo, avisa del stream y no admite repetidos ni vacíos', () async {
      final emisiones = <List<Map<String, dynamic>>>[];
      final sub = admin.getAuthorizedEmails().listen(emisiones.add);
      await pumpEventQueue();
      expect(emisiones.last.map((e) => e['email']), ['admin@kkpenco.com', 'amigo@kkpenco.com']);

      await admin.authorizeEmail('  Nueva@KKpenco.com ', 'user');
      await pumpEventQueue();
      final nueva = emisiones.last.firstWhere((e) => e['email'] == 'nueva@kkpenco.com');
      expect(nueva['role'], 'user');
      expect(nueva['registered'], isFalse);

      await expectLater(
        admin.authorizeEmail('NUEVA@kkpenco.com', 'admin'),
        throwsA(predicate((e) => e.toString().contains(alreadyWhitelistedMessage))),
      );
      await expectLater(
        admin.authorizeEmail('   ', 'user'),
        throwsA(predicate((e) => e.toString().contains('no puede estar vacío'))),
      );

      await admin.revokeEmail(' NUEVA@kkpenco.com');
      await pumpEventQueue();
      expect(emisiones.last.map((e) => e['email']), isNot(contains('nueva@kkpenco.com')));
      await sub.cancel();
    });

    test('la migración de privacidad no tiene nada que migrar en el mock', () async {
      expect(await admin.migratePrivacy(), {'users': 0, 'events': 0, 'chat': 0, 'failed': 0});
    });
  });

  group('MockProfileRepository', () {
    const uid = 'perfil_uid';
    final titulosRanking = <String, String?>{};
    late MockProfileRepository perfil;

    setUp(() {
      titulosRanking.clear();
      perfil = MockProfileRepository(
        onTitleChanged: (userId, title) => titulosRanking[userId] = title,
      );
    });

    test('sin datos trae first_poop y ningún título', () async {
      final datos = await perfil.getUserData(uid);
      expect(datos['achievements'], ['first_poop']);
      expect(datos['equippedTitle'], isNull);
    });

    test('equipar y quitar el título lo guarda y avisa al ranking', () async {
      await perfil.updateUserTitle(uid, 'Rey del Trono');
      expect((await perfil.getUserData(uid))['equippedTitle'], 'Rey del Trono');
      expect(titulosRanking[uid], 'Rey del Trono');

      await perfil.updateUserTitle(uid, null);
      expect((await perfil.getUserData(uid))['equippedTitle'], isNull);
      expect(titulosRanking.containsKey(uid), isTrue);
      expect(titulosRanking[uid], isNull);
    });

    test('los logros salen de la clave de la economía simulada', () async {
      SharedPreferences.setMockInitialValues({
        'unlocked_achievements_$uid': ['first_poop', 'night_owl'],
      });
      expect((await perfil.getUserData(uid))['achievements'], ['first_poop', 'night_owl']);
    });

    test('las preferencias de notificación parten de los defaults y se guardan', () async {
      expect(await perfil.getNotificationPrefs(uid), defaultNotificationPrefs);

      await perfil.updateNotificationPrefs(uid, {'chat': true, 'duels': false});
      expect(await perfil.getNotificationPrefs(uid), {'events': true, 'duels': false, 'chat': true});
      // Son por usuario
      expect(await perfil.getNotificationPrefs('otro_uid'), defaultNotificationPrefs);
    });

    test('los tokens FCM no hacen nada en el mock', () async {
      await perfil.saveFcmToken(uid, 'token', replaces: 'viejo');
      await perfil.clearFcmToken(uid, 'token');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });
  });
}
