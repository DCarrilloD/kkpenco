import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../game_palette.dart';
import '../shared_game_components.dart' show GameAudio, FloatingTextComponent, PoopSkinDrawer;
import '../../../models/achievement.dart';
import 'sprite_rasterizer.dart';

// --- ENUMS Y CONSTANTES ---
enum CatchItemType { poop, paper, bacteria, soap, goldenPoop, soda, chlorineBomb }

class CacaCatchFlameGame extends FlameGame with PanDetector, HasCollisionDetection {
  final String equippedSkin;
  final bool hasImprovedMagnet;
  final bool hasInitialSoapShield;
  final bool hasExtraLife;
  final bool hasFeverMagnet;
  final AchievementCategory? activeBuffCategory;
  
  // Callbacks para la UI de Flutter
  final void Function(int) onGameOver;
  final void Function(int) onAddKcoins;
  final void Function(int) onScoreChanged;
  final void Function(int) onLivesChanged;
  final void Function(bool, double) onFeverChanged; // isFeverMode, progress (0 a 1)

  late ToiletPlayer toilet;

  double catchSpeed = 150.0; // Píxeles por segundo
  
  int score = 0;
  int lives = 3;
  int level = 1;
  int comboMultiplier = 1;
  int poopsCaughtConsecutively = 0;
  
  bool isFeverMode = false;
  double feverTimeRemaining = 0;
  
  bool isSodaFrenzy = false;
  double sodaFrenzyTimeRemaining = 0;
  
  double timeSinceLastSpawn = 0;

  CacaCatchFlameGame({
    required this.equippedSkin,
    required this.hasImprovedMagnet,
    required this.hasInitialSoapShield,
    required this.hasExtraLife,
    required this.hasFeverMagnet,
    required this.activeBuffCategory,
    required this.onGameOver,
    required this.onAddKcoins,
    required this.onScoreChanged,
    required this.onLivesChanged,
    required this.onFeverChanged,
  });

  @override
  Future<void> onLoad() async {
    super.onLoad();

    // Configuración inicial
    lives = hasExtraLife ? 4 : 3;
    if (activeBuffCategory == AchievementCategory.games) lives++;
    onLivesChanged(lives);

    // Texturas de los objetos que caen, listas antes del primero
    await FallingItem.preload(equippedSkin);

    // Fondo
    add(BackgroundComponent());

    // Jugador (Inodoro)
    toilet = ToiletPlayer(hasShield: hasInitialSoapShield);
    toilet.position = Vector2(size.x / 2, size.y - 60);
    add(toilet);
  }

  @override
  void update(double dt) {
    super.update(dt);
    
    // Lógica de aparición de items (un ítem por intervalo, más rápido con el nivel)
    timeSinceLastSpawn += dt;
    double spawnRate = isSodaFrenzy ? 0.15 : (0.55 - (level * 0.05).clamp(0.0, 0.3));

    if (timeSinceLastSpawn > spawnRate) {
      _spawnItem();
      timeSinceLastSpawn = 0;
    }

    // Actualizar Fiebre
    if (isFeverMode) {
      feverTimeRemaining -= dt;
      onFeverChanged(true, feverTimeRemaining / 5.0);
      if (feverTimeRemaining <= 0) {
        isFeverMode = false;
        catchSpeed = 150.0 + (level * 20);
        onFeverChanged(false, 0);
      }
    }

    // Actualizar Soda Frenzy
    if (isSodaFrenzy) {
      sodaFrenzyTimeRemaining -= dt;
      if (sodaFrenzyTimeRemaining <= 0) {
        isSodaFrenzy = false;
      }
    }
  }

