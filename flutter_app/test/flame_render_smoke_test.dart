import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_flappy_poop.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_poop_invaders.dart';

/// REN-4 del plan de desarrollo: los render de los minijuegos reutilizan
/// Paint, Path y valores aleatorios en vez de crearlos en cada frame. Este
/// test pinta los componentes tocados en un lienzo, varios frames seguidos,
/// para detectar errores de ejecución sin montar el juego ni un dispositivo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ui.Canvas lienzo() => ui.Canvas(ui.PictureRecorder());

  test('los jefes pintan sus auras animadas frame tras frame', () {
    for (final tipo in ['fire', 'electric', 'acid']) {
      final jefe = InvaderEnemy(type: 'boss', maxHp: 10, bossType: tipo, visualType: 'poop')..hp = 4;
      for (var frame = 0; frame < 6; frame++) {
        jefe.time += 0.05; // cruza varios tramos de 80 ms de las chispas
        jefe.hitFlashTimer = frame.isEven ? 0.05 : 0;
        jefe.render(lienzo());
      }
    }
  });

  test('el Virus Supremo pinta halo, núcleos, destello y barra, con y sin furia', () {
    final virus = InvaderEnemy(type: 'boss', maxHp: 80, bossType: 'virus', visualType: 'poop');
    expect(virus.isVirus, isTrue);
    expect(virus.size.x, 72); // más grande que los jefes normales (54)
    for (final vida in [80, 20]) { // 20/80 = 25 %: furia
      virus.hp = vida;
      for (var frame = 0; frame < 6; frame++) {
        virus.time += 0.05;
        virus.bossAttackTimer = frame * 0.3; // el núcleo del próximo ataque se carga
        virus.hitFlashTimer = frame.isEven ? 0.05 : 0;
        virus.render(lienzo());
      }
    }
  });

  test('nave con escudo y potenciadores, power-ups y estrellas', () {
    final nave = PlayerShip(skin: 'default', startTriple: true, startBurst: true)..hasShield = true;
    nave.render(lienzo());

    for (final tipo in ['triple', 'burst', 'shield', 'life']) {
      PowerupItem(type: tipo).render(lienzo());
    }

    // El brillo de cada estrella se fija al crearla, según su tamaño
    expect((GameStar(x: 0, y: 0, speed: 1, size: 2.5).paint.color.a * 255).round(), 150);
    expect((GameStar(x: 0, y: 0, speed: 1, size: 0.5).paint.color.a * 255).round(), 40);
  });

  test('la nave pinta su piloto con los efectos y el parpadeo de cada skin', () async {
    for (final skin in ['💩', '👑', '😎', '🔥', '🌈', '🦄', '👽', '🤖']) {
      final nave = PlayerShip(skin: skin);
      await nave.onLoad();
      for (var frame = 0; frame < 6; frame++) {
        nave.tickAnimation(0.05);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        nave.render(canvas);
        expect(canvas.getSaveCount(), 1, reason: skin); // save/restore equilibrados
        recorder.endRecording().dispose();
      }
      nave.tickAnimation(1.75); // llega el primer parpadeo, a los 2 s
      expect(nave.isBlinking, isTrue, reason: skin);
      nave.render(lienzo());
    }
  });

  test('las llamas del piloto 🔥 se mueven con el tiempo del juego', () async {
    final nave = PlayerShip(skin: '🔥');
    await nave.onLoad();
    Future<List<int>> pixeles() async {
      final recorder = ui.PictureRecorder();
      nave.render(ui.Canvas(recorder));
      final img = await recorder.endRecording().toImage(60, 60);
      return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List().toList();
    }

    nave.tickAnimation(0.3);
    final antes = await pixeles();
    expect(await pixeles(), antes, reason: 'sin avanzar el tiempo no cambian');
    nave.tickAnimation(0.2);
    expect(await pixeles(), isNot(antes));
  });

  test('tubería de Flappy Poop con estrella', () {
    PipePair(gapY: 100, gapHeight: 125, hasStar: true).render(lienzo());
  });
}
