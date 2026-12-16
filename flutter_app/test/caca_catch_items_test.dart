import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_caca_catch.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';

/// Objetos que caen en Caca Catch: se pintan con todas las skins sin
/// desequilibrar el lienzo, sus partes vivas (mecha, bacteria, llamas de 🔥)
/// se mueven con el tiempo, sus texturas caben enteras y se preparan al
/// cargar el juego, y la caca dorada es la normal en oro.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(SpriteCache.clear);

  const skins = ['💩', '👑', '😎', '🔥', '🌈', '🦄', '👽', '🤖'];

  Future<FallingItem> objeto(CatchItemType tipo, {String skin = '💩', double? fase}) async {
    final o = FallingItem(type: tipo, speed: 100, skin: skin, swayPhase: fase)..position = Vector2(30, 30);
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
    // El balanceo también cambia con el tiempo: con esta fase está igual de
    // girado en los dos instantes, así que lo que cambie es la parte viva
    const a1 = 0.31, a2 = 0.36;
    const fase = pi / 2 - 3 * (a1 + a2) / 2;
    expect(FallingItem.swayAngle(a2, fase), closeTo(FallingItem.swayAngle(a1, fase), 1e-12));
    for (final (tipo, skin) in [
      (CatchItemType.chlorineBomb, '💩'),
      (CatchItemType.bacteria, '💩'),
      (CatchItemType.poop, '🔥'),
    ]) {
      final o = await objeto(tipo, skin: skin, fase: fase)..age = a1;
      final antes = await pixeles(o);
      expect(await pixeles(o), antes, reason: '$tipo: sin avanzar el tiempo no cambia');
      o.age = a2;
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

  test('al cargar el juego se preparan las texturas de todos los objetos', () async {
    await FallingItem.preload('🦄');
    for (final tipo in CatchItemType.values) {
      final clave = FallingItem.textureKey(tipo, '🦄');
      if (clave == null) continue;
      var pintada = false;
      await SpriteCache.getOrCreate(clave, 1, 1, (_) => pintada = true);
      expect(pintada, isFalse, reason: '$tipo ya estaba preparada');
    }
  });

  test('la caca dorada es la normal en oro', () async {
    /// Color medio de los píxeles opacos de la textura
    Future<(double, double, double)> media(ui.Image img) async {
      final datos = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      var r = 0.0, g = 0.0, b = 0.0, n = 0;
      for (var i = 0; i < datos.lengthInBytes; i += 4) {
        if (datos.getUint8(i + 3) < 250) continue;
        r += datos.getUint8(i);
        g += datos.getUint8(i + 1);
        b += datos.getUint8(i + 2);
        n++;
      }
      return (r / n, g / n, b / n);
    }

    final (rn, gn, _) = await media((await objeto(CatchItemType.poop)).cachedImage!);
    final (rd, gd, bd) = await media((await objeto(CatchItemType.goldenPoop)).cachedImage!);
    expect(gd, greaterThan(gn + 40)); // amarilla, no marrón
    expect(rd, greaterThan(rn));
    expect(rd, greaterThan(bd + 80));
  });
}
