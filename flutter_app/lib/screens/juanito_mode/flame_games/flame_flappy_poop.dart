import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import '../shared_game_components.dart' show PoopSkinDrawer, GameAudio, FloatingTextComponent;
import '../../../models/achievement.dart';
import '../game_palette.dart';
import 'sprite_rasterizer.dart';

class FlappyPoopFlameGame extends FlameGame with TapCallbacks, HasCollisionDetection {
  final String equippedSkin;
  final bool hasInitialSoapShield;
  final bool hasLifeInsurance;
  final AchievementCategory? activeBuffCategory;
  
  final void Function(int) onGameOver;
  final void Function(int) onAddKcoins;
  final void Function(int) onScoreChanged;
  final void Function(int) onLevelChanged;

  late PoopPlayer player;
  late ParallaxBackground background;
  
  int score = 0;
  int level = 1;
  double pipeSpeed = 160.0;
  double distanceSinceLastPipe = 0.0;
  double pipeSpawnDistance = 220.0; // Distancia entre tuberías

  FlappyPoopFlameGame({
    required this.equippedSkin,
    required this.hasInitialSoapShield,
    required this.hasLifeInsurance,
    required this.activeBuffCategory,
    required this.onGameOver,
    required this.onAddKcoins,
    required this.onScoreChanged,
    required this.onLevelChanged,
  });

  @override
  Future<void> onLoad() async {
    super.onLoad();

    // Añadir fondo
    background = ParallaxBackground();
    add(background);

    // Tubería inicial. El spawner dinámico coloca las siguientes en size.x + 50,
    // así que el acumulador arranca en -50 para que la separación sea exactamente
    // pipeSpawnDistance también entre la inicial y la primera dinámica.
    _spawnPipe(size.x + 100);
    distanceSinceLastPipe = -50.0;

    // Añadir jugador
    bool hasShield = hasInitialSoapShield || hasLifeInsurance || activeBuffCategory == AchievementCategory.games;
    player = PoopPlayer(skin: equippedSkin, hasShield: hasShield);
    player.position = Vector2(115.0, 200.0);
    add(player);
  }

  @override
  void update(double dt) {
    super.update(dt);
    
    // Control de nivel
    int newLevel = 1 + (score ~/ 8);
    if (newLevel != level) {
      level = newLevel;
      onLevelChanged(level);
      pipeSpeed = 160.0 + (level * 20.0);
    }

    // Spawner de tuberías
    distanceSinceLastPipe += pipeSpeed * dt;
    if (distanceSinceLastPipe > pipeSpawnDistance) {
      _spawnPipe(size.x + 50);
      distanceSinceLastPipe = 0;
    }
  }

  // Un solo generador para toda la partida (REN-4)
  final Random _rand = Random();

  void _spawnPipe(double xPos) {
    final gapY = 80.0 + _rand.nextDouble() * (size.y - 250.0).clamp(100.0, 300.0);

    final pipe = PipePair(
      gapY: gapY,
      gapHeight: 125.0,
      hasStar: _rand.nextDouble() < 0.40,
    );
    pipe.position = Vector2(xPos, 0);
    add(pipe);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (!paused) {
      player.jump();
      GameAudio.play('jump.wav', volume: 0.5);
    }
  }

  void handleScore() {
    score++;
    onScoreChanged(score);
    addFloatingText("+1", player.position.clone()..add(Vector2(20, 0)), Colors.deepPurpleAccent, size: 18);
  }

  void handleStar() {
    onAddKcoins(5);
    addFloatingText("+5 K\$", player.position.clone(), Colors.amber, size: 16);
  }

  void triggerGameOver() {
    pauseEngine();
    onGameOver(score);
  }

  void addFloatingText(String text, Vector2 pos, Color color, {double size = 14.0}) {
    add(FloatingTextComponent(text: text, color: color, fontSize: size)..position = pos);
  }
}

// --- COMPONENTES ---

class ParallaxBackground extends PositionComponent with HasGameReference<FlappyPoopFlameGame> {
  double bgX = 0;

  // Tiempo acumulado con dt para el parpadeo de estrellas (pausa-safe, sin
  // leer el reloj del sistema por frame)
  double _twinkleTime = 0;

  // Gradiente, rejilla y las dos capas de ciudad solo cambian con el nivel (o
  // el tamaño): se graban en Pictures y se regeneran entonces, no en cada frame.
  ui.Picture? _staticLayer;
  ui.Picture? _farCity;
  ui.Picture? _nearCity;
  int _builtLevel = -1;
  double _builtWidth = 0;
  double _builtHeight = 0;

