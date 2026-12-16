import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../game_palette.dart';
import '../shared_game_components.dart' show BacteriaDrawer, PoopBlink, PoopSkinDrawer, GameAudio, FloatingTextComponent;
import '../../../models/achievement.dart';
import 'sprite_rasterizer.dart';

enum PlatformType { normal, moving, fragile, superSpring }
enum ItemType { none, spring, jetpack, balloon }

class ToiletJumpFlameGame extends FlameGame with TapCallbacks, HasCollisionDetection, HorizontalDragDetector {
  final String equippedSkin;
  final bool hasInitialSpring;
  final bool hasInitialSoapShield;
  final AchievementCategory? activeBuffCategory;
  
  final void Function(int, int) onGameOver;
  final void Function(int) onScoreChanged;
  final void Function(int) onLevelChanged;

  late JumpingPoop player;
  late ParallaxSky sky;
  late CameraComponent cameraComponent;
  @override
  late World world;

  int score = 0;
  int level = 1;
  int coinsEarned = 0;
  // Puntos extra (bacterias pisadas) que se suman al score por altura;
  // sin acumularlos aparte, la asignación score = altura los borraría
  int bonusScore = 0;

  double maxHeightReached = 0;
  double highestPlatformY = 0;

  // Variables for drag control
  double horizontalVelocity = 0;

  ToiletJumpFlameGame({
    required this.equippedSkin,
    required this.hasInitialSpring,
    required this.hasInitialSoapShield,
    required this.activeBuffCategory,
    required this.onGameOver,
    required this.onScoreChanged,
    required this.onLevelChanged,
  });

  @override
  Future<void> onLoad() async {
    super.onLoad();

    // Texturas de plataformas y objetos, antes de crear las primeras
    await JumpPlatform.preload();

    world = World();
    cameraComponent = CameraComponent(world: world)..viewfinder.anchor = Anchor.center;
    
    add(world);
    add(cameraComponent);

    sky = ParallaxSky();
    world.add(sky);

    // Initial platforms
    world.add(JumpPlatform(xPos: 150, yPos: 350, type: PlatformType.normal, item: ItemType.none));
    highestPlatformY = 350;

    for (int i = 0; i < 15; i++) {
      _spawnPlatform(highestPlatformY - 65.0);
    }

    bool hasJetpackStart = hasInitialSoapShield || activeBuffCategory == AchievementCategory.games;
    player = JumpingPoop(skin: equippedSkin, startJetpack: hasJetpackStart, startSuperJump: hasInitialSpring);
    player.position = Vector2(150, 280);
    world.add(player);

    // Cámara manual que SOLO sube (estilo Doodle Jump): si siguiera al jugador
    // también al caer, la condición de game over por caída sería inalcanzable.
    cameraComponent.viewfinder.position = Vector2(size.x / 2, player.position.y);
  }

  @override
  void update(double dt) {
    super.update(dt);

    // La cámara solo asciende: nunca baja aunque el jugador caiga
    if (player.isMounted && player.position.y < cameraComponent.viewfinder.position.y) {
      cameraComponent.viewfinder.position = Vector2(size.x / 2, player.position.y);
    }

    // Update max height for score and level
    if (player.position.y < maxHeightReached) {
      maxHeightReached = player.position.y;
      
      int currentHeightScore = (-maxHeightReached ~/ 50).toInt() + 10 + bonusScore;
      if (currentHeightScore > score) {
        score = currentHeightScore;
        onScoreChanged(score);

        int newLevel = 1;
        if (score > 1000) {
          newLevel = 4;
        } else if (score > 500) {
          newLevel = 3;
        } else if (score > 200) {
          newLevel = 2;
        }

        if (newLevel != level) {
          level = newLevel;
          onLevelChanged(level);
        }
      }
    }

    // Spawn platforms as player goes up
    if (player.position.y < highestPlatformY + size.y) {
      _spawnPlatform(highestPlatformY - 65.0);
    }

    // Fall off the bottom -> Game Over
    if (player.position.y > cameraComponent.viewfinder.position.y + size.y / 2 + 50) {
      triggerGameOver();
    }
  }

