import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_caca_catch.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';
import 'package:kkpenco/screens/juanito_mode_screen.dart';

/// Váter de Caca Catch: rebota y pone cara contenta al tragar algo bueno, de
/// dolor (con destello rojo) al hacerse daño, destello blanco si el escudo
/// para el golpe, parpadea, se inclina al moverse sin que el agua se salga
/// del hitbox, lo bueno se hunde en el agua y se pinta en todos los estados
/// sin desequilibrar el lienzo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => JuanitoModeScreen.isMuted = true); // sin audio en los tests
  tearDown(() {
    JuanitoModeScreen.isMuted = false;
    SpriteCache.clear();
  });

  CacaCatchFlameGame juego() => CacaCatchFlameGame(
        equippedSkin: '💩',
        hasImprovedMagnet: false,
        hasInitialSoapShield: false,
        hasExtraLife: false,
        hasFeverMagnet: false,
        activeBuffCategory: null,
        onGameOver: (_) {},
        onAddKcoins: (_) {},
        onScoreChanged: (_) {},
        onLivesChanged: (_) {},
        onFeverChanged: (_, _) {},
      );

  test('al tragar se aplasta, rebota un poco y vuelve a su tamaño', () {
    final (x0, y0) = ToiletPlayer.gulp(0);
    expect(y0, lessThan(0.9));
    expect(x0, greaterThan(1.05));
    var maxY = 0.0;
    for (var t = 0.0; t < 0.5; t += 0.01) {
      final (_, y) = ToiletPlayer.gulp(t);
      if (y > maxY) maxY = y;
    }
    expect(maxY, inExclusiveRange(1.0, 1.1)); // el rebote, leve
    final (x1, y1) = ToiletPlayer.gulp(1.0);
    expect(x1, closeTo(1, 0.001));
    expect(y1, closeTo(1, 0.001));
  });

  test('cara contenta, de dolor y destellos duran un instante', () {
    final t = ToiletPlayer(hasShield: false)..celebrate();
    expect(t.isHappy, isTrue);
    t.tickAnimation(ToiletPlayer.happyDuration + 0.01);
    expect(t.isHappy, isFalse);

    t
      ..celebrate()
      ..hurt(); // el daño corta la alegría
    expect(t.isHurt, isTrue);
    expect(t.isHappy, isFalse);
    expect(t.isFlashing, isTrue);
    t.tickAnimation(ToiletPlayer.flashDuration + 0.01);
    expect(t.isFlashing, isFalse);
    expect(t.isHurt, isTrue);
    t.tickAnimation(ToiletPlayer.hurtDuration);
    expect(t.isHurt, isFalse);

    t.startHitFlash();
    expect(t.isFlashing, isTrue);
    expect(t.isHurt, isFalse);
  });

  test('se inclina hacia donde se mueve, hasta un tope, y se endereza al parar', () {
    final t = ToiletPlayer(hasShield: false)..position = Vector2(100, 500);
    t.tickAnimation(1 / 60);
    expect(t.tilt, 0);
    for (var f = 0; f < 30; f++) {
      t.position.x += 10; // 600 px/s a la derecha
      t.tickAnimation(1 / 60);
    }
    expect(t.tilt, closeTo(ToiletPlayer.maxTilt, 0.01));
    for (var f = 0; f < 30; f++) {
      t.position.x -= 10;
      t.tickAnimation(1 / 60);
    }
    expect(t.tilt, closeTo(-ToiletPlayer.maxTilt, 0.01));
    for (var f = 0; f < 60; f++) {
      t.tickAnimation(1 / 60);
    }
    expect(t.tilt.abs(), lessThan(0.01));
  });

  test('el juego le avisa de lo que traga', () {
    final g = juego();
    final t = ToiletPlayer(hasShield: true)..game = g;
    g.toilet = t;
    FallingItem cae(CatchItemType tipo) => FallingItem(type: tipo, speed: 100, skin: '💩')..position = Vector2(50, 50);

    g.handleItemCaught(cae(CatchItemType.bacteria)); // lo para el escudo
    expect(t.hasShield, isFalse);
    expect(t.isFlashing, isTrue);
    expect(t.isHurt, isFalse);

    g.handleItemCaught(cae(CatchItemType.poop));
    expect(t.isHappy, isTrue);

    g.handleItemCaught(cae(CatchItemType.chlorineBomb));
    expect(t.isHurt, isTrue);
    expect(g.lives, 2);
  });

  test('se pinta en todos los estados, con auras, sin desequilibrar el lienzo', () async {
    final g = juego()
      ..isFeverMode = true
      ..isSodaFrenzy = true;
    final t = ToiletPlayer(hasShield: true)..game = g;
    await t.onLoad();
    void pintar(String estado) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      t.render(canvas);
      expect(canvas.getSaveCount(), 1, reason: estado);
      recorder.endRecording().dispose();
    }

    pintar('normal');
    t.tickAnimation(2.05);
    expect(t.isBlinking, isTrue);
    pintar('parpadeo');
    t.celebrate();
    pintar('contento');
    t.hurt();
    pintar('dolor');
    t.tickAnimation(0.7);
    t.startHitFlash();
    pintar('escudo');
  });

  test('la textura del váter cabe entera', () async {
    final t = ToiletPlayer(hasShield: false);
    await t.onLoad();
    final img = t.cachedToiletImage!;
    final datos = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    var maxBorde = 0;
    final borde = [
      for (var x = 0; x < img.width; x++) ...[(x, 0), (x, img.height - 1)],
      for (var y = 0; y < img.height; y++) ...[(0, y), (img.width - 1, y)],
    ];
    for (final (x, y) in borde) {
      final a = datos.getUint8((y * img.width + x) * 4 + 3);
      if (a > maxBorde) maxBorde = a;
    }
    expect(maxBorde, lessThanOrEqualTo(8));
  });

  test('lo bueno se hunde en el agua y luego desaparece; lo malo, al momento', () {
    final g = juego();
    final t = ToiletPlayer(hasShield: false)
      ..game = g
      ..position = Vector2(100, 500);
    g.toilet = t;
    final padre = Component();
    FallingItem cae(CatchItemType tipo) => FallingItem(type: tipo, speed: 100, skin: '💩')
      ..game = g
      ..position = Vector2(100, 458);
    final caca = cae(CatchItemType.poop);
    final bomba = cae(CatchItemType.chlorineBomb);
    padre.addAll([caca, bomba]);

    g.handleItemCaught(caca);
    expect(g.score, 10, reason: 'puntúa al momento');
    expect(caca.isSwallowed, isTrue);
    expect(caca.parent, padre);
    caca.update(FallingItem.swallowDuration / 2);
    // Baja hacia el agua (21 px sobre el centro del váter), sin pasarse
    expect(caca.position.y, inExclusiveRange(458, 479));
    expect(caca.position.x, 100);
    caca.update(FallingItem.swallowDuration);
    expect(caca.parent, isNull);

    g.handleItemCaught(bomba);
    expect(bomba.isSwallowed, isFalse);
    expect(bomba.parent, isNull);
  });

  /// Pinta el váter en un lienzo de 140 con su esquina en (40, 60)
  Future<ByteData> pintado(ToiletPlayer t) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..translate(40, 60);
    t.render(canvas);
    final img = await recorder.endRecording().toImage(140, 140);
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  }

  test('el agua queda sobre el hitbox aunque se incline y rebote', () async {
    final g = juego();
    final t = ToiletPlayer(hasShield: false)
      ..game = g
      ..position = Vector2(100, 500);
    await t.onLoad();

    /// Centro de los píxeles del color del agua, en coordenadas del váter
    Future<ui.Offset> agua() async {
      final datos = await pintado(t);
      var sx = 0.0, sy = 0.0, n = 0;
      for (var i = 0; i < datos.lengthInBytes; i += 4) {
        if ((datos.getUint8(i) - 0x0E).abs() > 10 ||
            (datos.getUint8(i + 1) - 0x74).abs() > 10 ||
            (datos.getUint8(i + 2) - 0x90).abs() > 10) {
          continue;
        }
        sx += (i ~/ 4) % 140;
        sy += (i ~/ 4) ~/ 140;
        n++;
      }
      expect(n, greaterThan(100));
      return ui.Offset(sx / n - 40, sy / n - 60);
    }

    // Hitbox: 44 x 20 desde (8, 0), en el váter de 60 x 60
    const hitbox = ui.Rect.fromLTWH(8, 0, 44, 20);
    expect(hitbox.contains(await agua()), isTrue, reason: 'quieto');
    for (final paso in [10.0, -10.0]) {
      for (var f = 0; f < 30; f++) {
        t.position.x += paso;
        t.tickAnimation(1 / 60);
      }
      expect(t.tilt.abs(), closeTo(ToiletPlayer.maxTilt, 0.01));
      t.celebrate(); // y aplastado por el rebote
      final c = await agua();
      expect(hitbox.contains(c), isTrue, reason: 'inclinado ($paso) y aplastado: $c');
    }
  });

  test('el destello es rojo al hacerse daño y blanco si el escudo para el golpe', () async {
    final g = juego();
    final t = ToiletPlayer(hasShield: false)..game = g;
    await t.onLoad();

    /// Color medio de los píxeles opacos
    Future<(double, double, double)> media() async {
      final datos = await pintado(t);
      var r = 0.0, v = 0.0, b = 0.0, n = 0;
      for (var i = 0; i < datos.lengthInBytes; i += 4) {
        if (datos.getUint8(i + 3) < 250) continue;
        r += datos.getUint8(i);
        v += datos.getUint8(i + 1);
        b += datos.getUint8(i + 2);
        n++;
      }
      return (r / n, v / n, b / n);
    }

    final (rn, vn, bn) = await media();
    t.hurt();
    final (rr, _, br) = await media();
    t.tickAnimation(1); // se le pasa todo
    t.startHitFlash();
    final (rb, vb, bb) = await media();
    expect(rr - br, greaterThan(rn - bn + 60), reason: 'rojizo');
    expect((rb + vb + bb) / 3, greaterThan((rn + vn + bn) / 3 + 10), reason: 'más claro');
    expect((rb - bb).abs(), lessThan(15), reason: 'neutro, ni rojizo ni azulado');
  });
}