  // Desplazamiento de la ciudad lejana y de la cercana (parallax)
  double _farX = 0;
  double _nearX = 0;

  @override
  void update(double dt) {
    super.update(dt);
    bgX = (bgX - 25.0 * dt) % game.size.x;
    _farX = (_farX - 8.0 * dt) % game.size.x;
    _nearX = (_nearX - 18.0 * dt) % game.size.x;
    _twinkleTime += dt;
  }

  @override
  void onRemove() {
    _staticLayer?.dispose();
    _farCity?.dispose();
    _nearCity?.dispose();
    _staticLayer = _farCity = _nearCity = null;
    super.onRemove();
  }

  void _rebuildStaticLayer() {
    _staticLayer?.dispose();
    _farCity?.dispose();
    _nearCity?.dispose();
    _builtLevel = game.level;
    _builtWidth = game.size.x;
    _builtHeight = game.size.y;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 1. Gradiente de fondo según el nivel
    Color skyTop;
    Color skyBottom;
    if (game.level == 1) {
      skyTop = Colors.blue[900]!;
      skyBottom = Colors.lightBlue[400]!;
    } else if (game.level == 2) {
      skyTop = const Color(0xFF1E1B4B);
      skyBottom = const Color(0xFFD97706);
    } else if (game.level == 3) {
      skyTop = const Color(0xFF030712);
      skyBottom = const Color(0xFF4C1D95);
    } else {
      skyTop = const Color(0xFF450A0A);
      skyBottom = const Color(0xFF0F172A);
    }

    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, game.size.y), [skyTop, skyBottom]);
    canvas.drawRect(Rect.fromLTWH(0, 0, game.size.x, game.size.y), bgPaint);

    // 2. Malla/Grid de fondo
    final gridPaint = Paint()..color = Colors.white.withAlpha(12)..strokeWidth = 0.5;
    for (double i = 0; i < game.size.x; i += 40) {
      canvas.drawLine(Offset(i, 0), Offset(i, game.size.y), gridPaint);
    }
    for (double j = 0; j < game.size.y; j += 40) {
      canvas.drawLine(Offset(0, j), Offset(game.size.x, j), gridPaint);
    }

    _staticLayer = recorder.endRecording();

    // 3. Ciudad en dos capas teñidas con el cielo del nivel: la lejana, más
    //    clara y con pocas luces; la cercana, oscura y con ventanas
    _farCity = buildCity(game.size.x, game.size.y,
        seed: 7,
        minH: 0.18,
        maxH: 0.34,
        color: Color.lerp(Color.lerp(skyTop, skyBottom, 0.6)!, Colors.black, 0.3)!,
        windowColor: GamePalette.cityWindow.withAlpha(70));
    _nearCity = buildCity(game.size.x, game.size.y,
        seed: 11, minH: 0.1, maxH: 0.24, color: Color.lerp(skyTop, Colors.black, 0.45)!, windowColor: GamePalette.cityWindow);
  }

  /// Una capa de ciudad de [width] × [height]: edificios de alto al azar
  /// (entre [minH] y [maxH] de la pantalla, alguno con antena) que cubren
  /// todo el ancho, con el último ajustado para que el mosaico empalme sin
  /// costura, y ventanas encendidas al azar si hay [windowColor]. Con la
  /// misma [seed] sale siempre la misma ciudad.
  static ui.Picture buildCity(double width, double height,
      {required int seed, required double minH, required double maxH, required Color color, Color? windowColor}) {
    final r = Random(seed);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final body = Paint()..color = color;
    final lit = windowColor == null ? null : (Paint()..color = windowColor);
    double x = 0;
    while (x < width) {
      double bw = (22 + r.nextDouble() * 26).roundToDouble();
      if (width - x - bw < 22) bw = width - x; // el último llega justo al borde
      final top = (height * (1 - minH - r.nextDouble() * (maxH - minH))).roundToDouble();
      // +0,5: se solapa con el siguiente para que no asome el cielo entre los dos
      canvas.drawRect(Rect.fromLTRB(x, top, x + bw + 0.5, height), body);
      if (r.nextDouble() < 0.3) canvas.drawRect(Rect.fromLTWH(x + (bw * 0.45).roundToDouble(), top - 8, 2, 8), body);
      if (lit != null) {
        for (double wy = top + 6; wy < height - 8; wy += 9) {
          for (double wx = x + 4; wx < x + bw - 6; wx += 7) {
            if (r.nextDouble() < 0.3) canvas.drawRect(Rect.fromLTWH(wx, wy, 3, 4), lit);
          }
        }
      }
      x += bw;
    }
    return recorder.endRecording();
  }

  // Una capa repetida dos veces, desplazada [x] (entre 0 y el ancho)
  void _drawTiled(Canvas canvas, ui.Picture layer, double x) {
    canvas.save();
    canvas.translate(x - game.size.x, 0);
    canvas.drawPicture(layer);
    canvas.translate(game.size.x, 0);
    canvas.drawPicture(layer);
    canvas.restore();
  }

  @override
  void render(Canvas canvas) {
    if (_staticLayer == null || _builtLevel != game.level || _builtWidth != game.size.x || _builtHeight != game.size.y) {
      _rebuildStaticLayer();
    }
    canvas.drawPicture(_staticLayer!);

    // Estrellas lejanas
    for (int i = 0; i < _stars.length; i++) {
      final (fx, fy, size) = _stars[i];
      double sx = (fx * game.size.x + bgX * 0.2) % game.size.x;
      double sy = fy * game.size.y;
      double opacity = 0.2 + 0.8 * sin(_twinkleTime * 3.0 + i).abs();
      _starPaint.color = Colors.white.withAlpha((opacity * 255).toInt());
      canvas.drawCircle(Offset(sx, sy), size, _starPaint);
    }

    // Nubes con parallax
    for (int i = 0; i < 3; i++) {
      double cloudX = (bgX + (i * game.size.x / 1.5)) % (game.size.x + 120) - 60;
      double cloudY = 50.0 + (i * 40) % 100;
      canvas.drawCircle(Offset(cloudX, cloudY), 24, _cloudPaint);
      canvas.drawCircle(Offset(cloudX + 14, cloudY - 4), 20, _cloudPaint);
      canvas.drawCircle(Offset(cloudX - 14, cloudY - 4), 20, _cloudPaint);
    }

    // Ciudad, delante de estrellas y nubes
    _drawTiled(canvas, _farCity!, _farX);
    _drawTiled(canvas, _nearCity!, _nearX);
  }

  // REN-4: antes se creaban un Random(123) y 20 Paint por frame. Las
  // estrellas salen de la misma semilla (mismo cielo), calculadas una vez:
  // (x e y como fracción de la pantalla, radio)
  static final List<(double, double, double)> _stars = () {
    final r = Random(123);
    return List.generate(20, (_) => (r.nextDouble(), r.nextDouble(), 0.5 + r.nextDouble() * 1.0));
  }();
  static final Paint _starPaint = Paint();
  static final Paint _cloudPaint = Paint()..color = Colors.white.withAlpha(22);
}

