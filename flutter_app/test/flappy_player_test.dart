import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_flappy_poop.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';

/// Animaciones del jugador de Flappy Poop: estirón al aletear, aleteo,
/// parpadeo y destello. La lógica no usa el juego, así que se prueba sin
/// montarlo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(SpriteCache.clear);

  test('al aletear se estira, rebota aplastándose un poco y vuelve a su tamaño', () {
    final (x0, y0) = PoopPlayer.squashStretch(0);
    expect(y0, greaterThan(1.15));
    expect(x0, lessThan(0.9));
    var minY = 1.0;
    for (var t = 0.0; t < 0.5; t += 0.01) {
      final (_, y) = PoopPlayer.squashStretch(t);
      if (y < minY) minY = y;
    }
    expect(minY, inExclusiveRange(0.9, 1.0)); // el rebote, leve
    final (x1, y1) = PoopPlayer.squashStretch(1.0);
    expect(x1, closeTo(1, 0.001));
    expect(y1, closeTo(1, 0.001));
  });

  test('el ala baja de golpe al aletear y luego planea', () {
    final reposo = PoopPlayer.wingAngle(0, 0);
    expect(PoopPlayer.wingAngle(PoopPlayer.flapDuration / 2, 0) - reposo, closeTo(0.95, 0.001));
    for (var t = 0.0; t < 3; t += 0.1) {
      expect((PoopPlayer.wingAngle(1.0, t) - reposo).abs(), lessThanOrEqualTo(0.06 + 1e-9));
    }
  });

  test('parpadea a los 2 s y luego cada pocos segundos, un instante', () {
    final p = PoopPlayer(skin: 'default', hasShield: false);
    const dt = 1 / 60;
    final duraciones = <int>[];
    var antes = false;
    for (var f = 0; f < 60 * 10; f++) {
      p.tickAnimation(dt);
      if (f < 60 * 1.9) expect(p.isBlinking, isFalse, reason: 'frame $f');
      if (p.isBlinking && !antes) duraciones.add(0);
      if (p.isBlinking) duraciones.last++;
      antes = p.isBlinking;
    }
    // El primero a los 2 s y después cada 2,5-4,5 s
    expect(duraciones.length, inInclusiveRange(2, 4));
    expect(duraciones.first * dt, closeTo(PoopPlayer.blinkDuration, 1.5 * dt));
  });

  test('el destello al romper el escudo dura un instante', () {
    final p = PoopPlayer(skin: 'default', hasShield: true)..startHitFlash();
    expect(p.isFlashing, isTrue);
    p.tickAnimation(PoopPlayer.flashDuration + 0.01);
    expect(p.isFlashing, isFalse);
  });

  test('pinta alas, efectos, parpadeo y destello en todas las skins', () async {
    // Cada frame deja el lienzo como estaba (save/restore equilibrados)
    void pintar(PoopPlayer p, String skin) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final antes = canvas.getSaveCount();
      p.render(canvas);
      expect(canvas.getSaveCount(), antes, reason: skin);
      recorder.endRecording().dispose();
    }

    for (final skin in ['💩', '👑', '😎', '🔥', '🌈', '🦄', '👽', '🤖']) {
      final p = PoopPlayer(skin: skin, hasShield: true);
      await p.onLoad();
      p.jump();
      for (var f = 0; f < 10; f++) {
        p.tickAnimation(0.05); // aletazo y planeo
        if (f == 5) p.startHitFlash();
        pintar(p, skin);
      }
      p.tickAnimation(1.6); // llega el primer parpadeo
      expect(p.isBlinking, isTrue, reason: skin);
      pintar(p, skin);
    }
  });
}
