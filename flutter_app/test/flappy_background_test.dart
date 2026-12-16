import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_flappy_poop.dart';

/// Ciudad del fondo de Flappy Poop: cubre todo el ancho (el mosaico empalma
/// sin costura) y deja libre el cielo de arriba.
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
}