class PoopPlayer extends PositionComponent with HasGameReference<FlappyPoopFlameGame>, CollisionCallbacks {
  final String skin;
  bool hasShield;
  
  double velocityY = 0;
  double gravity = 600.0;
  double jumpForce = -300.0;

  ui.Image? cachedPoopImage;
  // La misma caca con los ojos cerrados, para el parpadeo
  ui.Image? cachedBlinkImage;
  // Ala derecha con el hombro en [_wingAnchor]; la izquierda es su reflejo
  ui.Image? cachedWingImage;

  // --- Animación: reloj propio acumulado con dt, así se para con la pausa ---
  double _time = 0;
  // Segundos desde el último aleteo (grande al empezar: sin estirón inicial)
  double _sinceJump = 10;
  double _blinkIn = 2.0; // hasta el próximo parpadeo
  double _blinkLeft = 0; // lo que queda con los ojos cerrados
  double _flashLeft = 0; // lo que queda del destello blanco
  static final Random _rng = Random();

  static const double blinkDuration = 0.12;
  static const double flashDuration = 0.15;
  static const double flapDuration = 0.22;

  bool get isBlinking => _blinkLeft > 0;
  bool get isFlashing => _flashLeft > 0;

  PoopPlayer({required this.skin, required this.hasShield}) {
    size = Vector2(30, 30);
    anchor = Anchor.center;
    add(CircleHitbox(radius: 14, position: Vector2(1, 1)));
  }