  void _spawnPlatform(double targetY) {
    highestPlatformY = targetY;
    final rand = Random();
    const pWidth = 55.0;
    final pX = rand.nextDouble() * (size.x - pWidth - 20) + 10;
    final rVal = rand.nextDouble();
    
    PlatformType type = PlatformType.normal;
    double relY = targetY; // For calculations

    if (rVal < 0.12 && relY < 150) {
      type = PlatformType.fragile;
    } else if (rVal < 0.28 && relY < 200) {
      type = PlatformType.moving;
    } else if (rVal < 0.38 && relY < -100) {
      type = PlatformType.superSpring;
    }

    ItemType item = ItemType.none;
    if (type == PlatformType.normal && relY < 250) {
      final iVal = rand.nextDouble();
      final double probMult = activeBuffCategory == AchievementCategory.calendar ? 1.20 : 1.0;
      if (iVal < 0.10 * probMult) {
        item = ItemType.spring;
      } else if (iVal < 0.14 * probMult && relY < -100) {
        item = ItemType.jetpack;
      } else if (iVal < 0.22 * probMult && relY < 0) {
        item = ItemType.balloon;
      }
    }

    world.add(JumpPlatform(xPos: pX, yPos: targetY, type: type, item: item));

    // Spawn Bacteria
    if (relY < 100 && rand.nextDouble() < 0.15) {
      world.add(BacteriaEnemy(
        xPos: rand.nextDouble() * (size.x - 40) + 10,
        yPos: targetY - 35.0,
        startVx: (rand.nextBool() ? 1.0 : -1.0) * (50.0 + rand.nextDouble() * 30.0),
      ));
    }
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (!paused) player.performDoubleJump();
  }

  @override
  void onHorizontalDragUpdate(DragUpdateInfo info) {
    // Translating drag to horizontal velocity or direct position adjustment
    player.position.x += info.delta.global.x * 1.5;
  }

  void triggerGameOver() {
    GameAudio.play('hit.wav', volume: 0.8);
    pauseEngine();
    HapticFeedback.vibrate();
    // Bonus de altura: 1 K$ por cada 50 puntos de altura alcanzada
    coinsEarned += score ~/ 50;
    onGameOver(score, coinsEarned);
  }

  void addFloatingText(String text, Vector2 pos, Color color) {
    world.add(FloatingTextComponent(text: text, color: color, fontSize: 14)..position = pos);
  }
}

// --- COMPONENTS ---

class ParallaxSky extends PositionComponent with HasGameReference<ToiletJumpFlameGame> {
  // Cielo de día con nubes, como en la portada, que al subir se vuelve
  // atardecer, noche y espacio. El degradado se rehace solo cada 40 px de
  // ascenso (bucket) o si cambia la pantalla, en coordenadas locales que se
  // trasladan con la cámara; nubes (texturas), destellos y estrellas usan
  // Paints fijos (REN-4).
  final Paint _skyPaint = Paint();
  int _shaderBucket = 1 << 30;
  double _shaderScreenHeight = -1;

  // Tiempo acumulado con dt para el parpadeo de estrellas (pausa-safe)
  double _twinkleTime = 0;

  List<ui.Image> _clouds = const [];

  /// Colores del cielo (arriba, abajo) por altura subida, de la portada al
  /// espacio; entre dos tramos se mezclan
  static const List<(double, Color, Color)> _skyStops = [
    (0, Color(0xFF2E9BE0), Color(0xFFA8DEF8)), // día
    (4000, Color(0xFF3B82F6), Color(0xFFBAE6FD)), // día, más arriba
    (8000, Color(0xFF6D5BD0), Color(0xFFFB923C)), // atardecer
    (14000, Color(0xFF0F172A), Color(0xFF312E81)), // noche
    (24000, Color(0xFF030712), Color(0xFF1E1B4B)), // espacio
  ];

  static (Color, Color) skyColors(double height) {
    final first = _skyStops.first;
    if (height <= first.$1) return (first.$2, first.$3);
    for (var i = 1; i < _skyStops.length; i++) {
      final (h1, top1, bottom1) = _skyStops[i];
      if (height < h1) {
        final (h0, top0, bottom0) = _skyStops[i - 1];
        final double t = (height - h0) / (h1 - h0);
        return (Color.lerp(top0, top1, t)!, Color.lerp(bottom0, bottom1, t)!);
      }
    }
    final last = _skyStops.last;
    return (last.$2, last.$3);
  }

  /// Las nubes se ven de día y se desvanecen al atardecer
  static double cloudOpacity(double height) => (1 - (height - 6000) / 6000).clamp(0.0, 1.0);

  /// Las estrellas salen al atardecer y brillan del todo de noche
  static double starOpacity(double height) => ((height - 8000) / 6000).clamp(0.0, 1.0);

  // Nubes: tres formas (ancho, alto)...
  static const List<(double, double)> _cloudSizes = [(96, 40), (64, 28), (128, 50)];
  // ...y dónde van: x e y relativas, forma y parallax (las lejanas, pequeñas
  // y lentas)
  static const List<(double, double, int, double)> _cloudSpots = [
    (0.12, 0.05, 0, 0.4),
    (0.85, 0.22, 1, 0.25),
    (0.40, 0.40, 2, 0.55),
    (0.95, 0.60, 0, 0.4),
    (0.20, 0.75, 1, 0.25),
    (0.65, 0.92, 2, 0.55),
  ];
  static final Paint _cloudPaint = Paint()..filterQuality = FilterQuality.low;

