import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_toilet_jump.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';

/// Cielo de Toilet Jump: de día con nubes (como la portada) al empezar, se
/// oscurece sin saltos al subir hasta el espacio, las nubes dejan paso a las
/// estrellas, los destellos titilan y se pinta sin desequilibrar el lienzo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(SpriteCache.clear);

  double luz(Color c) => (c.r + c.g + c.b) / 3;

  test('empieza de día, azul claro, y se oscurece sin saltos al subir', () {
    final (arriba, abajo) = ParallaxSky.skyColors(0);
    expect(arriba.b, greaterThan(arriba.r));
    expect(luz(abajo), greaterThan(0.75));
    expect(ParallaxSky.skyColors(-280), ParallaxSky.skyColors(0), reason: 'antes de subir');

    var anterior = ParallaxSky.skyColors(0);
    for (var h = 10.0; h <= 30000; h += 10) {
      final actual = ParallaxSky.skyColors(h);
      for (final (a, b) in [(anterior.$1, actual.$1), (anterior.$2, actual.$2)]) {
        expect((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs(), lessThan(0.02), reason: 'a $h');
      }
      anterior = actual;
    }
    expect(luz(ParallaxSky.skyColors(14000).$2), lessThan(0.3), reason: 'de noche');
    expect(ParallaxSky.skyColors(40000), ParallaxSky.skyColors(30000), reason: 'el espacio no cambia');
  });

  test('las nubes se ven de día y las estrellas de noche', () {
    expect(ParallaxSky.cloudOpacity(0), 1);
    expect(ParallaxSky.starOpacity(0), 0);
    expect(ParallaxSky.cloudOpacity(14000), 0);
    expect(ParallaxSky.starOpacity(14000), 1);
  });

  /// Cielo a [altura], con la pantalla de 360 x 640
  Future<ParallaxSky> cielo(double altura) async {
    final g = ToiletJumpFlameGame(
      equippedSkin: '💩',
      hasInitialSpring: false,
      hasInitialSoapShield: false,
      activeBuffCategory: null,
      onGameOver: (_, _) {},
      onScoreChanged: (_) {},
      onLevelChanged: (_) {},
    )
      ..onGameResize(Vector2(360, 640))
      ..cameraComponent = CameraComponent();
    g.cameraComponent.viewfinder.position = Vector2(180, -altura);
    final s = ParallaxSky()..game = g;
    await s.onLoad();
    return s;
  }

  /// Píxeles de la pantalla entera
  Future<List<int>> pixeles(ParallaxSky s, double altura) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..translate(0, altura + 320);
    s.render(canvas);
    expect(canvas.getSaveCount(), 1);
    final img = await recorder.endRecording().toImage(360, 640);
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List().toList();
  }

  int blancos(List<int> p) {
    var n = 0;
    for (var i = 0; i < p.length; i += 4) {
      if (p[i] > 240 && p[i + 1] > 240 && p[i + 2] > 240) n++;
    }
    return n;
  }

  test('de día hay nubes y de noche no', () async {
    expect(blancos(await pixeles(await cielo(0), 0)), greaterThan(3000));
    expect(blancos(await pixeles(await cielo(20000), 20000)), lessThan(500));
  });

  test('los destellos y las estrellas titilan', () async {
    for (final altura in [0.0, 20000.0]) {
      final s = await cielo(altura);
      final antes = await pixeles(s, altura);
      expect(await pixeles(s, altura), antes);
      s.update(0.3);
      expect(await pixeles(s, altura), isNot(antes), reason: 'a $altura');
    }
  });
}