  void _spawnItem() {
    final rand = Random();
    final xPos = 20 + rand.nextDouble() * (size.x - 40);
    
    CatchItemType type = CatchItemType.poop;
    double r = rand.nextDouble();
    
    if (isFeverMode) {
      if (r < 0.6) {
        type = CatchItemType.goldenPoop;
      } else if (r < 0.9) {
        type = CatchItemType.poop;
      } else {
        type = CatchItemType.soda;
      }
    } else {
      if (r < 0.50) {
        type = CatchItemType.poop;
      } else if (r < 0.70) {
        type = CatchItemType.paper;
      } else if (r < 0.85) {
        type = CatchItemType.bacteria;
      } else if (r < 0.90) {
        type = CatchItemType.soap;
      } else if (r < 0.95) {
        type = CatchItemType.goldenPoop;
      } else if (r < 0.98) {
        type = CatchItemType.soda;
      } else {
        type = CatchItemType.chlorineBomb;
      }
    }

    final item = FallingItem(type: type, speed: catchSpeed, skin: equippedSkin);
    item.position = Vector2(xPos, -30);
    add(item);
  }

  @override
  void onPanUpdate(DragUpdateInfo info) {
    // Mover el inodoro de forma relativa o absoluta
    // Para control relativo:
    toilet.position.x += info.delta.global.x * 1.5;
    toilet.position.x = toilet.position.x.clamp(20.0, size.x - 20.0);
  }

  void handleItemCaught(FallingItem item) {
    item.removeFromParent();
    
    if (item.type == CatchItemType.bacteria || item.type == CatchItemType.chlorineBomb) {
      if (toilet.hasShield) {
        toilet.hasShield = false;
        addFloatingText("¡Escudo Roto!", item.position, Colors.blue);
        GameAudio.play('hit.wav', volume: 0.8);
      } else {
        lives--;
        poopsCaughtConsecutively = 0;
        comboMultiplier = 1;
        onLivesChanged(lives);
        addFloatingText("¡Daño!", item.position, Colors.red);
        GameAudio.play('hit.wav', volume: 0.8);
        HapticFeedback.heavyImpact();
        
        if (lives <= 0) {
          onGameOver(score);
          pauseEngine();
        }
      }
    } else {
      // Recompensas
      int points = 10;
      if (item.type == CatchItemType.paper) points = 5;
      if (item.type == CatchItemType.goldenPoop) points = 50;
      if (item.type == CatchItemType.soap) toilet.hasShield = true;
      if (item.type == CatchItemType.soda) {
        isSodaFrenzy = true;
        sodaFrenzyTimeRemaining = 4.0;
        addFloatingText("¡Frenesí!", item.position, Colors.cyan);
      }

      GameAudio.play('coin.wav', volume: 0.6);

      score += points * comboMultiplier;
      onScoreChanged(score);
      addFloatingText("+${points * comboMultiplier}", item.position, Colors.greenAccent);

      // Progresión de nivel por puntuación
      final newLevel = 1 + score ~/ 200;
      if (newLevel != level) {
        level = newLevel;
        if (!isFeverMode) catchSpeed = 150.0 + (level * 20);
        addFloatingText("¡NIVEL $level!", toilet.position.clone()..sub(Vector2(0, 50)), Colors.purpleAccent, size: 22);
      }

      if (item.type == CatchItemType.poop || item.type == CatchItemType.goldenPoop) {
        poopsCaughtConsecutively++;
        if (poopsCaughtConsecutively % 10 == 0 && comboMultiplier < 5) {
          comboMultiplier++;
          addFloatingText("¡Combo x$comboMultiplier!", item.position, Colors.orangeAccent);
        }

        // Activar fiebre
        if (poopsCaughtConsecutively > 15 && !isFeverMode) {
          isFeverMode = true;
          // La racha se consume al activar la fiebre: hay que ganársela de nuevo
          // (si no, una sola caca tras la fiebre la reactivaría en bucle infinito)
          poopsCaughtConsecutively = 0;
          feverTimeRemaining = 5.0;
          catchSpeed = (150.0 + level * 20) * 1.5; // Caen más rápido que a velocidad normal del nivel
          addFloatingText("¡FIEBRE!", toilet.position, Colors.amber, size: 24);
        }
      }
      
      // K-Coins por cada cosa atrapada (la dorada abunda en fiebre; con 5 K$ era una imprenta)
      if (item.type == CatchItemType.goldenPoop) onAddKcoins(2);
      if (item.type == CatchItemType.poop && Random().nextDouble() < 0.1) onAddKcoins(1);
    }
  }

