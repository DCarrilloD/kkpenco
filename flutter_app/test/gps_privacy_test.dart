import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';
import 'package:kkpenco/models/event.dart';

/// SEG-4 (Fase 4): las coordenadas se guardan a 2 decimales (~1 km), porque
/// los eventos los lee todo el grupo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
  });

  test('roundCoordinate deja 2 decimales', () {
    expect(KKEvent.roundCoordinate(40.416775), 40.42);
    expect(KKEvent.roundCoordinate(-3.70379), -3.7);
    expect(KKEvent.roundCoordinate(2.15), 2.15);
    expect(KKEvent.roundCoordinate(null), isNull);
  });

  test('addEvent guarda las coordenadas a ~1 km', () async {
    final auth = AuthService();
    final db = DatabaseService();
    await auth.signIn(email: 'gps@test.com', password: 'x');
    final user = auth.currentUser!;

    final saved = await db.addEvent(KKEvent(
      id: '',
      userId: user.uid,
      displayName: user.displayName,
      timestamp: DateTime.now(),
      consistency: Consistency.normal,
      color: PoopColor.cafe,
      location: LocationTag.casa,
      difficulty: 3,
      estimatedWeight: 300.0,
      latitude: 40.416775,
      longitude: -3.70379,
    ));

    expect(saved.latitude, 40.42);
    expect(saved.longitude, -3.7);
    final stored = (await db.getUserEvents(user.uid)).firstWhere((e) => e.id == saved.id);
    expect(stored.latitude, 40.42);
    expect(stored.longitude, -3.7);
  });
}
