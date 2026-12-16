import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/screens/juanito_mode/flame_games/flame_poop_invaders.dart';

/// Detalles de Poop Invaders: el aura del jefe de fuego se cierra por debajo
/// del cuerpo, el power-up se coge donde se ve la caja y los núcleos del
/// Virus Supremo ni tapan su barra de vida ni pasan por delante al ir por
/// detrás.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const margen = 40.0;
  const fondo = Color(0xFF030712);

  // Pinta [jefe] sobre fondo oscuro, desplazado [margen] (la barra de vida
  // queda por encima de su caja)
  Future<ByteData> pintar(InvaderEnemy jefe) async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(const Rect.fromLTWH(0, 0, 160, 160), Paint()..color = fondo);
    c.translate(margen, margen);
    jefe.render(c);
    final img = await rec.endRecording().toImage(160, 160);
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  }

  Color pixel(ByteData d, double x, double y) {
    final i = ((margen + y).round() * 160 + (margen + x).round()) * 4;
    return Color.fromARGB(255, d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2));
  }

  int r(Color c) => (c.r * 255).round();
  int g(Color c) => (c.g * 255).round();
  int b(Color c) => (c.b * 255).round();

  test('el aura de fuego llega por debajo del cuerpo', () async {
    final jefe = InvaderEnemy(type: 'boss', maxHp: 30, bossType: 'fire', visualType: 'poop');
    final half = jefe.size.x / 2;
    for (final t in [0.0, 0.4, 1.3]) {
      jefe.time = t;
      final d = await pintar(jefe);
      // Bajo el centro, a 0,78 del radio: por debajo del cuerpo (que acaba a
      // ~0,7) y aún dentro de la llama. Antes se cortaba recta en el centro
      final c = pixel(d, half, half + half * 0.78);
      expect(r(c), greaterThan(150), reason: 't=$t: $c');
      expect(b(c), lessThan(90), reason: 't=$t: $c');
    }
  });

  test('el hitbox del power-up cubre la caja que se ve (32 px)', () {
    for (final tipo in ['triple', 'burst', 'shield', 'life']) {
      final p = PowerupItem(type: tipo);
      final hitbox = p.children.whereType<CircleHitbox>().single;
      expect(hitbox.radius, 16);
      expect(p.size.x, 32);
      // Cubre el componente entero, centrado en la caja
      expect(hitbox.position, Vector2.zero());
      expect(hitbox.size, p.size);
    }
  });

  test('los núcleos del virus no llegan a la barra de vida', () async {
    final virus = InvaderEnemy(type: 'boss', maxHp: 80, bossType: 'virus', visualType: 'poop');
    virus.bossAttackTimer = 1.8; // núcleo cargado del todo: el más grande
    final half = virus.size.x / 2;
    const nucleos = [
      Color(0xFFFF6D00), Color(0xFFFFEB3B), // fuego
      Color(0xFF00B8D4), Colors.white, // rayo
      Color(0xFF00C853), Color(0xFFCCFF90), // ácido
    ];
    bool esNucleo(Color c) => nucleos.any((n) => max(max((r(c) - r(n)).abs(), (g(c) - g(n)).abs()), (b(c) - b(n)).abs()) < 40);
    // Una vuelta entera de la órbita (2π / 0,9 s)
    for (double t = 0; t < 7.0; t += 0.25) {
      virus.time = t;
      final d = await pintar(virus);
      // La barra (6 px centrados 62 px sobre el centro: de -65 a -59) y 2 px
      // por debajo
      for (double dy = -65; dy <= -57; dy++) {
        for (double dx = -42; dx <= 42; dx++) {
          final c = pixel(d, half + dx, half + dy);
          expect(esNucleo(c), isFalse, reason: 't=$t en ($dx, $dy): $c');
        }
      }
    }
  });

  test('los núcleos pasan por detrás del virus arriba y por delante abajo', () async {
    final virus = InvaderEnemy(type: 'boss', maxHp: 80, bossType: 'virus', visualType: 'poop');
    await virus.onLoad(); // pinchos y cuerpo (con la corona)
    final half = virus.size.x / 2;
    // El núcleo del rayo (el 2.º) en lo alto: ángulo -π/2, tapado por la corona
    virus.time = (2 * pi / 3 + pi / 2) / 0.9;
    var c = pixel(await pintar(virus), half, half - half * InvaderEnemy.coreOrbitY);
    expect(b(c), lessThan(110), reason: 'arriba se ve la corona dorada, no el núcleo: $c');
    // Abajo (π/2): se ve el núcleo blanco y cian (nada lo tapa: comprueba
    // que se pinta; el orden lo distingue la comprobación de arriba)
    virus.time = (2 * pi / 3 - pi / 2) / 0.9;
    c = pixel(await pintar(virus), half, half + half * InvaderEnemy.coreOrbitY);
    expect(b(c), greaterThan(180), reason: 'abajo se ve el núcleo: $c');
  });
}
