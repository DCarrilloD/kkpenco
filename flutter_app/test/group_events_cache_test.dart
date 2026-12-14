import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/event.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';
import 'package:kkpenco/utils/rate_limiter.dart';

/// REN-3 del plan de desarrollo: el heatmap y las estadísticas comparten una
/// caché de los eventos del grupo que se invalida con los cambios propios, y
/// Nominatim se llama como mucho una vez por segundo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    DatabaseService.invalidateGroupEventsCache();
  });

  KKEvent buildEvent(String userId, String username) => KKEvent(
        id: '',
        userId: userId,
        displayName: username,
        timestamp: DateTime.now(),
        duration: 300,
        consistency: Consistency.normal,
        color: PoopColor.cafe,
        location: LocationTag.casa,
        difficulty: 3,
        estimatedWeight: 300.0,
      );

  group('caché de eventos del grupo', () {
    test('registrar y borrar una KK propia la invalidan', () async {
      final auth = AuthService();
      final db = DatabaseService();
      await auth.signIn(email: 'david@test.com', password: 'x');
      final user = auth.currentUser!;

      final antes = await db.getRecentGroupEvents();
      final saved = await db.addEvent(buildEvent(user.uid, user.displayName));

      final trasRegistrar = await db.getRecentGroupEvents();
      expect(trasRegistrar.length, antes.length + 1);
      expect(trasRegistrar.any((e) => e.id == saved.id), isTrue);

      await db.deleteEvent(saved);
      final trasBorrar = await db.getRecentGroupEvents();
      expect(trasBorrar.any((e) => e.id == saved.id), isFalse);
    });

    test('devuelve una copia: modificarla no altera la caché', () async {
      final db = DatabaseService();
      final primera = await db.getRecentGroupEvents();
      final n = primera.length;
      primera.clear();

      expect((await db.getRecentGroupEvents()).length, n);
    });

    test('cerrar sesión la vacía', () async {
      final auth = AuthService();
      await auth.signIn(email: 'david@test.com', password: 'x');
      await DatabaseService().getRecentGroupEvents();
      expect(DatabaseService.hasGroupEventsCache, isTrue);

      await auth.signOut();
      expect(DatabaseService.hasGroupEventsCache, isFalse);
    });

    test('una lectura en vuelo durante una invalidación no se guarda', () async {
      final enVuelo = DatabaseService().getRecentGroupEvents();
      DatabaseService.invalidateGroupEventsCache();

      // La lectura devuelve su resultado, pero no lo deja en la caché: podía
      // no incluir el cambio que provocó la invalidación
      expect(await enVuelo, isA<List<KKEvent>>());
      expect(DatabaseService.hasGroupEventsCache, isFalse);

      // La siguiente lectura sí la rellena
      await DatabaseService().getRecentGroupEvents();
      expect(DatabaseService.hasGroupEventsCache, isTrue);
    });

    test('las escrituras propias la invalidan también al terminar', () async {
      final auth = AuthService();
      final db = DatabaseService();
      await auth.signIn(email: 'david@test.com', password: 'x');
      final user = auth.currentUser!;

      // Una lectura lanzada mientras se registra la KK no deja la caché llena
      // con datos anteriores al registro
      final escritura = db.addEvent(buildEvent(user.uid, user.displayName));
      final lectura = db.getRecentGroupEvents();
      final saved = await escritura;
      await lectura;
      expect(DatabaseService.hasGroupEventsCache, isFalse);
      expect((await db.getRecentGroupEvents()).any((e) => e.id == saved.id), isTrue);

      await db.deleteEvent(saved);
    });
  });

  group('RateLimiter (Nominatim)', () {
    test('espacia las llamadas, también las concurrentes', () async {
      final t0 = DateTime(2026, 1, 1, 12);
      var ahora = t0;
      final esperas = <Duration>[];
      final limiter = RateLimiter(
        const Duration(milliseconds: 1100),
        now: () => ahora,
        delay: (d) async => esperas.add(d),
      );

      // Tres llamadas lanzadas a la vez: la 1.ª no espera y las demás se
      // escalonan 1,1 s cada una
      await Future.wait([limiter.wait(), limiter.wait(), limiter.wait()]);
      expect(esperas, const [Duration(milliseconds: 1100), Duration(milliseconds: 2200)]);

      // Pasado el último turno reservado, la siguiente va directa
      ahora = t0.add(const Duration(seconds: 5));
      await limiter.wait();
      expect(esperas, hasLength(2));

      // Y la inmediatamente posterior vuelve a esperar el hueco completo
      await limiter.wait();
      expect(esperas.last, const Duration(milliseconds: 1100));
    });
  });
}
