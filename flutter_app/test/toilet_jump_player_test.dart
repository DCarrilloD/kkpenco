import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_toilet_jump.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';

/// Jugador de Toilet Jump: se ve donde está su hitbox (antes se pintaba 15 px
/// arriba y a la izquierda y parecía flotar sobre las plataformas), se aplasta
/// desde la base y anima los efectos de la skin y el parpadeo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(SpriteCache.clear);

  /// Píxeles RGBA del jugador pintado en (50, 50) de un lienzo de 100
  Future<ByteData> pixeles(JumpingPoop p) async {
    p.position = Vector2(50, 50);
    final recorder = ui.PictureRecorder();
    p.renderTree(ui.Canvas(recorder));
    final img = await recorder.endRecording().toImage(100, 100);
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  }

  /// Caja de los píxeles visibles del jugador en (50, 50) de un lienzo de 100
  Future<ui.Rect> cajaVisible(JumpingPoop p) async {
    final datos = await pixeles(p);
    double izq = 100, arr = 100, der = 0, aba = 0;
    for (var y = 0; y < 100; y++) {
      for (var x = 0; x < 100; x++) {
        if (datos.getUint8((y * 100 + x) * 4 + 3) > 128) {
          if (x < izq) izq = x.toDouble();
          if (x + 1 > der) der = x + 1.0;
          if (y < arr) arr = y.toDouble();
          if (y + 1 > aba) aba = y + 1.0;
        }
      }
    }
    return ui.Rect.fromLTRB(izq, arr, der, aba);
  }

  test('se ve centrada en su hitbox y apoyada en su base', () async {
    final p = JumpingPoop(skin: 'default');
    await p.onLoad();
    final caja = await cajaVisible(p);
    // El hitbox es un círculo que llena el componente, centrado en la
    // posición por el ancla; su base es la que toca la plataforma al rebotar
    final base = p.position.y + p.size.y / 2;
    expect(caja.center.dx, closeTo(p.position.x, 3));
    expect(caja.center.dy, closeTo(p.position.y, 3));
    expect(caja.bottom, inInclusiveRange(base - 3, base));
  });

  test('al aterrizar se aplasta contra la plataforma, sin despegarse', () async {
    final p = JumpingPoop(skin: 'default');
    await p.onLoad();
    final normal = await cajaVisible(p);
    p
      ..scaleModX = 1.4
      ..scaleModY = 0.6;
    final aplastada = await cajaVisible(p);
    expect(aplastada.bottom, closeTo(normal.bottom, 1));
    expect(aplastada.top, greaterThan(normal.top + 5));
    expect(aplastada.width, greaterThan(normal.width + 5));
  });

  test('las llamas de 🔥 se mueven con el tiempo del juego', () async {
    final p = JumpingPoop(skin: '🔥');
    await p.onLoad();
    p.tickAnimation(0.3);
    final antes = await pixeles(p);
    expect(await pixeles(p), pixelesIguales(antes), reason: 'sin avanzar el tiempo no cambian');
    p.tickAnimation(0.2);
    expect(await pixeles(p), isNot(pixelesIguales(antes)));
  });

  test('pinta efectos, globo, jetpack y parpadeo en todas las skins', () async {
    // Cada frame deja el lienzo como estaba (save/restore equilibrados)
    void pintar(JumpingPoop p, String skin) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final antes = canvas.getSaveCount();
      p.render(canvas);
      expect(canvas.getSaveCount(), antes, reason: skin);
      recorder.endRecording().dispose();
    }

    for (final skin in ['💩', '👑', '😎', '🔥', '🌈', '🦄', '👽', '🤖']) {
      final p = JumpingPoop(skin: skin);
      await p.onLoad();
      for (var f = 0; f < 10; f++) {
        p.tickAnimation(0.05);
        p.hasBalloon = f.isEven;
        p.hasJetpack = f % 3 == 0;
        pintar(p, skin);
      }
      expect(p.isBlinking, isFalse, reason: skin);
      p.tickAnimation(1.55); // llega el primer parpadeo, a los 2 s
      expect(p.isBlinking, isTrue, reason: skin);
      pintar(p, skin);
    }
  });
}

/// Mismos bytes RGBA que [esperados]
Matcher pixelesIguales(ByteData esperados) =>
    predicate<ByteData>((d) => _iguales(d, esperados), 'los mismos píxeles');

bool _iguales(ByteData a, ByteData b) {
  if (a.lengthInBytes != b.lengthInBytes) return false;
  for (var i = 0; i < a.lengthInBytes; i++) {
    if (a.getUint8(i) != b.getUint8(i)) return false;
  }
  return true;
}