  void addFloatingText(String text, Vector2 pos, Color color, {double size = 14.0}) {
    add(FloatingTextComponent(text: text, color: color, fontSize: size)..position = pos.clone());
  }
}

// --- COMPONENTES ---

class BackgroundComponent extends PositionComponent with HasGameReference<CacaCatchFlameGame> {
  // El fondo solo cambia con el nivel y el modo fiebre: se graba en un Picture
  // y se regenera únicamente cuando cambia alguno de los dos, en vez de emitir
  // el rect y ~40 drawLine con Paints nuevos en cada frame.
  ui.Picture? _staticLayer;
  int _builtLevel = -1;
  bool _builtFever = false;

  @override
  void onRemove() {
    _staticLayer?.dispose();
    _staticLayer = null;
    super.onRemove();
  }

  void _rebuildStaticLayer() {
    _staticLayer?.dispose();
    _builtLevel = game.level;
    _builtFever = game.isFeverMode;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    Color bgColor = const Color(0xFF0D0D0D); // Negro
    if (game.level == 2) bgColor = const Color(0xFF0F172A);
    if (game.level == 3) bgColor = const Color(0xFF1E1B4B);
    if (game.level >= 4) bgColor = const Color(0xFF450A0A);

    canvas.drawRect(Rect.fromLTWH(0, 0, game.size.x, game.size.y), Paint()..color = bgColor);

    // Cuadrícula
    final gridPaint = Paint()
      ..color = game.isFeverMode ? Colors.amber.withAlpha(20) : Colors.white.withAlpha(12)
      ..strokeWidth = 0.5;
    for (double i = 0; i < game.size.x; i += 40) {
      canvas.drawLine(Offset(i, 0), Offset(i, game.size.y), gridPaint);
    }
    for (double j = 0; j < game.size.y; j += 40) {
      canvas.drawLine(Offset(0, j), Offset(game.size.x, j), gridPaint);
    }

    _staticLayer = recorder.endRecording();
  }

  @override
  void render(Canvas canvas) {
    if (_staticLayer == null || _builtLevel != game.level || _builtFever != game.isFeverMode) {
      _rebuildStaticLayer();
    }
    canvas.drawPicture(_staticLayer!);
  }
}

class ToiletPlayer extends PositionComponent with HasGameReference<CacaCatchFlameGame>, CollisionCallbacks {
  bool hasShield;
  ui.Image? cachedToiletImage;

  ToiletPlayer({required this.hasShield}) {
    size = Vector2(60, 60);
    anchor = Anchor.center;
    add(RectangleHitbox(size: Vector2(44, 20), position: Vector2(8, 0))); // Hitbox en la taza
  }

  @override
  Future<void> onLoad() async {
    // Textura compartida entre partidas; se libera al salir del Modo Juanito
    cachedToiletImage = await SpriteCache.getOrCreate('caca_toilet', 60, 60, (canvas) {
      _drawToiletStatic(canvas, const Offset(30, 30));
    });
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);

    if (hasShield) {
      final shieldPaint = Paint()
        ..color = Colors.blueAccent.withAlpha(70)
        ..style = PaintingStyle.fill;
      final borderPaint = Paint()
        ..color = Colors.blueAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(center, 34, shieldPaint);
      canvas.drawCircle(center, 34, borderPaint);
    }

