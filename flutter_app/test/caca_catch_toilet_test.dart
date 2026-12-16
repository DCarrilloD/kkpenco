import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_caca_catch.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';
import 'package:kkpenco/screens/juanito_mode_screen.dart';

/// Váter de Caca Catch: rebota y pone cara contenta al tragar algo bueno, de
/// dolor (con destello rojo) al hacerse daño, destello blanco si el escudo
/// para el golpe, parpadea, se inclina al moverse y se pinta en todos los
/// estados sin desequilibrar el lienzo.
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
}