  @override
  Future<void> onLoad() async {
    // Texturas compartidas por skin entre partidas; se liberan al salir del
    // modo. Sin las partes animadas, que se pintan en vivo: en el lienzo de 64
    // caben la corona y el cuerno (hasta ±24 desde el centro)
    cachedPoopImage = await SpriteCache.getOrCreate('flappy_player|$skin', 64, 64, (canvas) {
      PoopSkinDrawer.drawPoop(canvas, const Offset(32, 32), 32.0, skin: skin, withEffects: false);
    });
    cachedBlinkImage = await SpriteCache.getOrCreate('flappy_player|$skin|blink', 64, 64, (canvas) {
      PoopSkinDrawer.drawPoop(canvas, const Offset(32, 32), 32.0, skin: skin, withEffects: false, eyesClosed: true);
    });
    cachedWingImage = await SpriteCache.getOrCreate('flappy_wing', 32, 28, (canvas) {
      canvas.translate(_wingAnchor.dx, _wingAnchor.dy);
      _drawWing(canvas);
    });
  }

  @override
  void onMount() {
    super.onMount();
    if (game.activeBuffCategory == AchievementCategory.locations) gravity *= 0.90;
    if (game.activeBuffCategory == AchievementCategory.stats) jumpForce -= 50.0;
  }

  void jump() {
    velocityY = jumpForce;
    _sinceJump = 0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    tickAnimation(dt);
    
    velocityY += gravity * dt;
    position.y += velocityY * dt;
    
    // Rotación basada en velocidad (clásico Flappy Bird)
    angle = (velocityY * 0.002).clamp(-0.4, 1.1);

    // Límites de pantalla
    if (position.y < 15) {
      position.y = 15;
      velocityY = 0;
    }
    if (position.y > game.size.y - 15) {
      game.triggerGameOver();
    }
  }

  /// Avanza las animaciones (aleteo, estirón, parpadeo y destello). No usa
  /// el juego, así se puede probar sola.
  void tickAnimation(double dt) {
    _time += dt;
    _sinceJump += dt;
    if (_flashLeft > 0) _flashLeft -= dt;
    if (_blinkLeft > 0) {
      _blinkLeft -= dt;
    } else {
      _blinkIn -= dt;
      if (_blinkIn <= 0) {
        _blinkLeft = blinkDuration;
        _blinkIn = 2.5 + _rng.nextDouble() * 2.0;
      }
    }
  }

  /// Escala (x, y) tras aletear: se estira hacia arriba, vuelve con un leve
  /// rebote (se aplasta un poco) y se queda en (1, 1)
  static (double, double) squashStretch(double sinceJump) {
    final double s = 0.2 * exp(-8 * sinceJump) * cos(18 * sinceJump);
    return (1 - 0.7 * s, 1 + s);
  }

  /// Giro del ala en radianes (positivo: la punta baja). Un aletazo de
  /// [flapDuration] al tocar y, el resto del tiempo, planeo con un leve
  /// temblor
  static double wingAngle(double sinceJump, double time) {
    const double rest = -0.35;
    if (sinceJump < flapDuration) return rest + 0.95 * sin(pi * sinceJump / flapDuration);
    return rest + 0.06 * sin(time * 9);
  }

  void startHitFlash() => _flashLeft = flashDuration;

  // Hombro del ala dentro de su textura y respecto al centro de la caca, y
  // escala del ala (a tamaño completo cada una medía casi lo que el cuerpo)
  static const Offset _wingAnchor = Offset(4, 20);
  static const Offset _wingShoulder = Offset(9, -1);
  static const double _wingScale = 0.8;

