import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_toilet_jump.dart';
import 'package:kkpenco/screens/juanito_mode_screen.dart';

/// Bacterias de Toilet Jump: pisarlas da puntos y las aplasta (caen y luego
/// desaparecen), tocarlas de lado acaba la partida, los pinchos ondulan y se
/// pintan vivas o aplastadas sin desequilibrar el lienzo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => JuanitoModeScreen.isMuted = true); // sin audio en los tests
  tearDown(() => JuanitoModeScreen.isMuted = false);

  var finales = 0;
  /// Juego sin montar; con [tamano], las bacterias vivas pueden moverse
  ToiletJumpFlameGame juego({bool tamano = true}) {
    final g = ToiletJumpFlameGame(
      equippedSkin: '💩',
      hasInitialSpring: false,
      hasInitialSoapShield: false,
      activeBuffCategory: null,
      onGameOver: (_, _) => finales++,
      onScoreChanged: (_) {},
      onLevelChanged: (_) {},
    )
      ..cameraComponent = CameraComponent()
      ..world = World();
    if (tamano) g.onGameResize(Vector2(360, 640));
    return g;
  }

  Future<List<int>> pixeles(BacteriaEnemy b) async {
    final recorder = ui.PictureRecorder();
    b.render(ui.Canvas(recorder)..translate(15, 15));
    final img = await recorder.endRecording().toImage(60, 60);
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List().toList();
  }

  test('al pisarla se aplasta deprisa y se queda aplastada', () {
    expect(BacteriaEnemy.squash(0), (1.0, 1.0));
    final (ancho, alto) = BacteriaEnemy.squash(BacteriaEnemy.squashDuration / 4);
    expect(ancho, greaterThan(1.4));
    expect(alto, lessThan(0.4));
    expect(BacteriaEnemy.squash(BacteriaEnemy.squashDuration), (ancho, alto));
  });

  test('pisarla da puntos, la aplasta y cae; luego desaparece', () {
    // Sin tamaño, Flame no intenta cargarla al añadirla a un padre sin juego
    final g = juego(tamano: false);
    final b = BacteriaEnemy(xPos: 100, yPos: 300, startVx: 50)..game = g;
    final padre = Component()..add(b);
    final jugador = JumpingPoop(skin: '💩', startJetpack: false, startSuperJump: false)
      ..position = Vector2(115, 290)
      ..velocityY = 200;

    b.onCollisionStart({}, jugador);
    expect(b.isDead, isTrue);
    expect(g.score, 100);
    expect(g.coinsEarned, 5);
    expect(jugador.velocityY, -300);
    expect(b.parent, padre, reason: 'no desaparece de golpe');

    final y = b.position.y;
    b.update(BacteriaEnemy.squashDuration / 2);
    expect(b.position.y, greaterThan(y), reason: 'cae aplastada');
    b.onCollisionStart({}, jugador); // ya no cuenta
    expect(g.score, 100);
    finales = 0;
    jugador.velocityY = -200; // ni de lado: aplastada ya no mata
    b.onCollisionStart({}, jugador);
    expect(finales, 0);
    b.update(BacteriaEnemy.squashDuration);
    expect(b.parent, isNull);
  });

  test('tocarla de lado acaba la partida', () {
    finales = 0;
    final g = juego();
    final b = BacteriaEnemy(xPos: 100, yPos: 300, startVx: 50)..game = g;
    final jugador = JumpingPoop(skin: '💩', startJetpack: false, startSuperJump: false)
      ..position = Vector2(100, 315)
      ..velocityY = -200;
    b.onCollisionStart({}, jugador);
    expect(b.isDead, isFalse);
    expect(finales, 1);
  });

  test('los pinchos ondulan y se pinta viva o aplastada', () async {
    final g = juego();
    final b = BacteriaEnemy(xPos: 100, yPos: 300, startVx: 0)..game = g;
    final antes = await pixeles(b);
    expect(await pixeles(b), antes);
    b.update(0.1);
    expect(await pixeles(b), isNot(antes));

    for (final muerta in [false, true]) {
      b.isDead = muerta;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      b.update(0.05);
      b.render(canvas);
      expect(canvas.getSaveCount(), 1, reason: muerta ? 'aplastada' : 'viva');
      recorder.endRecording().dispose();
    }
  });
}