  // Destellos (siempre, como en la portada) y estrellas (de noche): x e y
  // relativas, tamaño y fase, fijos
  static final List<(double, double, double, double)> _sparkles = () {
    final r = Random(5);
    return [for (var i = 0; i < 10; i++) (r.nextDouble(), r.nextDouble(), 3.5 + r.nextDouble() * 3, r.nextDouble() * 2 * pi)];
  }();
  static final List<(double, double, double, double)> _stars = () {
    final r = Random(42);
    return [for (var i = 0; i < 35; i++) (r.nextDouble(), r.nextDouble(), 0.5 + r.nextDouble() * 1.2, r.nextDouble() * 2 * pi)];
  }();
  static final Paint _sparklePaint = Paint();
  static final Paint _starPaint = Paint();

  static Future<ui.Image> _cloudTexture(int i) {
    final (w, h) = _cloudSizes[i];
    return SpriteCache.getOrCreate('jump_cloud|$i', w, h, (canvas) => _paintCloud(canvas, w, h));
  }

  // Nube plana de la portada: bultos blancos con la base en sombra azulada,
  // sin contorno
  static void _paintCloud(Canvas c, double w, double h) {
    final path = Path()
      ..addRRect(RRect.fromLTRBR(2, h * 0.5, w - 2, h - 2, Radius.circular(h * 0.25)))
      ..addOval(Rect.fromCircle(center: Offset(w * 0.3, h * 0.55), radius: h * 0.3))
      ..addOval(Rect.fromCircle(center: Offset(w * 0.52, h * 0.42), radius: h * 0.38))
      ..addOval(Rect.fromCircle(center: Offset(w * 0.74, h * 0.58), radius: h * 0.26));
    c.drawPath(path, Paint()..color = const Color(0xFFCFE8F8));
    c.save();
    c.clipPath(path);
    c.drawPath(path.shift(Offset(0, -h * 0.12)), Paint()..color = Colors.white);
    c.restore();
  }

  @override
  Future<void> onLoad() async {
    _clouds = await Future.wait([for (var i = 0; i < _cloudSizes.length; i++) _cloudTexture(i)]);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _twinkleTime += dt;
  }

  @override
  void render(Canvas canvas) {
    final double camY = game.cameraComponent.viewfinder.position.y;
    final double height = -camY; // altura subida
    final double w = game.size.x;
    final double sh = game.size.y;
    final double top = camY - sh / 2; // borde de arriba de la pantalla

    final int bucket = (height / 40.0).floor();
    if (bucket != _shaderBucket || sh != _shaderScreenHeight) {
      _shaderBucket = bucket;
      _shaderScreenHeight = sh;
      final (skyTop, skyBottom) = skyColors(height);
      _skyPaint.shader = ui.Gradient.linear(Offset(0, -sh / 2), Offset(0, sh / 2), [skyTop, skyBottom]);
    }

    // Cielo, con margen por los lados (shader en coordenadas locales)
    canvas.save();
    canvas.translate(w / 2, camY);
    canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: w + 500, height: sh + 500), _skyPaint);
    canvas.restore();

    // Estrellas, casi quietas (parallax muy lento)
    final double starAlpha = starOpacity(height);
    if (starAlpha > 0) {
      final double span = sh + 40;
      for (final (fx, fy, r, phase) in _stars) {
        final double twinkle = 0.45 + 0.55 * sin(_twinkleTime * 3.0 + phase).abs();
        _starPaint.color = Colors.white.withAlpha((255 * starAlpha * twinkle).toInt());
        canvas.drawCircle(Offset(fx * w, top + (fy * span + height * 0.05) % span - 20), r, _starPaint);
      }
    }

    // Nubes: bajan más despacio que las plataformas al subir (parallax)
    final double cloudAlpha = cloudOpacity(height);
    if (cloudAlpha > 0 && _clouds.isNotEmpty) {
      _cloudPaint.color = Colors.white.withAlpha((255 * cloudAlpha).toInt());
      final double span = sh + 200;
      for (final (fx, fy, shape, parallax) in _cloudSpots) {
        final (cw, ch) = _cloudSizes[shape];
        final double y = (fy * span + height * parallax) % span - 100;
        SpriteCache.draw(canvas, _clouds[shape], Offset(fx * (w + cw) - cw, top + y - ch / 2), _cloudPaint);
      }
    }

    // Destellos que titilan
    final double span = sh + 40;
    for (final (fx, fy, r, phase) in _sparkles) {
      final double a = 0.5 + 0.5 * sin(_twinkleTime * 2.5 + phase);
      _sparklePaint.color = Colors.white.withAlpha((90 + 160 * a).toInt());
      PoopSkinDrawer.drawSparkle(
        canvas,
        Offset(fx * w, top + (fy * span + height * 0.1) % span - 20),
        r * (0.6 + 0.4 * a),
        _sparklePaint,
      );
    }
  }
}

