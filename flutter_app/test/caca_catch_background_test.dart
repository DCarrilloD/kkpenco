import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_caca_catch.dart';

/// Fondo de Caca Catch: cada nivel y la fiebre tienen su cielo, la capa
/// grabada se rehace solo al cambiar de nivel, de fiebre o de tamaño (y no
/// queda sin liberar) y los destellos titilan.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  test('cada nivel y la fiebre tienen su cielo', () {
    final cielos = {
      for (final nivel in [1, 2, 3, 4]) BackgroundComponent.skyColors(nivel, false),
      BackgroundComponent.skyColors(2, true),
    };
    expect(cielos, hasLength(5));
    expect(BackgroundComponent.skyColors(7, false), BackgroundComponent.skyColors(4, false));
  });

  test('la capa se rehace solo al cambiar de nivel, de fiebre o de tamaño, y se libera', () {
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

    final g = juego()..onGameResize(Vector2(360, 640));
    final fondo = BackgroundComponent()..game = g;
    void frame() {
      fondo.update(1 / 60);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      fondo.render(canvas);
      expect(canvas.getSaveCount(), 1);
      recorder.endRecording().dispose();
    }

    frame();
    expect(vivas, hasLength(1));
    final primera = {...vivas};
    for (var f = 0; f < 60; f++) {
      frame(); // los destellos titilan sin rehacer la capa
    }
    expect(vivas, primera);

    for (final cambio in <void Function()>[
      () => g.level = 2,
      () => g.isFeverMode = true,
      () => g.onGameResize(Vector2(411, 891)),
    ]) {
      final antes = {...vivas};
      cambio();
      frame();
      expect(vivas, hasLength(1));
      expect(vivas.intersection(antes), isEmpty, reason: 'la anterior se libera');
    }

    fondo.onRemove();
    expect(vivas, isEmpty);
  });

  test('los destellos titilan con el tiempo del juego', () async {
    final g = juego()..onGameResize(Vector2(120, 200));
    final fondo = BackgroundComponent()..game = g;
    Future<List<int>> pixeles() async {
      final recorder = ui.PictureRecorder();
      fondo.render(ui.Canvas(recorder));
      final img = await recorder.endRecording().toImage(120, 200);
      return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List().toList();
    }

    final antes = await pixeles();
    expect(await pixeles(), antes);
    fondo.update(0.3);
    expect(await pixeles(), isNot(antes));
    fondo.onRemove();
  });
}
