import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_flappy_poop.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_poop_invaders.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_toilet_jump.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';

/// Nitidez de los minijuegos: las texturas cacheadas se rasterizan a 3x y se
/// pintan a su tamaño lógico (a 1x se veían borrosas en pantallas densas), y
/// los sprites de los jugadores caben enteros en su textura.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ByteData> pixeles(ui.Image img) async =>
      (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  int alfa(ByteData datos, ui.Image img, int x, int y) => datos.getUint8((y * img.width + x) * 4 + 3);
  final blanco = ui.Paint()..color = const ui.Color(0xFFFFFFFF);

  tearDown(SpriteCache.clear);

  test('rasteriza a 3x con el dibujo en coordenadas lógicas', () async {
    final img = await SpriteRasterizer.rasterize(32, 32, (c) {
      c.drawRect(const ui.Rect.fromLTWH(0, 0, 16, 32), blanco);
    });
    expect(img.width, 96);
    expect(img.height, 96);
    final datos = await pixeles(img);
    expect(alfa(datos, img, 40, 48), 255); // x lógica 13: dentro del rectángulo
    expect(alfa(datos, img, 60, 48), 0); // x lógica 20: fuera
  });

  test('SpriteCache.draw pinta la textura a su tamaño lógico', () async {
    final sprite = await SpriteCache.getOrCreate('test|cuadrado', 32, 32, (c) {
      c.drawRect(const ui.Rect.fromLTWH(0, 0, 32, 32), blanco);
    });
    final recorder = ui.PictureRecorder();
    SpriteCache.draw(ui.Canvas(recorder), sprite, const ui.Offset(10, 10));
    final lienzo = await recorder.endRecording().toImage(60, 60);
    final datos = await pixeles(lienzo);
    expect(alfa(datos, lienzo, 11, 11), 255);
    expect(alfa(datos, lienzo, 40, 40), 255);
    expect(alfa(datos, lienzo, 44, 44), 0); // pintada a 3x llegaría hasta 106
  });

  test('las cacas de los jugadores caben enteras en su textura', () async {
    for (final skin in ['💩', '👑', '😎', '🔥', '🌈', '🦄', '👽', '🤖']) {
      final flappy = PoopPlayer(skin: skin, hasShield: false);
      await flappy.onLoad();
      final salto = JumpingPoop(skin: skin);
      await salto.onLoad();
      final nave = PlayerShip(skin: skin);
      await nave.onLoad();
      for (final (juego, img) in [
        ('Flappy', flappy.cachedPoopImage!),
        ('Flappy con los ojos cerrados', flappy.cachedBlinkImage!),
        ('ala de Flappy', flappy.cachedWingImage!),
        ('Toilet Jump', salto.cachedPoopImage!),
        ('Toilet Jump con los ojos cerrados', salto.cachedBlinkImage!),
        ('piloto de la nave', nave.cachedPilotImage!),
        ('piloto de la nave con los ojos cerrados', nave.cachedPilotBlinkImage!),
        ('nave', nave.cachedShipImage!),
      ]) {
        final datos = await pixeles(img);
        var maxBorde = 0;
        // Las cuatro filas y columnas del borde (la textura del ala no es cuadrada)
        final borde = [
          for (var x = 0; x < img.width; x++) ...[(x, 0), (x, img.height - 1)],
          for (var y = 0; y < img.height; y++) ...[(0, y), (img.width - 1, y)],
        ];
        for (final (x, y) in borde) {
          final a = alfa(datos, img, x, y);
          if (a > maxBorde) maxBorde = a;
        }
        // Un píxel visible en el borde significa que el dibujo sale recortado
        expect(maxBorde, lessThanOrEqualTo(8), reason: '$juego, skin $skin');
      }
    }
  });

  test('las portadas del menú del Modo Juanito están en los assets', () async {
    for (final juego in ['caca_catch', 'flappy_poop', 'toilet_jump', 'poop_invaders']) {
      final bytes = await rootBundle.load('assets/games/$juego.jpg');
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 256, reason: juego);
      expect(frame.image.height, 256, reason: juego);
    }
  });
}