    if (game.isSodaFrenzy) {
      final frenzyPaint = Paint()
        ..color = Colors.cyanAccent.withAlpha(70)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, 36, frenzyPaint);
    }

    if (game.isFeverMode) {
      final feverPaint = Paint()
        ..color = Colors.amber.withAlpha(90)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, 32, feverPaint);
    }

    if (cachedToiletImage != null) {
      SpriteCache.draw(canvas, cachedToiletImage!, Offset.zero);
    } else {
      _drawToiletStatic(canvas, center);
    }
  }

  void _drawToiletStatic(Canvas canvas, Offset center) {
    const double half = 22;

    // 1. Tanque trasero
    final tankRect = Rect.fromLTWH(center.dx - half * 0.7, center.dy - half * 0.8, half * 1.4, half * 0.7);
    final tankPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(tankRect.left, tankRect.top),
        Offset(tankRect.right, tankRect.bottom),
        [Colors.grey[200]!, Colors.grey[400]!],
      );
    canvas.drawRRect(RRect.fromRectAndRadius(tankRect, const Radius.circular(6)), tankPaint);
    
    // Pulsador de descarga
    canvas.drawCircle(Offset(center.dx, center.dy - half * 0.6), 5, Paint()..color = Colors.grey[600]!);
    canvas.drawCircle(Offset(center.dx, center.dy - half * 0.6), 2, Paint()..color = Colors.grey[300]!);

    // 2. Taza
    final bowlPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(center.dx - 10, center.dy + 5),
        half * 1.1,
        [Colors.white, Colors.grey[300]!, Colors.grey[500]!],
        // dart:ui exige colorStops cuando hay más de 2 colores
        [0.0, 0.55, 1.0],
      );
    
    final Path bowlPath = Path();
    bowlPath.moveTo(center.dx - half, center.dy - half * 0.1);
    bowlPath.quadraticBezierTo(center.dx - half * 0.9, center.dy + half * 0.8, center.dx - half * 0.3, center.dy + half * 1.1);
    bowlPath.lineTo(center.dx + half * 0.3, center.dy + half * 1.1);
    bowlPath.quadraticBezierTo(center.dx + half * 0.9, center.dy + half * 0.8, center.dx + half, center.dy - half * 0.1);
    bowlPath.quadraticBezierTo(center.dx, center.dy + half * 0.2, center.dx - half, center.dy - half * 0.1);
    canvas.drawPath(bowlPath, bowlPaint);

    // 3. Aro / Asiento superior
    final rimRect = Rect.fromCenter(center: Offset(center.dx, center.dy - half * 0.1), width: half * 2.0, height: half * 0.7);
    final rimPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(rimRect.left, rimRect.top),
        Offset(rimRect.left, rimRect.bottom),
        [Colors.brown[400]!, Colors.brown[700]!],
      );
    canvas.drawOval(rimRect, rimPaint);
    
    // Hueco interior
    final innerRect = Rect.fromCenter(center: Offset(center.dx, center.dy - half * 0.1), width: half * 1.5, height: half * 0.45);
    final innerPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(innerRect.left, innerRect.top),
        Offset(innerRect.left, innerRect.bottom),
        [Colors.lightBlue[900]!, Colors.cyan[900]!],
      );
    canvas.drawOval(innerRect, innerPaint);
    
    // Brillo en el agua
    canvas.drawOval(
      Rect.fromLTWH(center.dx - half * 0.4, center.dy - half * 0.2, half * 0.3, half * 0.1),
      Paint()..color = Colors.white.withAlpha(120),
    );
  }
}

class FallingItem extends PositionComponent with HasGameReference<CacaCatchFlameGame>, CollisionCallbacks {
  final CatchItemType type;
  final double speed;
  final String skin;
  
  double age = 0; // Para animaciones

  // Textura del objeto, compartida por tipo (y por skin en la caca)
  ui.Image? cachedImage;

  // Fase del balanceo al caer: distinta en cada objeto para que no se mezan
  // todos a la vez
  final double _swayPhase = _rng.nextDouble() * 2 * pi;
  static final Random _rng = Random();

  static const double textureSize = 48;
  static const double poopSize = 24;

  FallingItem({required this.type, required this.speed, required this.skin}) {
    size = Vector2(30, 30);
    anchor = Anchor.center;
    add(CircleHitbox(radius: 12, position: Vector2(3, 3)));
  }

  /// Clave de la textura de [type]: la caca, una por skin; la bacteria no
  /// tiene, porque ondula y se pinta en cada frame
  static String? textureKey(CatchItemType type, String skin) => switch (type) {
        CatchItemType.poop => 'catch_poop|$skin',
        CatchItemType.goldenPoop => 'catch_golden',
        CatchItemType.paper => 'catch_paper',
        CatchItemType.soap => 'catch_soap',
        CatchItemType.soda => 'catch_soda',
        CatchItemType.chlorineBomb => 'catch_bomb',
        CatchItemType.bacteria => null,
      };