class JumpingPoop extends PositionComponent with HasGameReference<ToiletJumpFlameGame>, CollisionCallbacks {
  final String skin;
  
  double velocityY = 0;
  double gravity = 350.0; // Píxeles por segundo^2
  
  bool hasJetpack = false;
  double jetpackTime = 0;
  
  bool hasBalloon = false;
  double balloonTime = 0;

  int availableDoubleJumps = 1;
  double scaleModX = 1.0;
  double scaleModY = 1.0;

  ui.Image? cachedPoopImage;
  // La misma caca con los ojos cerrados, para el parpadeo
  ui.Image? cachedBlinkImage;

  // Reloj de las animaciones (efectos de la skin y parpadeo): avanza con el
  // dt del juego, así que se para con la pausa
  double _time = 0;
  final PoopBlink _blink = PoopBlink();

  bool get isBlinking => _blink.isClosed;

  JumpingPoop({required this.skin, bool startJetpack = false, bool startSuperJump = false}) {
    size = Vector2(30, 30);
    anchor = Anchor.center;
    add(CircleHitbox(radius: 15));
    
    if (startJetpack) {
      activateJetpack();
    } else if (startSuperJump) {
      velocityY = -500.0;
    } else {
      velocityY = -280.0;
    }
  }

  @override
  Future<void> onLoad() async {
    // Textura compartida por skin entre partidas; se libera al salir del modo
    // Lienzo de 64: con corona o cuerno la caca ocupa hasta ±27 desde el
    // centro, y en uno de 32 salía recortada. Los efectos de la skin (llamas
    // de 🔥…) no van en la textura, que los dejaba congelados: se pintan en
    // cada frame
    cachedPoopImage = await SpriteCache.getOrCreate('jump_player|$skin', 64, 64, (canvas) {
      PoopSkinDrawer.drawPoop(canvas, const Offset(32, 32), 30.0, skin: skin, withEffects: false);
    });
    cachedBlinkImage = await SpriteCache.getOrCreate('jump_player|$skin|blink', 64, 64, (canvas) {
      PoopSkinDrawer.drawPoop(canvas, const Offset(32, 32), 30.0, skin: skin, withEffects: false, eyesClosed: true);
    });
  }

  @override
  void onMount() {
    super.onMount();
    if (game.activeBuffCategory == AchievementCategory.locations) gravity *= 0.90;
  }

  void performDoubleJump() {
    if (hasJetpack || hasBalloon) return;
    if (availableDoubleJumps > 0) {
      availableDoubleJumps--;
      velocityY = -350.0;
      scaleModX = 1.45;
      scaleModY = 0.55;
      game.addFloatingText('¡DOBLE SALTO!', position.clone()..sub(Vector2(0, 20)), Colors.cyanAccent);
      GameAudio.play('jump.wav', volume: 0.6);
      HapticFeedback.mediumImpact();
    }
  }

  void activateJetpack() {
    hasJetpack = true;
    jetpackTime = 2.0;
    game.addFloatingText('¡JETPACK!', position.clone()..sub(Vector2(0, 20)), Colors.blueAccent);
    GameAudio.play('coin.wav', volume: 0.7);
    HapticFeedback.heavyImpact();
  }

  void activateBalloon() {
    hasBalloon = true;
    balloonTime = 4.0;
    game.addFloatingText('¡GLOBO!', position.clone()..sub(Vector2(0, 20)), Colors.greenAccent);
    GameAudio.play('coin.wav', volume: 0.7);
    HapticFeedback.heavyImpact();
  }

  /// Avanza el reloj de los efectos y el parpadeo (no depende del juego)
  void tickAnimation(double dt) {
    _time += dt;
    _blink.tick(dt);
  }

  @override
  void update(double dt) {
    super.update(dt);
    tickAnimation(dt);

    // Recovery of squash & stretch
    scaleModX += (1.0 - scaleModX) * 5.0 * dt;
    scaleModY += (1.0 - scaleModY) * 5.0 * dt;

    if (hasJetpack) {
      jetpackTime -= dt;
      velocityY = -450.0;
      if (jetpackTime <= 0) hasJetpack = false;
    } else if (hasBalloon) {
      balloonTime -= dt;
      velocityY = -200.0;
      if (balloonTime <= 0) hasBalloon = false;
    } else {
      velocityY += gravity * dt;
    }

    position.y += velocityY * dt;

    // Wrap around screen X
    if (position.x < 5) position.x = game.size.x - 5;
    if (position.x > game.size.x - 5) position.x = 5;
  }

