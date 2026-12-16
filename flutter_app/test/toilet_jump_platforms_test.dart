import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_toilet_jump.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/sprite_rasterizer.dart';
import 'package:kkpenco/screens/juanito_mode_screen.dart';

/// Plataformas de Toilet Jump: se hunden un poco al aterrizar, la frágil se
/// parte en dos trozos que caen (sin rebote) y luego desaparece, los objetos
/// de encima se animan, las texturas se preparan al cargar y caben enteras, y
/// todo se pinta sin desequilibrar el lienzo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => JuanitoModeScreen.isMuted = true); // sin audio en los tests
  tearDown(() {
    JuanitoModeScreen.isMuted = false;
    SpriteCache.clear();
  });

  /// Juego sin montar; con [tamano], las plataformas enteras pueden moverse
  ToiletJumpFlameGame juego({bool tamano = true}) {
    final g = ToiletJumpFlameGame(
      equippedSkin: '💩',
      hasInitialSpring: false,
      hasInitialSoapShield: false,
      activeBuffCategory: null,
      onGameOver: (_, _) {},
      onScoreChanged: (_) {},
      onLevelChanged: (_) {},
    )
      ..cameraComponent = CameraComponent()
      ..world = World();
    if (tamano) g.onGameResize(Vector2(360, 640));
    return g;
  }

  Future<JumpPlatform> plataforma(ToiletJumpFlameGame g, PlatformType tipo, {ItemType item = ItemType.none}) async {
    final p = JumpPlatform(xPos: 100, yPos: 300, type: tipo, item: item)..game = g;
    await p.onLoad();
    return p;
  }

  JumpingPoop cayendoSobre(JumpPlatform p) => JumpingPoop(skin: '💩', startJetpack: false, startSuperJump: false)
    ..position = Vector2(p.position.x + 27, p.position.y - 10)
    ..velocityY = 200;

  /// Píxeles de la plataforma pintada en (10, 40) de un lienzo de 80 x 70
  Future<List<int>> pixeles(JumpPlatform p) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..translate(10, 40);
    p.render(canvas);
    expect(canvas.getSaveCount(), 1);
    final img = await recorder.endRecording().toImage(80, 70);
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List().toList();
  }

  test('al aterrizar se hunde, rebota un poco y se queda quieta', () {
    expect(JumpPlatform.landDip(0), 3);
    var minimo = 0.0;
    for (var t = 0.0; t < 0.3; t += 0.005) {
      final d = JumpPlatform.landDip(t);
      if (d < minimo) minimo = d;
    }
    expect(minimo, inExclusiveRange(-1.5, 0)); // rebote leve hacia arriba
    expect(JumpPlatform.landDip(0.5).abs(), lessThan(0.01));
  });

  test('aterrizar rebota al jugador y hunde la plataforma un momento', () async {
    final p = await plataforma(juego(), PlatformType.normal);
    final quieta = await pixeles(p);
    final jugador = cayendoSobre(p);
    p.onCollisionStart({}, jugador);
    expect(jugador.velocityY, -280);
    expect(await pixeles(p), isNot(quieta), reason: 'hundida');
    p.update(0.6);
    expect(await pixeles(p), quieta, reason: 'otra vez quieta');
  });

  test('la frágil se parte sin rebote, sus trozos caen y luego desaparece', () async {
    // Sin tamaño, Flame no intenta cargarla al añadirla a un padre sin juego
    final p = await plataforma(juego(tamano: false), PlatformType.fragile);
    final padre = Component()..add(p);
    final jugador = cayendoSobre(p);
    p.onCollisionStart({}, jugador);
    expect(p.broken, isTrue);
    expect(jugador.velocityY, 200, reason: 'no rebota');
    expect(jugador.availableDoubleJumps, 1);
    expect(p.parent, padre, reason: 'no desaparece de golpe');

    // Rota, ni rebota ni repone el doble salto si vuelve a caer encima
    jugador.availableDoubleJumps = 0;
    p.onCollisionStart({}, jugador);
    expect(jugador.velocityY, 200);
    expect(jugador.availableDoubleJumps, 0);

    final antes = await pixeles(p);
    p.update(JumpPlatform.breakDuration / 3);
    expect(await pixeles(p), isNot(antes), reason: 'los trozos caen');
    p.update(JumpPlatform.breakDuration);
    expect(p.parent, isNull);
  });

  test('el jetpack flota y el globo se mece', () async {
    final g = juego();
    for (final item in [ItemType.jetpack, ItemType.balloon]) {
      final p = await plataforma(g, PlatformType.normal, item: item);
      final antes = await pixeles(p);
      expect(await pixeles(p), antes);
      p.update(0.2);
      expect(await pixeles(p), isNot(antes), reason: '$item');
    }
  });

  test('el muelle pisado se ve encogido, se estira y luego desaparece', () async {
    final g = juego();
    final muelle = await plataforma(g, PlatformType.normal, item: ItemType.spring);
    final sola = await plataforma(g, PlatformType.normal);
    final jugador = cayendoSobre(muelle);
    muelle.onCollisionStart({}, jugador);
    sola.onCollisionStart({}, cayendoSobre(sola));
    expect(jugador.velocityY, -480);
    expect(muelle.itemUsed, isTrue);
    // Las dos se hunden igual: lo que cambia es el muelle, que sigue ahí
    final encogido = await pixeles(muelle);
    expect(encogido, isNot(await pixeles(sola)), reason: 'se ve el muelle');
    muelle.update(0.1);
    sola.update(0.1);
    expect(await pixeles(muelle), isNot(await pixeles(sola)), reason: 'estirándose');
    muelle.update(1);
    sola.update(1);
    expect(await pixeles(muelle), await pixeles(sola), reason: 'ya no está');
  });

  test('todas las plataformas y objetos se pintan, también rotas', () async {
    final g = juego();
    for (final tipo in PlatformType.values) {
      for (final item in ItemType.values) {
        final p = await plataforma(g, tipo, item: item);
        await pixeles(p);
        p.broken = true;
        await pixeles(p);
      }
    }
  });

  test('al cargar se preparan las texturas, que caben enteras', () async {
    await JumpPlatform.preload();
    final claves = [
      for (final tipo in PlatformType.values) 'jump_platform|${tipo.name}',
      for (final item in ItemType.values)
        if (item != ItemType.none) 'jump_item|${item.name}',
    ];
    for (final clave in claves) {
      var pintada = false;
      final img = await SpriteCache.getOrCreate(clave, 1, 1, (_) => pintada = true);
      expect(pintada, isFalse, reason: '$clave ya estaba preparada');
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
      expect(maxBorde, lessThanOrEqualTo(8), reason: clave);
    }
  });
}