  static Future<ui.Image?> _texture(CatchItemType type, String skin) async {
    final key = textureKey(type, skin);
    if (key == null) return null;
    return SpriteCache.getOrCreate(key, textureSize, textureSize, (canvas) {
      canvas.translate(textureSize / 2, textureSize / 2);
      _paintStatic(canvas, type, skin);
    });
  }

  /// Prepara las texturas de todos los objetos; el juego lo llama al cargar
  /// para que el primero de cada tipo no aparezca un frame tarde
  static Future<void> preload(String skin) async {
    for (final type in CatchItemType.values) {
      await _texture(type, skin);
    }
  }

  @override
  Future<void> onLoad() async {
    cachedImage = await _texture(type, skin);
  }

  @override
  void update(double dt) {
    super.update(dt);
    age += dt;
    
    // Aplicar gravedad y magnetismo
    double currentSpeed = speed;
    Vector2 dir = Vector2(0, 1);
    
    bool useMagnet = false;
    if (game.isFeverMode && game.hasFeverMagnet) useMagnet = true;
    if (game.hasImprovedMagnet) useMagnet = true;

    if (useMagnet) {
      bool isGood = type == CatchItemType.poop || type == CatchItemType.goldenPoop || type == CatchItemType.paper;
      if (isGood && position.y > 0 && position.y < game.size.y - 40) {
        final toPlayer = game.toilet.position - position;
        if (toPlayer.length < 200) {
          dir = toPlayer.normalized();
          currentSpeed *= 1.5;
        }
      }
    }

    position.add(dir * currentSpeed * dt);

    if (position.y > game.size.y + 40) {
      removeFromParent();
      if (type == CatchItemType.poop || type == CatchItemType.goldenPoop) {
        game.poopsCaughtConsecutively = 0;
        game.comboMultiplier = 1;
      }
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is ToiletPlayer) {
      game.handleItemCaught(this);
    }
  }

  // --- Pintado, con el estilo de las portadas (ver GamePalette) ---
  // Paints y Paths fijos (REN-4: antes cada objeto creaba Paints, degradados
  // y un desenfoque en cada frame)
  static Paint _fill(Color c) => Paint()..color = c;
  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  static final Paint _outline = _stroke(GamePalette.itemOutline, 1.8);
  static final Paint _bacteriaPaint = _fill(GamePalette.bacteria);
  static final Paint _bacteriaShadePaint = _fill(GamePalette.bacteriaShade);
  static final Paint _bacteriaOutlinePaint = _stroke(GamePalette.bacteriaOutline, 1.8);
  static final Paint _bacteriaThinPaint = _stroke(GamePalette.bacteriaOutline, 1.2);
  static final Paint _eyeWhitePaint = _fill(Colors.white);
  static final Paint _pupilPaint = _fill(GamePalette.eye);
  static final Paint _goldGlowPaint = _fill(GamePalette.goldGlow);
  static final Paint _twinklePaint = _fill(Colors.white);
  static final Paint _sparkPaint = _fill(GamePalette.spark);
  static final Paint _sparkCorePaint = _fill(Colors.white);
  static final Path _bacteriaPath = Path();

  // Punta de la mecha en la textura de la bomba
  static const Offset _fuseTip = Offset(4, -20);