  // Ala blanca de tres plumas con contorno; el hombro está en el origen y la
  // punta arriba a la derecha
  static void _drawWing(Canvas canvas) {
    final wing = Path()
      ..moveTo(0, 2)
      ..cubicTo(2, -8, 12, -16, 24, -14)
      ..quadraticBezierTo(26, -8, 19, -6)
      ..quadraticBezierTo(20, -1, 13, 0)
      ..quadraticBezierTo(12, 5, 6, 5)
      ..quadraticBezierTo(2, 6, 0, 2)
      ..close();
    canvas.drawPath(wing, Paint()..color = Colors.white);
    final feather = Paint()
      ..color = const Color(0xFFC7D2E8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(Path()..moveTo(5, 0)..quadraticBezierTo(11, -5, 18, -7), feather);
    canvas.drawPath(Path()..moveTo(4, 3)..quadraticBezierTo(8, 0, 12, -1), feather);
    canvas.drawPath(
        wing,
        Paint()
          ..color = GamePalette.wingOutline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round);
  }

  // Paints fijos compartidos (REN-4: antes se creaban en cada frame)
  static final Paint _shieldPaint = Paint()..color = Colors.blueAccent.withAlpha(70)..style = PaintingStyle.fill;
  static final Paint _shieldBorderPaint = Paint()..color = Colors.blueAccent..style = PaintingStyle.stroke..strokeWidth = 2;
  // Destello al romper el escudo: la caca casi blanca
  static final Paint _flashPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0xDDFFFFFF), BlendMode.srcATop);

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    // Escudo
    if (hasShield) {
      canvas.drawCircle(center, 22, _shieldPaint);
      canvas.drawCircle(center, 22, _shieldBorderPaint);
    }

    final (sx, sy) = squashStretch(_sinceJump);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(sx, sy);

    // Alas detrás del cuerpo
    final wing = cachedWingImage;
    if (wing != null) {
      final double wingTurn = wingAngle(_sinceJump, _time);
      for (final side in const [1.0, -1.0]) {
        canvas.save();
        canvas.scale(side, 1);
        canvas.translate(_wingShoulder.dx, _wingShoulder.dy);
        canvas.rotate(wingTurn);
        canvas.scale(_wingScale);
        SpriteCache.draw(canvas, wing, -_wingAnchor);
        canvas.restore();
      }
    }

    PoopSkinDrawer.drawBackEffects(canvas, Offset.zero, 32.0, skin: skin, time: _time);
    final body = isBlinking ? (cachedBlinkImage ?? cachedPoopImage) : cachedPoopImage;
    if (body != null) {
      SpriteCache.draw(canvas, body, const Offset(-32, -32), isFlashing ? _flashPaint : null);
    } else {
      PoopSkinDrawer.drawPoop(canvas, Offset.zero, 32.0, skin: skin, withEffects: false);
    }
    PoopSkinDrawer.drawFrontEffects(canvas, Offset.zero, 32.0, skin: skin, time: _time);
    canvas.restore();
  }

  void breakShield() {
    hasShield = false;
    startHitFlash();
    game.addFloatingText("¡ESCUDO ROTO!", position.clone()..sub(Vector2(0, 20)), Colors.blue);
    GameAudio.play('hit.wav', volume: 0.8);
    velocityY = 0; // Estabiliza un poco el golpe
  }
}

class PipePair extends PositionComponent with HasGameReference<FlappyPoopFlameGame>, CollisionCallbacks {
  double gapY;
  late final double baseGapY;
  final double gapHeight;
  final bool hasStar;

  bool passed = false;
  bool starCollected = false;
  double time = 0;

  late RectangleHitbox topHitbox;
  late RectangleHitbox bottomHitbox;
  CircleHitbox? starHitbox;

  static const double pipeWidth = 50.0;

  // Estilo de las portadas: verde plano con franja de luz, brillo fino y
  // franja de sombra, y contorno oscuro. Paints compartidos entre todas las
  // tuberías y frames (REN-4)
  static final Paint _pipePaint = Paint()..color = GamePalette.pipeBase;
  static final Paint _pipeLightPaint = Paint()..color = GamePalette.pipeLight;
  static final Paint _pipeShinePaint = Paint()..color = GamePalette.pipeShine;
  static final Paint _pipeShadePaint = Paint()..color = GamePalette.pipeShade;
  static final Paint _rimShadowPaint = Paint()..color = Colors.black.withAlpha(60);
  static const double _rimHeight = 18.0;

  PipePair({required this.gapY, required this.gapHeight, required this.hasStar}) {
    baseGapY = gapY;
    width = pipeWidth;
  }

