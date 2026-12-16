import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_game_host.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Al reiniciar la partida (otro juego) o salir, FlameGameHost libera el
/// juego anterior: sus componentes reciben onRemove y sueltan lo que guardan
/// (los Picture de los fondos), cosa que GameWidget no hace.
class _Marca extends Component {
  int quitado = 0;
  SchedulerPhase? fase; // en qué fase del frame se quitó

  @override
  void onRemove() {
    quitado++;
    fase = SchedulerBinding.instance.schedulerPhase;
    super.onRemove();
  }
}

class _Juego extends FlameGame {
  final marca = _Marca();

  @override
  Future<void> onLoad() async => add(marca);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget host(Game juego) => MaterialApp(
        home: Scaffold(
          body: FlameGameHost(
            game: juego,
            title: 'Prueba',
            accentColor: Colors.red,
            backgroundColor: Colors.black,
            score: 0,
            record: 0,
            isPaused: false,
            isGameOver: false,
            onPause: () {},
            onResume: () {},
            onRestart: () {},
            onQuit: () {},
          ),
        ),
      );

  testWidgets('al reiniciar o salir, el juego anterior quita sus componentes', (tester) async {
    final primero = _Juego();
    final segundo = _Juego();

    await tester.pumpWidget(host(primero));
    await tester.pump(const Duration(milliseconds: 50));
    expect(primero.marca.isMounted, isTrue);

    await tester.pumpWidget(host(segundo)); // reiniciar
    // Al acabar el frame, no en el build: el GameWidget aún tenía el juego
    expect(primero.marca.quitado, 1);
    expect(primero.marca.fase, SchedulerPhase.postFrameCallbacks);
    await tester.pump(const Duration(milliseconds: 50));
    expect(primero.marca.quitado, 1);
    expect(segundo.marca.isMounted, isTrue);
    expect(segundo.marca.quitado, 0);

    await tester.pumpWidget(const SizedBox()); // salir
    expect(segundo.marca.quitado, 1);
  });
}
