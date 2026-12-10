import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';
import 'package:kkpenco/models/event.dart';

/// ARQ-2: en modo simulación, addEvent desbloquea logros con la misma función
/// que Firestore (evaluateUnlockedAchievements) y no con una copia propia.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
  });

  KKEvent evento(String uid, DateTime cuando, LocationTag lugar) => KKEvent(
        id: '',
        userId: uid,
        displayName: 'Logrera',
        timestamp: cuando,
        duration: 300,
        consistency: Consistency.normal,
        color: PoopColor.cafe,
        location: lugar,
        difficulty: 3,
        estimatedWeight: 300.0,
      );

  Future<List<String>> logrosDe(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('unlocked_achievements_$uid') ?? const [];
  }

  test('una KK de madrugada en la naturaleza desbloquea night_owl y forest', () async {
    const uid = 'logrera_uid';
    final hoy = DateTime.now();
    await DatabaseService().addEvent(
      evento(uid, DateTime(hoy.year, hoy.month, hoy.day, 2, 30), LocationTag.naturaleza),
    );

    final logros = await logrosDe(uid);
    expect(logros, containsAll(['first_poop', 'night_owl', 'forest']));
    expect(logros, isNot(contains('early_bird')));
    expect(logros, isNot(contains('office')));
  });

  test('los logros ya desbloqueados no se duplican', () async {
    const uid = 'repetidora_uid';
    final hoy = DateTime.now();
    final noche = DateTime(hoy.year, hoy.month, hoy.day, 1, 0);
    await DatabaseService().addEvent(evento(uid, noche, LocationTag.casa));
    await DatabaseService().addEvent(evento(uid, noche.add(const Duration(minutes: 30)), LocationTag.casa));

    final logros = await logrosDe(uid);
    expect(logros.where((id) => id == 'night_owl'), hasLength(1));
  });
}