  @override
  void onMount() {
    super.onMount();
    height = game.size.y;
    
    // Hitboxes
    topHitbox = RectangleHitbox(size: Vector2(width, gapY), position: Vector2.zero());
    bottomHitbox = RectangleHitbox(size: Vector2(width, height - (gapY + gapHeight)), position: Vector2(0, gapY + gapHeight));
    
    add(topHitbox);
    add(bottomHitbox);
    
    if (hasStar) {
      starHitbox = CircleHitbox(radius: 12, position: Vector2(width / 2 - 12, gapY + gapHeight / 2 - 12));
      add(starHitbox!);
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    
    position.x -= game.pipeSpeed * dt;
    
    // Movimiento vertical en niveles altos: oscila alrededor del hueco original
    // de cada tubería (sin(0) = 0, así la transición de nivel no teletransporta huecos)
    if (game.level >= 2) {
      time += dt * (1.2 + game.level * 0.2);
      final amplitude = 20.0 + game.level * 6.0;
      gapY = (baseGapY + sin(time) * amplitude).clamp(40.0, game.size.y - gapHeight - 40.0);
      
      // Actualizar hitboxes
      topHitbox.size.y = gapY;
      bottomHitbox.position.y = gapY + gapHeight;
      bottomHitbox.size.y = height - (gapY + gapHeight);
      
      if (starHitbox != null) {
        starHitbox!.position.y = gapY + gapHeight / 2 - 12;
      }
    }

    if (position.x < -width) {
      removeFromParent();
    }
    
    // Puntuación
    if (!passed && position.x + width < game.player.position.x) {
      passed = true;
      game.handleScore();
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PoopPlayer) {
      // Verificar con qué hitbox chocó usando la posición (rudimentario pero efectivo para esto)
      bool hitStar = false;
      if (starHitbox != null && !starCollected) {
        final starCenter = position.clone()..add(starHitbox!.position)..add(Vector2(12, 12));
        if (other.position.distanceTo(starCenter) < 26.0) {
          hitStar = true;
          starCollected = true;
          // Sin esto, la hitbox invisible de la estrella ya recogida contaría
          // como choque con tubería si se vuelve a tocar
          starHitbox!.removeFromParent();
          starHitbox = null;
          game.handleStar();
        }
      }

      if (!hitStar) { // Chocó con una tubería
        if (other.hasShield) {
          other.breakShield();
          passed = true; // No lo matamos, le damos pase libre para este tubo
          topHitbox.removeFromParent();
          bottomHitbox.removeFromParent();
        } else {
          game.triggerGameOver();
        }
      }
    }
  }

  // REN-4: sombra, contorno y brillo de la estrella también compartidos
  static final Paint _shadowPaint = Paint()..color = Colors.black.withAlpha(50)..style = PaintingStyle.fill;
  static final Paint _strokePaint = Paint()..color = GamePalette.pipeOutline..style = PaintingStyle.stroke..strokeWidth = 2.5;
  static final Paint _starGlowPaint = Paint()
    ..color = Colors.amber.withAlpha(80)
    ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6);

  // Un tramo de tubo (cuerpo o boca): relleno, franjas y contorno
  static void _drawTube(Canvas canvas, Rect r) {
    canvas.drawRect(r, _pipePaint);
    canvas.drawRect(Rect.fromLTWH(r.left + r.width * 0.12, r.top, r.width * 0.16, r.height), _pipeLightPaint);
    canvas.drawRect(Rect.fromLTWH(r.left + r.width * 0.32, r.top, r.width * 0.05, r.height), _pipeShinePaint);
    canvas.drawRect(Rect.fromLTWH(r.right - r.width * 0.22, r.top, r.width * 0.14, r.height), _pipeShadePaint);
    canvas.drawRect(r, _strokePaint);
  }

  @override
  void render(Canvas canvas) {
    // Sombra
    canvas.drawRect(Rect.fromLTWH(5, 0, width, gapY), _shadowPaint);
    canvas.drawRect(Rect.fromLTWH(5, gapY + gapHeight, width, height - (gapY + gapHeight)), _shadowPaint);

    // Tubería superior: cuerpo (su borde de arriba queda fuera de pantalla),
    // banda de sombra sobre la boca y boca
    _drawTube(canvas, Rect.fromLTWH(0, -3, width, gapY - _rimHeight + 3));
    canvas.drawRect(Rect.fromLTWH(1.25, gapY - _rimHeight - 5, width - 2.5, 5), _rimShadowPaint);
    _drawTube(canvas, Rect.fromLTWH(-3, gapY - _rimHeight, width + 6, _rimHeight));

    // Tubería inferior, igual pero al revés
    final bottomTop = gapY + gapHeight;
    _drawTube(canvas, Rect.fromLTWH(0, bottomTop + _rimHeight, width, height - bottomTop - _rimHeight + 3));
    canvas.drawRect(Rect.fromLTWH(1.25, bottomTop + _rimHeight, width - 2.5, 5), _rimShadowPaint);
    _drawTube(canvas, Rect.fromLTWH(-3, bottomTop, width + 6, _rimHeight));

    // Estrella
    if (hasStar && !starCollected) {
      final starCenter = Offset(width / 2, gapY + gapHeight / 2);
      canvas.drawCircle(starCenter, 12, _starGlowPaint);
      EmojiSprites.draw(canvas, '⭐', 20, starCenter);
    }
  }
}