  // Pinceles fijos (REN-4: antes el jetpack y el globo los creaban en cada frame)
  static final Paint _jetpackPaint = Paint()..color = Colors.blueAccent.withAlpha(60);
  static final Paint _stringPaint = Paint()..color = Colors.white70..strokeWidth = 1.0;
  static final Paint _balloonShadePaint = Paint()..color = GamePalette.balloonShade;
  static final Paint _balloonPaint = Paint()..color = GamePalette.balloon;
  static final Paint _balloonShinePaint = Paint()..color = GamePalette.highlight;
  static final Paint _balloonOutlinePaint = Paint()
    ..color = GamePalette.balloonOutline
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  @override
  void render(Canvas canvas) {
    // El lienzo empieza en la esquina de arriba a la izquierda aunque el ancla
    // sea el centro: antes la caca se pintaba ahí, 15 px arriba y a la
    // izquierda de su hitbox, y parecía flotar sobre las plataformas. Ahora se
    // estira y se aplasta desde la base del hitbox (la que toca la plataforma)
    // y luego se pinta todo respecto al centro
    canvas.save();
    canvas.translate(size.x / 2, size.y);
    canvas.scale(scaleModX, scaleModY);
    canvas.translate(0, -size.y / 2);

    if (hasJetpack) {
      canvas.drawCircle(Offset.zero, 20, _jetpackPaint);
    }
    if (hasBalloon) {
      canvas.drawLine(const Offset(0, -10), const Offset(12, -32), _stringPaint);
      // Globo en tonos planos: sombra, base desplazada hacia la luz, brillo y contorno
      final globo = Rect.fromCenter(center: const Offset(12, -42), width: 14, height: 18);
      canvas.drawOval(globo, _balloonShadePaint);
      canvas.drawOval(Rect.fromLTWH(globo.left, globo.top, 11.5, 15), _balloonPaint);
      canvas.drawOval(Rect.fromCenter(center: const Offset(9, -46), width: 3, height: 5), _balloonShinePaint);
      canvas.drawOval(globo, _balloonOutlinePaint);
    }

    PoopSkinDrawer.drawBackEffects(canvas, Offset.zero, 30.0, skin: skin, time: _time);
    final body = isBlinking ? (cachedBlinkImage ?? cachedPoopImage) : cachedPoopImage;
    if (body != null) {
      SpriteCache.draw(canvas, body, const Offset(-32, -32));
    } else {
      PoopSkinDrawer.drawPoop(canvas, Offset.zero, 30.0, skin: skin, withEffects: false);
    }
    PoopSkinDrawer.drawFrontEffects(canvas, Offset.zero, 30.0, skin: skin, time: _time);

    canvas.restore();
  }
}

class JumpPlatform extends PositionComponent with HasGameReference<ToiletJumpFlameGame>, CollisionCallbacks {
  final PlatformType type;
  final ItemType item;
  bool broken = false;
  bool itemUsed = false;
  double platformVx = 100.0;
  double springScale = 1.0;

  /// La frágil, al romperse, se parte en dos trozos que caen; desaparece
  /// pasado este tiempo
  static const double breakDuration = 0.45;
  double _breakTime = 0;

  /// El muelle usado desaparece al estirarse hasta aquí (~0,7 s)
  static const double springGoneScale = 0.98;

  // Desde el último aterrizaje (para hundirse un poco); empieza quieta
  double _sinceLand = 10;
  double _time = 0;

  ui.Image? _image;
  ui.Image? _itemImage;

  JumpPlatform({required double xPos, required double yPos, required this.type, required this.item}) {
    position = Vector2(xPos, yPos);
    size = Vector2(55, 10);
    add(RectangleHitbox());
  }

  // --- Texturas, con el estilo de la portada (ver GamePalette) ---
  // Margen alrededor de la plataforma (55 x 10) dentro de su textura
  static const double _padX = 4;
  static const double _padTop = 4;
  static const double _padBottom = 6;
  // Textura de los objetos: 24 x 30, con la base en el centro de abajo
  static const double _itemWidth = 24;
  static const double _itemHeight = 30;
  static const double _itemBase = 28;

  static Future<ui.Image> _texture(PlatformType type) =>
      SpriteCache.getOrCreate('jump_platform|${type.name}', 55 + 2 * _padX, 10 + _padTop + _padBottom, (canvas) {
        canvas.translate(_padX, _padTop);
        _paintPlatform(canvas, type);
      });

  static Future<ui.Image?> _itemTexture(ItemType item) async {
    if (item == ItemType.none) return null;
    return SpriteCache.getOrCreate('jump_item|${item.name}', _itemWidth, _itemHeight, (canvas) {
      canvas.translate(_itemWidth / 2, _itemBase);
      _paintItem(canvas, item);
    });
  }

