import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/event.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';
import 'package:kkpenco/services/location_service.dart';

/// Fase 7.6 (ARQ-1): las pantallas ya no leen `useMockData`. La simulación
/// vive en los servicios: la ubicación de ejemplo, el borrado de la cuenta,
/// el título equipado y las capacidades que ocultan Google o la huella real.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
  });

  void cercaDeMadridRio(Coordinates? c) {
    expect(c, isNotNull);
    expect(c!.latitude, inInclusiveRange(40.4115, 40.4215));
    expect(c.longitude, inInclusiveRange(-3.7182, -3.7122));
  }

  test('la ubicación simulada cae en Madrid Río y la fresca no cambia nada', () async {
    final ubicacion = LocationService();
    cercaDeMadridRio(await ubicacion.lastKnown());
    cercaDeMadridRio(await ubicacion.current());
    expect(await ubicacion.fresh(), isNull);
  });

  test('en el modo simulado no hay Google y la huella se imita', () {
    final auth = AuthService();
    expect(auth.supportsGoogleSignIn, isFalse);
    expect(auth.simulatesBiometrics, isTrue);
  });

  test('borrar la cuenta simulada quita sus KKs y sus datos y cierra la sesión', () async {
    final auth = AuthService();
    final db = DatabaseService();
    await auth.signIn(email: 'borrame@test.com', password: 'x');
    final uid = auth.currentUser!.uid;

    await db.addEvent(KKEvent(
      id: '',
      userId: uid,
      displayName: 'borrame',
      timestamp: DateTime.now(),
      duration: 300,
      consistency: Consistency.normal,
      color: PoopColor.cafe,
      location: LocationTag.casa,
      difficulty: 3,
      estimatedWeight: 300.0,
    ));
    await db.updateUserTitle(uid, 'Rey del Trono');
    expect(await db.getUserEvents(uid), isNotEmpty);

    await auth.deleteMyAccountRemote();

    expect(auth.currentUser, isNull);
    expect(await db.getUserEvents(uid), isEmpty);
    expect((await db.getUserData(uid))['equippedTitle'], isNull);
    final ranking = await db.getRanking().first;
    expect(ranking.map((u) => u['uid']), isNot(contains(uid)));
  });
}
