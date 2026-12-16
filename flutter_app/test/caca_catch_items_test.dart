import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_caca_catch.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';

/// Objetos que caen en Caca Catch: se pintan con todas las skins sin
/// desequilibrar el lienzo, sus partes vivas (mecha, bacteria, llamas de 🔥)
/// se mueven con el tiempo y sus texturas caben enteras.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(SpriteCache.clear);

  const skins = ['💩', '👑', '😎', '🔥', '🌈', '🦄', '👽', '🤖'];

  Future<FallingItem> objeto(CatchItemType tipo, {String skin = '💩'}) async {
    final o = FallingItem(type: tipo, speed: 100, skin: skin)..position = Vector2(30, 30);
    await o.onLoad();
    return o;
  }

  /// Píxeles RGBA del objeto en (30, 30) de un lienzo de 60
  Future<List<int>> pixeles(FallingItem o) async {
    final recorder = ui.PictureRecorder();
    o.renderTree(ui.Canvas(recorder));
    final img = await recorder.endRecording().toImage(60, 60);
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List().toList();
  }

  test('todos los objetos se pintan con todas las skins y dejan el lienzo como estaba', () async {
    for (final skin in skins) {
      for (final tipo in CatchItemType.values) {
        final o = await objeto(tipo, skin: skin);
        for (var f = 0; f < 6; f++) {
          o.age += 0.07;
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder);
          o.render(canvas);
          expect(canvas.getSaveCount(), 1, reason: '$tipo, $skin');
          recorder.endRecording().dispose();
        }
      }
    }
  });

  test('la mecha, la bacteria y las llamas de 🔥 se mueven con el tiempo', () async {
    for (final (tipo, skin) in [
      (CatchItemType.chlorineBomb, '💩'),
      (CatchItemType.bacteria, '💩'),
      (CatchItemType.poop, '🔥'),
    ]) {
      final o = await objeto(tipo, skin: skin)..age = 0.31;
      final antes = await pixeles(o);
      expect(await pixeles(o), antes, reason: '$tipo: sin avanzar el tiempo no cambia');
      o.age += 0.05;
      expect(await pixeles(o), isNot(antes), reason: '$tipo');
    }
  });

  test('las texturas de los objetos caben enteras', () async {
    for (final skin in skins) {
      for (final tipo in CatchItemType.values) {
        final img = (await objeto(tipo, skin: skin)).cachedImage;
        if (tipo == CatchItemType.bacteria) {
          expect(img, isNull); // ondula: se pinta en cada frame
          continue;
        }
        final datos = (await img!.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        var maxBorde = 0;
        for (var i = 0; i < img.width; i++) {
          for (final (x, y) in [(i, 0), (i, img.height - 1), (0, i), (img.width - 1, i)]) {
            final a = datos.getUint8((y * img.width + x) * 4 + 3);
            if (a > maxBorde) maxBorde = a;
          }
        }
        expect(maxBorde, lessThanOrEqualTo(8), reason: '$tipo, $skin');
      }
    }
  });
}