  /// Prepara las texturas de todas las plataformas y objetos; el juego lo
  /// llama al cargar
  static Future<void> preload() async {
    await Future.wait([
      for (final type in PlatformType.values) _texture(type),
      for (final item in ItemType.values) _itemTexture(item),
    ]);
  }

  /// Cuánto se hunde (px) [t] segundos después de aterrizar: baja, rebota
  /// un poco y se queda quieta
  static double landDip(double t) => 3 * exp(-14 * t) * cos(22 * t);

  @override
  Future<void> onLoad() async {
    _image = await _texture(type);
    _itemImage = await _itemTexture(item);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
    if (broken) {
      _breakTime += dt;
      if (_breakTime >= breakDuration) removeFromParent();
      return;
    }
    _sinceLand += dt;

    springScale += (1.0 - springScale) * 5.0 * dt;

    if (type == PlatformType.moving) {
      position.x += platformVx * dt;
      if (position.x < 10 || position.x + size.x > game.size.x - 10) {
        platformVx = -platformVx;
      }
    }

    // Garbage collection
    if (position.y > game.cameraComponent.viewfinder.position.y + game.size.y) {
      removeFromParent();
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (broken) return;

    if (other is JumpingPoop) {
      // Solo rebota si está cayendo
      if (other.velocityY > 0) {
        final poopBottom = other.position.y + 15; // aprox radio
        if (poopBottom > position.y && poopBottom < position.y + 20) {
          
          double jumpMultiplier = game.activeBuffCategory == AchievementCategory.stats ? 1.10 : 1.0;

          // Tocar cualquier plataforma repone el doble salto — también las frágiles,
          // porque romper una suele obligar a usarlo justo después (hueco de 130px
          // frente a los ~112px del salto normal)
          other.availableDoubleJumps = 1;

          if (type == PlatformType.fragile) {
            broken = true; // se parte y cae; update la quita después
            GameAudio.play('hit.wav', volume: 0.4);
            HapticFeedback.vibrate();
            return; // No bounce
          } else if (type == PlatformType.superSpring) {
            _sinceLand = 0;
            other.velocityY = -550.0 * jumpMultiplier;
            other.scaleModY = 0.3;
            other.scaleModX = 1.7;
            GameAudio.play('jump.wav', volume: 0.4);
            HapticFeedback.heavyImpact();
          } else {
            _sinceLand = 0;
            other.velocityY = -280.0 * jumpMultiplier;
            other.scaleModY = 0.6;
            other.scaleModX = 1.4;
            GameAudio.play('jump.wav', volume: 0.4);
            HapticFeedback.lightImpact();

            // Interacción con ítems
            if (item == ItemType.spring && !itemUsed) {
              itemUsed = true;
              springScale = 0.4;
              other.velocityY = -480.0 * jumpMultiplier;
              GameAudio.play('jump.wav', volume: 0.5);
              HapticFeedback.heavyImpact();
            } else if (item == ItemType.jetpack && !itemUsed) {
              itemUsed = true;
              other.activateJetpack();
            } else if (item == ItemType.balloon && !itemUsed) {
              itemUsed = true;
              other.activateBalloon();
            }
          }
        }
      }
    }
  }

  // Cada mitad de la frágil, con su margen, partida por la grieta del centro
  static const Rect _leftHalf = Rect.fromLTRB(-_padX, -_padTop, 27.5, 10 + _padBottom);
  static const Rect _rightHalf = Rect.fromLTRB(27.5, -_padTop, 55 + _padX, 10 + _padBottom);

  @override
  void render(Canvas canvas) {
    final img = _image;
    if (img == null) return;
    if (broken) {
      _renderBroken(canvas, img);
      return;
    }
    canvas.save();
    if (_sinceLand < 0.6) canvas.translate(0, landDip(_sinceLand)); // luego ya está quieta
    SpriteCache.draw(canvas, img, const Offset(-_padX, -_padTop));
    final itemImg = _itemImage;
    // El muelle usado se ve encogido y estirándose, y desaparece al recuperarse
    if (itemImg != null && (!itemUsed || (item == ItemType.spring && springScale < springGoneScale))) {
      // El objeto, de pie en el centro de la plataforma
      canvas.translate(size.x / 2, 0);
      switch (item) {
        case ItemType.spring:
          canvas.scale(1.0, springScale);
        case ItemType.jetpack:
          canvas.translate(0, -1.5 - 1.5 * sin(_time * 4)); // flota
        case ItemType.balloon:
          canvas.rotate(sin(_time * 2.5) * 0.12); // se mece sobre el hilo
        case ItemType.none:
          break;
      }
      SpriteCache.draw(canvas, itemImg, const Offset(-_itemWidth / 2, -_itemBase));
    }
    canvas.restore();
  }

  // Los dos trozos se separan girando mientras caen
  void _renderBroken(Canvas canvas, ui.Image img) {
    final double t = _breakTime;
    final double fall = 600 * t * t;
    for (final side in const [-1.0, 1.0]) {
      final double cx = size.x / 2 + side * size.x / 4;
      canvas.save();
      canvas.translate(cx + side * 18 * t, size.y / 2 + fall);
      canvas.rotate(side * 2.2 * t);
      canvas.translate(-cx, -size.y / 2);
      // Sin suavizado: dos bordes suavizados dejarían ver una raya en el corte
      canvas.clipRect(side < 0 ? _leftHalf : _rightHalf, doAntiAlias: false);
      SpriteCache.draw(canvas, img, const Offset(-_padX, -_padTop));
      canvas.restore();
    }
  }

  // --- Pintado de las texturas (una vez por tipo) ---
  static Paint _fill(Color c) => Paint()..color = c;
  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  static (Color, Color, Color) tones(PlatformType type) => switch (type) {
        PlatformType.normal => GamePalette.platformNormal,
        PlatformType.moving => GamePalette.platformMoving,
        PlatformType.fragile => GamePalette.platformFragile,
        PlatformType.superSpring => GamePalette.platformSuper,
      };

  /// Píldora de 55 x 10 con el canto en sombra abajo, brillo arriba a la
  /// izquierda, contorno y la marca de su tipo
  static void _paintPlatform(Canvas c, PlatformType type) {
    final (shade, base, light) = tones(type);
    const body = RRect.fromLTRBXY(0, 0, 55, 10, 5, 5);
    c.drawRRect(body, _fill(shade));
    c.save();
    c.clipRRect(body);
    c.drawRRect(body.shift(const Offset(0, -3)), _fill(base));
    c.drawRRect(const RRect.fromLTRBXY(5, 1.6, 33, 3.8, 1.1, 1.1), _fill(light));
    c.restore();
    c.drawRRect(body, _stroke(GamePalette.platformOutline, 1.8));

    final mark = _stroke(Colors.white, 1.5);
    switch (type) {
      case PlatformType.normal:
        break;
      case PlatformType.moving:
        // Flechas a los lados: se mueve
        for (final (x, dir) in const [(7.0, -1.0), (48.0, 1.0)]) {
          c.drawPath(
            Path()
              ..moveTo(x - 1.5 * dir, 3.2)
              ..lineTo(x + 1.5 * dir, 5.2)
              ..lineTo(x - 1.5 * dir, 7.2),
            mark,
          );
        }
      case PlatformType.fragile:
        // Grieta por el centro (ahí se parte) y otra pequeña
        final crack = _stroke(GamePalette.platformCrack, 1.2);
        c.drawPath(
          Path()
            ..moveTo(27.5, 0.5)
            ..lineTo(26, 3.5)
            ..lineTo(29, 6)
            ..lineTo(27.5, 9.5),
          crack,
        );
        c.drawPath(
          Path()
            ..moveTo(43, 9.5)
            ..lineTo(44.5, 7)
            ..lineTo(42.5, 5),
          crack,
        );
      case PlatformType.superSpring:
        // Flechas hacia arriba: supersalto
        for (final x in const [19.0, 27.5, 36.0]) {
          c.drawPath(
            Path()
              ..moveTo(x - 2.6, 7)
              ..lineTo(x, 4.2)
              ..lineTo(x + 2.6, 7),
            mark,
          );
        }
    }
  }

  /// Objeto de pie sobre el origen (la plataforma), hacia arriba
  static void _paintItem(Canvas c, ItemType item) {
    final outline = _stroke(GamePalette.platformOutline, 1.5);
    switch (item) {
      case ItemType.spring:
        // Muelle metálico con la almohadilla roja arriba
        final coil = Path()
          ..moveTo(-5, -1)
          ..lineTo(5, -3.5)
          ..lineTo(-5, -6)
          ..lineTo(5, -8.5)
          ..lineTo(-5, -11)
          ..lineTo(5, -13.5);
        c.drawPath(coil, _stroke(GamePalette.platformOutline, 4));
        c.drawPath(coil, _stroke(GamePalette.springMetal, 2));
        const pad = RRect.fromLTRBXY(-8, -17.5, 8, -13.5, 2, 2);
        c.drawRRect(pad, _fill(GamePalette.balloon));
        c.drawRRect(const RRect.fromLTRBXY(-6, -16.8, 1, -15.6, 0.6, 0.6), _fill(GamePalette.highlight));
        c.drawRRect(pad, outline);
      case ItemType.jetpack:
        // Dos depósitos con la punta roja y una correa
        for (final x in const [-3.5, 3.5]) {
          final tank = RRect.fromLTRBXY(x - 3, -14, x + 3, -2, 2, 2);
          c.drawRRect(tank, _fill(GamePalette.springMetalShade));
          c.drawRRect(RRect.fromLTRBXY(x - 3, -14, x + 1, -2, 2, 2), _fill(GamePalette.springMetal));
          c.drawRRect(tank, outline);
          final nose = Path()
            ..moveTo(x - 3, -14)
            ..lineTo(x, -18.5)
            ..lineTo(x + 3, -14)
            ..close();
          c.drawPath(nose, _fill(GamePalette.balloon));
          c.drawPath(nose, outline);
        }
        c.drawRect(const Rect.fromLTRB(-1, -10, 1, -6), _fill(GamePalette.platformOutline));
      case ItemType.balloon:
        // Globo plano, como el del jugador, atado a la plataforma
        c.drawLine(const Offset(0, 0), const Offset(0, -11), _stroke(Colors.white, 0.9));
        const ball = Rect.fromLTRB(-6.5, -27, 6.5, -11);
        c.drawOval(ball, _fill(GamePalette.balloonShade));
        c.drawOval(const Rect.fromLTRB(-6.5, -27, 4.5, -13), _fill(GamePalette.balloon));
        c.drawOval(const Rect.fromLTRB(-4, -24.5, -1, -20), _fill(GamePalette.highlight));
        c.drawOval(ball, _stroke(GamePalette.balloonOutline, 1.4));
        final knot = Path()
          ..moveTo(0, -11.5)
          ..lineTo(-1.6, -9.5)
          ..lineTo(1.6, -9.5)
          ..close();
        c.drawPath(knot, _fill(GamePalette.balloonShade));
      case ItemType.none:
        break;
    }
  }
}

class BacteriaEnemy extends PositionComponent with HasGameReference<ToiletJumpFlameGame>, CollisionCallbacks {
  double startVx;
  double time = 0;
  double baseY;
  bool isDead = false;