  @override
  void render(Canvas canvas) {
    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);
    if (type == CatchItemType.bacteria) {
      _drawBacteria(canvas, age);
    } else {
      canvas.rotate(sin(age * 3 + _swayPhase) * 0.22);
      if (type == CatchItemType.goldenPoop) {
        canvas.drawCircle(Offset.zero, 15 + 1.5 * sin(age * 6), _goldGlowPaint);
      }
      if (type == CatchItemType.poop) {
        PoopSkinDrawer.drawBackEffects(canvas, Offset.zero, poopSize, skin: skin, time: age);
      }
      final img = cachedImage;
      if (img != null) {
        SpriteCache.draw(canvas, img, const Offset(-textureSize / 2, -textureSize / 2));
      }
      if (type == CatchItemType.poop) {
        PoopSkinDrawer.drawFrontEffects(canvas, Offset.zero, poopSize, skin: skin, time: age);
      } else if (type == CatchItemType.goldenPoop) {
        final double glint = sin(age * 5 + _swayPhase).abs();
        PoopSkinDrawer.drawSparkle(canvas, const Offset(9, -10), 2 + 3 * glint, _twinklePaint);
      } else if (type == CatchItemType.chlorineBomb) {
        // La mecha chisporrotea
        final double flicker = sin(age * 30).abs();
        PoopSkinDrawer.drawSparkle(canvas, _fuseTip, 3 + 2 * flicker, _sparkPaint);
        canvas.drawCircle(_fuseTip, 1.2, _sparkCorePaint);
      }
    }
    canvas.restore();
  }

  /// La parte fija de cada objeto, centrada en el origen
  static void _paintStatic(Canvas c, CatchItemType type, String skin) {
    switch (type) {
      case CatchItemType.poop:
        PoopSkinDrawer.drawPoop(c, Offset.zero, poopSize, skin: skin, withEffects: false);
      case CatchItemType.goldenPoop:
        PoopSkinDrawer.drawPoop(c, Offset.zero, poopSize, skin: '💩', customColor: GamePalette.gold, withEffects: false);
      case CatchItemType.paper:
        _paintPaper(c);
      case CatchItemType.soap:
        _paintSoap(c);
      case CatchItemType.soda:
        _paintSoda(c);
      case CatchItemType.chlorineBomb:
        _paintBomb(c);
      case CatchItemType.bacteria:
        break;
    }
  }

  // Rollo de papel de pie, con el canuto de cartón y una tira que cuelga
  static void _paintPaper(Canvas c) {
    final body = RRect.fromRectAndRadius(const Rect.fromLTRB(-10, -7, 10, 10), const Radius.circular(3));
    c.drawRRect(body, _fill(GamePalette.paperShade));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-10, -7, 5, 10), const Radius.circular(3)), _fill(GamePalette.paper));
    c.drawRRect(body, _outline);
    final sheet = Path()
      ..moveTo(3, 3)
      ..lineTo(10, 3)
      ..lineTo(12, 15)
      ..lineTo(5, 13.5)
      ..close();
    c.drawPath(sheet, _fill(GamePalette.paper));
    c.drawLine(const Offset(4.2, 8.5), const Offset(11, 9.2), _stroke(GamePalette.paperShade, 1.2));
    c.drawPath(sheet, _outline);
    const top = Rect.fromLTRB(-10, -11, 10, -3);
    c.drawOval(top, _fill(GamePalette.paper));
    c.drawOval(top, _outline);
    c.drawOval(Rect.fromCenter(center: const Offset(0, -7), width: 8, height: 3.6), _fill(GamePalette.paperCore));
    c.drawOval(Rect.fromCenter(center: const Offset(0, -7), width: 4.4, height: 1.8), _fill(GamePalette.paperCoreHole));
  }

  // Pastilla de jabón con brillo y dos burbujas
  static void _paintSoap(Canvas c) {
    final bar = RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, 2), width: 26, height: 15), const Radius.circular(6));
    c.drawRRect(bar, _fill(GamePalette.soapShade));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-13, -5.5, 12, 6.5), const Radius.circular(6)), _fill(GamePalette.soap));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-9, -3, 3, -0.6), const Radius.circular(1.2)), _fill(GamePalette.highlight));
    c.drawRRect(bar, _outline);
    final bubble = _fill(const Color(0x99FFFFFF));
    final bubbleEdge = _stroke(GamePalette.soapShade, 1.2);
    for (final (o, r) in [(const Offset(9, -10), 3.2), (const Offset(14, -15), 2.0)]) {
      c.drawCircle(o, r, bubble);
      c.drawCircle(o, r, bubbleEdge);
    }
  }

  // Lata de refresco con un rayo
  static void _paintSoda(Canvas c) {
    final can = RRect.fromRectAndRadius(const Rect.fromLTRB(-8, -12, 8, 12), const Radius.circular(3));
    c.drawRRect(can, _fill(GamePalette.sodaShade));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-8, -12, 3, 12), const Radius.circular(3)), _fill(GamePalette.soda));
    c.drawRect(const Rect.fromLTRB(-5.5, -8, -3.8, 8), _fill(const Color(0x88FFFFFF)));
    c.drawRRect(can, _outline);
    final bolt = Path()
      ..moveTo(2, -8)
      ..lineTo(-4, 1)
      ..lineTo(0, 1)
      ..lineTo(-2, 8)
      ..lineTo(4, -1)
      ..lineTo(0.5, -1)
      ..close();
    c.drawPath(bolt, _fill(GamePalette.bolt));
    c.drawPath(bolt, _stroke(GamePalette.itemOutline, 1.1));
    for (final y in [-12.0, 12.0]) {
      final rim = Rect.fromCenter(center: Offset(0, y), width: 16, height: 4.5);
      c.drawOval(rim, _fill(GamePalette.metal));
      c.drawOval(rim, _stroke(GamePalette.itemOutline, 1.4));
    }
  }

  // Bomba de cloro: bola con brillo, boquilla y mecha (la chispa va en vivo)
  static void _paintBomb(Canvas c) {
    c.drawCircle(const Offset(0, 2), 11, _fill(GamePalette.bombShade));
    c.drawCircle(const Offset(-1.5, 0.5), 9.3, _fill(GamePalette.bomb));
    c.drawOval(Rect.fromCenter(center: const Offset(-4.5, -3), width: 4.5, height: 3), _fill(GamePalette.highlight));
    c.drawCircle(const Offset(0, 2), 11, _stroke(GamePalette.itemOutline, 2));
    final cap = RRect.fromRectAndRadius(const Rect.fromLTRB(-3.5, -12, 3.5, -8), const Radius.circular(1));
    c.drawRRect(cap, _fill(GamePalette.metal));
    c.drawRRect(cap, _stroke(GamePalette.itemOutline, 1.4));
    final fuse = Path()
      ..moveTo(0, -12)
      ..quadraticBezierTo(6, -15, _fuseTip.dx, _fuseTip.dy);
    c.drawPath(fuse, _stroke(GamePalette.fuse, 2.2));
  }

  // Bacteria: cuerpo con pinchos que ondulan, ojos enfadados y boca torcida
  static void _drawBacteria(Canvas c, double age) {
    const double half = 12;
    const int points = 10;
    _bacteriaPath.reset();
    for (int i = 0; i < points; i++) {
      final double angle = i * 2 * pi / points;
      final double wave = sin(age * 10.0 + i) * 2.5;
      final double r = half + (i.isEven ? 4.0 + wave : -1.5);
      final double px = cos(angle) * r;
      final double py = sin(angle) * r;
      if (i == 0) {
        _bacteriaPath.moveTo(px, py);
      } else {
        _bacteriaPath.lineTo(px, py);
      }
    }
    _bacteriaPath.close();
    c.drawPath(_bacteriaPath, _bacteriaShadePaint);
    c.drawCircle(const Offset(-1.5, -1.5), half * 0.82, _bacteriaPaint);
    c.drawPath(_bacteriaPath, _bacteriaOutlinePaint);
    for (final side in const [-1.0, 1.0]) {
      final eye = Offset(4.2 * side, -1.5);
      c.drawCircle(eye, 3.6, _eyeWhitePaint);
      c.drawCircle(eye, 3.6, _bacteriaThinPaint);
      c.drawCircle(eye + Offset(-0.6 * side, 0.8), 1.7, _pupilPaint);
      c.drawLine(Offset(7.5 * side, -7), Offset(2 * side, -4.6), _bacteriaOutlinePaint);
    }
    c.drawArc(Rect.fromCenter(center: const Offset(0, 6.5), width: 7, height: 4.5), pi * 1.15, pi * 0.7, false, _bacteriaThinPaint);
  }
}
