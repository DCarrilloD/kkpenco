import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_flappy_poop.dart';

/// Fondo de Flappy Poop: la ciudad cubre todo el ancho (el mosaico empalma
/// sin costura) y deja libre el cielo de arriba, y sus capas grabadas se
/// rehacen solo cuando hace falta y no se quedan sin liberar.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la ciudad cubre todo el ancho y deja libre el cielo', () async {
    for (final (w, h) in [(360, 640), (411, 891), (393, 852)]) {
      for (final (seed, maxH) in [(7, 0.34), (11, 0.24)]) {
        final ciudad = ParallaxBackground.buildCity(w.toDouble(), h.toDouble(),
            seed: seed, minH: maxH - 0.14, maxH: maxH, color: const ui.Color(0xFF000000), windowColor: const ui.Color(0xCCFDE68A));
        final img = await ciudad.toImage(w, h);
        final datos = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        int alfa(int x, int y) => datos.getUint8((y * w + x) * 4 + 3);
        final caso = '${w}x$h, semilla $seed';
        // La fila de abajo, opaca de borde a borde: no asoma el cielo entre
        // edificios ni falta el último (las juntas, con suavizado, > 200)
        for (var x = 0; x < w; x++) {
          expect(alfa(x, h - 1), greaterThan(200), reason: 'x=$x, $caso');
        }
        // Por encima del edificio más alto y de su antena no hay nada
        final cielo = (h * (1 - maxH) - 10).floor();
        for (var x = 0; x < w; x++) {
          expect(alfa(x, cielo), 0, reason: 'x=$x, $caso');
        }
      }
    }
  });

  test('las capas se rehacen solo al cambiar de nivel o de tamaño, y se liberan', () {
    // Cuenta las Pictures vivas con los avisos de dart:ui, sin tocar el juego
    final vivas = <ui.Picture>{};
    final crear = ui.Picture.onCreate;
    final liberar = ui.Picture.onDispose;
    ui.Picture.onCreate = (p) => vivas.add(p);
    ui.Picture.onDispose = (p) => vivas.remove(p);
    addTearDown(() {
      ui.Picture.onCreate = crear;
      ui.Picture.onDispose = liberar;
    });

    final juego = FlappyPoopFlameGame(
      equippedSkin: 'default',
      hasInitialSoapShield: false,
      hasLifeInsurance: false,
      activeBuffCategory: null,
      onGameOver: (_) {},
      onAddKcoins: (_) {},
      onScoreChanged: (_) {},
      onLevelChanged: (_) {},
    )..onGameResize(Vector2(360, 640));
    final fondo = ParallaxBackground()..game = juego;

    // Un frame: avanza, pinta y libera la Picture del propio lienzo del test
    void frame() {
      fondo.update(1 / 60);
      final recorder = ui.PictureRecorder();
      fondo.render(ui.Canvas(recorder));
      recorder.endRecording().dispose();
    }

    frame();
    expect(vivas, hasLength(3), reason: 'cielo con rejilla y las dos ciudades');
    final nivel1 = {...vivas};

    for (var f = 0; f < 120; f++) {
      frame(); // las ciudades se desplazan y dan la vuelta
    }
    expect(vivas, nivel1, reason: 'sin cambios no se rehacen');

    juego.level = 2;
    frame();
    expect(vivas, hasLength(3));
    expect(vivas.intersection(nivel1), isEmpty, reason: 'las del nivel 1 se liberan');
    final nivel2 = {...vivas};

    juego.onGameResize(Vector2(411, 891));
    frame();
    expect(vivas, hasLength(3));
    expect(vivas.intersection(nivel2), isEmpty, reason: 'las del tamaño anterior se liberan');

    fondo.onRemove();
    expect(vivas, isEmpty, reason: 'al quitar el fondo no queda ninguna');
  });
}