  /// Al pisarla se aplasta y cae; desaparece pasado este tiempo
  static const double squashDuration = 0.35;
  double _deadTime = 0;

  // Reloj de los pinchos, que ondulan (time va más rápido con el nivel)
  double _wobbleTime = 0;

  // La bacteria compartida tiene el cuerpo de radio 12; aquí mide 15, como
  // el hitbox
  static const double _scale = 15 / BacteriaDrawer.bodyRadius;

  BacteriaEnemy({required double xPos, required double yPos, required this.startVx}) : baseY = yPos {
    position = Vector2(xPos, yPos);
    size = Vector2(30, 30);
    add(CircleHitbox(radius: 15));
  }

  /// Aplastamiento al pisarla (ancho, alto), rápido al principio
  static (double, double) squash(double deadTime) {
    final double k = (deadTime / squashDuration * 4).clamp(0.0, 1.0);
    return (1 + 0.5 * k, 1 - 0.65 * k);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _wobbleTime += dt;
    if (isDead) {
      _deadTime += dt;
      position.y += 220 * dt; // cae aplastada
      if (_deadTime >= squashDuration) removeFromParent();
      return;
    }

    position.x += startVx * dt;
    time += dt * (5.0 + game.level);
    position.y = baseY + sin(time) * (15.0 + game.level * 3);

    if (position.x < 10 || position.x + size.x > game.size.x - 10) {
      startVx = -startVx;
    }

    if (position.y > game.cameraComponent.viewfinder.position.y + game.size.y) {
      removeFromParent();
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (isDead) return;

    if (other is JumpingPoop) {
      bool fromTop = other.velocityY > 0 && other.position.y + 10 < position.y + size.y / 2;

      if (fromTop) {
        isDead = true; // se aplasta y cae; update la quita después
        other.velocityY = -300.0;
        other.availableDoubleJumps = 1;
        game.bonusScore += 100;
        game.score += 100;
        game.onScoreChanged(game.score);
        game.coinsEarned += 5;
        game.addFloatingText('+100 · 5 K\$', position.clone(), Colors.orangeAccent);
        HapticFeedback.mediumImpact();
      } else {
        // El usuario especificó que Jetpack y Globo NO desactivan la vulnerabilidad
        game.triggerGameOver();
      }
    }
  }

  @override
  void render(Canvas canvas) {
    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);
    if (isDead) {
      // Aplastada desde su borde de abajo (mientras cae)
      final (sx, sy) = squash(_deadTime);
      canvas.translate(0, size.y / 2);
      canvas.scale(sx, sy);
      canvas.translate(0, -size.y / 2);
    }
    canvas.scale(_scale, _scale);
    BacteriaDrawer.draw(canvas, _wobbleTime);
    canvas.restore();
  }
}
