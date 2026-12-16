import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../game_palette.dart';
import '../shared_game_components.dart' show GameAudio, FloatingTextComponent, PoopBlink, PoopSkinDrawer;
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
    final bool isBad = item.type == CatchItemType.bacteria || item.type == CatchItemType.chlorineBomb;
    // Lo bueno se hunde en el agua (solo se ve: ya no choca y ya puntúa); lo
    // malo desaparece al tocar el asiento
    if (isBad) {
      item.removeFromParent();
    } else {
      item.swallow();
    }
    
    if (isBad) {
      if (toilet.hasShield) {
        toilet.hasShield = false;
        toilet.startHitFlash();
        addFloatingText("¡Escudo Roto!", item.position, Colors.blue);
        GameAudio.play('hit.wav', volume: 0.8);
      } else {
        lives--;
        toilet.hurt();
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
      toilet.celebrate();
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
  // El cielo y sus adornos solo cambian con el nivel, el modo fiebre y el
  // tamaño de la pantalla: se graban en un Picture y se regeneran solo
  // entonces. Los destellos titilan y se pintan en cada frame.
  ui.Picture? _staticLayer;
  int _builtLevel = -1;
  bool _builtFever = false;
  double _builtWidth = 0;
  double _builtHeight = 0;

  // Reloj de los destellos: avanza con el dt del juego (se para con la pausa)
  double _time = 0;

  // Destellos: posición relativa a la pantalla, radio y fase, fijos
  static final List<(double, double, double, double)> _sparkles = () {
    final r = Random(7);
    return [
      for (var i = 0; i < 16; i++) (r.nextDouble(), r.nextDouble() * 0.85, 2.5 + r.nextDouble() * 3, r.nextDouble() * 2 * pi),
    ];
  }();
  static final Paint _sparklePaint = Paint();

  /// Colores del cielo, de arriba a la izquierda a abajo a la derecha, según
  /// el nivel (o dorados en la fiebre)
  static (Color, Color) skyColors(int level, bool fever) {
    if (fever) return (const Color(0xFF92400E), const Color(0xFF4C1D95));
    return switch (level) {
      1 => (const Color(0xFF3B0764), const Color(0xFF1E3A8A)),
      2 => (const Color(0xFF1E3A8A), const Color(0xFF115E59)),
      3 => (const Color(0xFF312E81), const Color(0xFF701A75)),
      _ => (const Color(0xFF450A0A), const Color(0xFF3B0764)),
    };
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
  }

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
    _builtWidth = game.size.x;
    _builtHeight = game.size.y;
    final double w = game.size.x;
    final double h = game.size.y;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 1. Cielo en diagonal, como en la portada
    final (top, bottom) = skyColors(game.level, game.isFeverMode);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [top, bottom]),
    );

    // 2. Manchas de luz difusas
    final r = Random(3);
    final glow = Paint();
    for (var i = 0; i < 6; i++) {
      glow.color = Colors.white.withAlpha(7 + r.nextInt(8));
      canvas.drawCircle(Offset(r.nextDouble() * w, r.nextDouble() * h), 40 + r.nextDouble() * 70, glow);
    }

    // 3. Cuadraditos de colores, más abajo y en los lados
    final pixel = Paint();
    for (var i = 0; i < 40; i++) {
      // El color se sortea también en la fiebre, para que los cuadraditos no
      // cambien de sitio al entrar o salir de ella
      final Color rainbow = GamePalette.rainbow[r.nextInt(GamePalette.rainbow.length)];
      final Color color = game.isFeverMode ? GamePalette.gold : rainbow;
      pixel.color = color.withAlpha(50 + r.nextInt(60));
      final double x = r.nextBool() ? r.nextDouble() * w * 0.3 : w - r.nextDouble() * w * 0.3;
      final double y = h * (0.35 + 0.65 * r.nextDouble());
      final double side = 2 + r.nextInt(4).toDouble();
      canvas.drawRect(Rect.fromLTWH(x.roundToDouble(), y.roundToDouble(), side, side), pixel);
    }

    _staticLayer = recorder.endRecording();
  }

  @override
  void render(Canvas canvas) {
    if (_staticLayer == null ||
        _builtLevel != game.level ||
        _builtFever != game.isFeverMode ||
        _builtWidth != game.size.x ||
        _builtHeight != game.size.y) {
      _rebuildStaticLayer();
    }
    canvas.drawPicture(_staticLayer!);

    // Destellos que titilan (dorados en la fiebre)
    final Color color = game.isFeverMode ? GamePalette.bolt : Colors.white;
    for (final (x, y, radius, phase) in _sparkles) {
      final double a = 0.5 + 0.5 * sin(_time * 2.5 + phase);
      _sparklePaint.color = color.withAlpha((40 + 170 * a).toInt());
      PoopSkinDrawer.drawSparkle(canvas, Offset(x * game.size.x, y * game.size.y), radius * (0.6 + 0.4 * a), _sparklePaint);
    }
  }
}

class ToiletPlayer extends PositionComponent with HasGameReference<CacaCatchFlameGame>, CollisionCallbacks {
  bool hasShield;
  ui.Image? cachedToiletImage;

  // Reloj de las animaciones: avanza con el dt del juego (se para con la pausa)
  double _time = 0;
  double _sinceCatch = 10; // desde el último objeto bueno tragado (rebote)
  double _happyLeft = 0; // cara contenta
  double _hurtLeft = 0; // cara de dolor
  double _flashLeft = 0; // destello (rojo al hacerse daño, blanco si el escudo lo para)
  bool _redFlash = false;
  double _tilt = 0; // inclinación al moverse, solo visual
  double _lastX = double.nan;
  final PoopBlink _blink = PoopBlink();

  static const double happyDuration = 0.35;
  static const double hurtDuration = 0.6;
  static const double flashDuration = 0.18;
  static const double maxTilt = 0.18;

  bool get isBlinking => _blink.isClosed;
  bool get isHappy => _happyLeft > 0;
  bool get isHurt => _hurtLeft > 0;
  bool get isFlashing => _flashLeft > 0;
  double get tilt => _tilt;

  // Textura: el váter llega por arriba más allá del componente (la tapa
  // levantada); [_textureOrigin] es el centro del componente dentro de ella
  static const double _textureWidth = 80;
  static const double _textureHeight = 96;
  static const Offset _textureOrigin = Offset(40, 62);

  ToiletPlayer({required this.hasShield}) {
    size = Vector2(60, 60);
    anchor = Anchor.center;
    add(RectangleHitbox(size: Vector2(44, 20), position: Vector2(8, 0))); // Hitbox en el asiento
  }

  @override
  Future<void> onLoad() async {
    // Textura compartida entre partidas; se libera al salir del Modo Juanito.
    // La cara no va en ella: cambia de expresión y se pinta en cada frame
    cachedToiletImage = await SpriteCache.getOrCreate('caca_toilet', _textureWidth, _textureHeight, (canvas) {
      canvas.translate(_textureOrigin.dx, _textureOrigin.dy);
      _paintToilet(canvas);
    });
  }

  @override
  void update(double dt) {
    super.update(dt);
    tickAnimation(dt);
  }

  /// Avanza las animaciones (no depende del juego): parpadeo, expresiones,
  /// destello, rebote e inclinación según cuánto se ha movido desde el frame
  /// anterior
  void tickAnimation(double dt) {
    _time += dt;
    _sinceCatch += dt;
    _blink.tick(dt);
    if (_happyLeft > 0) _happyLeft -= dt;
    if (_hurtLeft > 0) _hurtLeft -= dt;
    if (_flashLeft > 0) _flashLeft -= dt;
    if (dt > 0) {
      final double vx = _lastX.isNaN ? 0 : (position.x - _lastX) / dt;
      _lastX = position.x;
      final double target = (vx * 0.0006).clamp(-maxTilt, maxTilt);
      _tilt += (target - _tilt) * min(1.0, dt * 12);
    }
  }

  /// Ha tragado algo bueno: rebota y pone cara contenta
  void celebrate() {
    _sinceCatch = 0;
    _happyLeft = happyDuration;
  }

  /// Se ha hecho daño: destello rojo y cara de dolor
  void hurt() {
    _hurtLeft = hurtDuration;
    _happyLeft = 0;
    _flashLeft = flashDuration;
    _redFlash = true;
  }

  /// El escudo ha parado el golpe: destello blanco
  void startHitFlash() {
    _flashLeft = flashDuration;
    _redFlash = false;
  }

  /// Escala (ancho, alto) del rebote al tragar, [sinceCatch] segundos después:
  /// se aplasta, rebota un poco y vuelve a su tamaño
  static (double, double) gulp(double sinceCatch) {
    final double s = 0.14 * exp(-9 * sinceCatch) * cos(16 * sinceCatch);
    return (1 + 0.6 * s, 1 - s);
  }

  // Paints y Path fijos (REN-4: antes las auras creaban Paints en cada frame)
  static final Paint _shieldPaint = Paint()..color = Colors.blueAccent.withAlpha(70);
  static final Paint _shieldBorderPaint = Paint()
    ..color = Colors.blueAccent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  static final Paint _frenzyPaint = Paint()..color = Colors.cyanAccent.withAlpha(70);
  static final Paint _feverPaint = Paint()..color = Colors.amber.withAlpha(90);
  static final Paint _whiteFlashPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0xDDFFFFFF), BlendMode.srcATop);
  static final Paint _redFlashPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0xAAEF4444), BlendMode.srcATop);
  static final Paint _eyePaint = Paint()..color = GamePalette.eye;
  static final Paint _eyeLinePaint = Paint()
    ..color = GamePalette.eye
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Paint _mouthPaint = Paint()
    ..color = GamePalette.eye
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round;
  static final Paint _highlightPaint = Paint()..color = Colors.white;
  static final Paint _cheekPaint = Paint()..color = GamePalette.cheek;
  static final Paint _tonguePaint = Paint()..color = GamePalette.tongue;
  static final Path _facePath = Path();

  // Las auras rodean el váter entero, tapa incluida
  static const Offset _auraCenter = Offset(0, -12);
  /// Centro del asiento y del agua (y casi del hitbox), respecto al del
  /// componente
  static const Offset seatCenter = Offset(0, -21);

  @override
  void render(Canvas canvas) {
    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);

    final double pulse = 1.5 * sin(_time * 5);
    if (hasShield) {
      canvas.drawCircle(_auraCenter, 42 + pulse, _shieldPaint);
      canvas.drawCircle(_auraCenter, 42 + pulse, _shieldBorderPaint);
    }
    if (game.isSodaFrenzy) canvas.drawCircle(_auraCenter, 44 + pulse, _frenzyPaint);
    if (game.isFeverMode) canvas.drawCircle(_auraCenter, 40 + pulse, _feverPaint);

    // Se inclina girando sobre el asiento, que así no se aparta del hitbox,
    // y rebota desde el pie (y = 30); el hitbox no se mueve
    canvas.translate(seatCenter.dx, seatCenter.dy);
    canvas.rotate(_tilt);
    canvas.translate(-seatCenter.dx, -seatCenter.dy);
    final (sx, sy) = gulp(_sinceCatch);
    canvas.translate(0, size.y / 2);
    canvas.scale(sx, sy);
    canvas.translate(0, -size.y / 2);

    final img = cachedToiletImage;
    if (img != null) {
      final Paint? flash = isFlashing ? (_redFlash ? _redFlashPaint : _whiteFlashPaint) : null;
      SpriteCache.draw(canvas, img, -_textureOrigin, flash);
    }
    _drawFace(canvas);
    canvas.restore();
  }

  static const Offset _eyeL = Offset(-7.5, -3.5);
  static const Offset _eyeR = Offset(7.5, -3.5);

  void _drawFace(Canvas c) {
    c.drawOval(Rect.fromCenter(center: const Offset(-13.5, 2.5), width: 6, height: 3.6), _cheekPaint);
    c.drawOval(Rect.fromCenter(center: const Offset(13.5, 2.5), width: 6, height: 3.6), _cheekPaint);
    if (isHurt) {
      // Ojos > < y boca ondulada
      _facePath
        ..reset()
        ..moveTo(-10, -6.5)
        ..lineTo(-5.5, -3.5)
        ..lineTo(-10, -0.5)
        ..moveTo(10, -6.5)
        ..lineTo(5.5, -3.5)
        ..lineTo(10, -0.5);
      c.drawPath(_facePath, _eyeLinePaint);
      _facePath
        ..reset()
        ..moveTo(-5, 4.5)
        ..quadraticBezierTo(-2.5, 2.5, 0, 4.5)
        ..quadraticBezierTo(2.5, 6.5, 5, 4.5);
      c.drawPath(_facePath, _mouthPaint);
    } else if (isHappy) {
      // Ojos ^ ^ y boca abierta con lengua
      for (final eye in const [_eyeL, _eyeR]) {
        c.drawArc(Rect.fromCenter(center: eye + const Offset(0, 1), width: 6, height: 5), pi, pi, false, _eyeLinePaint);
      }
      _facePath
        ..reset()
        ..moveTo(-5.5, 1.5)
        ..quadraticBezierTo(0, 12, 5.5, 1.5)
        ..close();
      c.drawPath(_facePath, _eyePaint);
      c.drawOval(Rect.fromCenter(center: const Offset(0, 5.8), width: 4.5, height: 2.6), _tonguePaint);
    } else {
      if (isBlinking) {
        for (final eye in const [_eyeL, _eyeR]) {
          c.drawArc(Rect.fromCenter(center: eye - const Offset(0, 1), width: 6, height: 4), 0, pi, false, _eyeLinePaint);
        }
      } else {
        for (final eye in const [_eyeL, _eyeR]) {
          c.drawOval(Rect.fromCenter(center: eye, width: 4.6, height: 6), _eyePaint);
          c.drawCircle(eye + const Offset(-0.9, -1.4), 1.2, _highlightPaint);
          c.drawCircle(eye + const Offset(1, 1.3), 0.6, _highlightPaint);
        }
      }
      c.drawArc(Rect.fromCenter(center: const Offset(0, 1.5), width: 8, height: 5.5), 0.15 * pi, 0.7 * pi, false, _mouthPaint);
    }
  }

  /// El váter sin la cara, centrado en el centro del componente: tapa
  /// levantada, pie, taza y asiento con el agua, en tonos planos con contorno
  static void _paintToilet(Canvas c) {
    final outline = Paint()
      ..color = GamePalette.toiletOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round;
    final base = Paint()..color = GamePalette.toilet;
    final shade = Paint()..color = GamePalette.toiletShade;

    // Sombra plana: la silueta en el tono oscuro y encima la misma, movida
    // hacia la luz (arriba a la izquierda), recortada a la silueta
    void cel(Path p, Offset light) {
      c.save();
      c.clipPath(p);
      c.drawPath(p, shade);
      c.drawPath(p.shift(light), base);
      c.restore();
      c.drawPath(p, outline);
    }

    // 1. Tapa levantada, detrás del asiento, con su borde interior
    cel(Path()..addRRect(RRect.fromLTRBR(-15, -56, 15, -17, const Radius.circular(15))), const Offset(-3, -2));
    c.drawRRect(RRect.fromLTRBR(-10, -50, 10, -24, const Radius.circular(10)), shade);
    c.drawRRect(
        RRect.fromLTRBR(-10, -50, 10, -24, const Radius.circular(10)),
        Paint()
          ..color = GamePalette.toiletOutline.withAlpha(110)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);

    // 2. Pie
    cel(
        Path()
          ..moveTo(-9, 12)
          ..lineTo(-12, 24)
          ..lineTo(12, 24)
          ..lineTo(9, 12)
          ..close(),
        const Offset(-3, 0));
    cel(Path()..addRRect(RRect.fromLTRBR(-15, 23, 15, 28.5, const Radius.circular(2.5))), const Offset(-3, -1));

    // 3. Taza
    cel(
        Path()
          ..moveTo(-24, -21)
          ..cubicTo(-24, -2, -18, 12, -9, 15)
          ..lineTo(9, 15)
          ..cubicTo(18, 12, 24, -2, 24, -21)
          ..close(),
        const Offset(-4, -3));

    // 4. Asiento con el agua
    final seat = Rect.fromCenter(center: const Offset(0, -21), width: 50, height: 18);
    cel(Path()..addOval(seat), const Offset(-2, -1.5));
    final water = Rect.fromCenter(center: const Offset(0, -21), width: 36, height: 10);
    c.drawOval(water, Paint()..color = GamePalette.toiletWater);
    c.drawOval(Rect.fromCenter(center: const Offset(-6, -22.5), width: 12, height: 3), Paint()..color = GamePalette.toiletWaterLight);
    c.drawOval(
        water,
        Paint()
          ..color = GamePalette.toiletOutline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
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
  // todos a la vez (los tests pueden fijarla)
  final double _swayPhase;
  static final Random _rng = Random();

  static const double textureSize = 48;
  static const double poopSize = 24;

  // Al tragarlo, el váter se lo lleva hasta el agua y lo encoge
  static const double swallowDuration = 0.14;
  double _swallowAge = -1; // < 0: todavía cae
  final Vector2 _swallowFrom = Vector2.zero();
  bool get isSwallowed => _swallowAge >= 0;

  FallingItem({required this.type, required this.speed, required this.skin, double? swayPhase})
      : _swayPhase = swayPhase ?? _rng.nextDouble() * 2 * pi {
    size = Vector2(30, 30);
    anchor = Anchor.center;
    add(CircleHitbox(radius: 12, position: Vector2(3, 3)));
  }

  /// Giro del balanceo al caer
  static double swayAngle(double age, double phase) => sin(age * 3 + phase) * 0.22;

  /// El váter se lo traga: deja de caer y de chocar, y en [swallowDuration]
  /// llega al agua encogiéndose y desaparece
  void swallow() {
    _swallowAge = 0;
    _swallowFrom.setFrom(position);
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
    await Future.wait([for (final type in CatchItemType.values) _texture(type, skin)]);
  }

  @override
  Future<void> onLoad() async {
    cachedImage = await _texture(type, skin);
  }

  @override
  void update(double dt) {
    super.update(dt);
    age += dt;

    if (isSwallowed) {
      _swallowAge += dt;
      if (_swallowAge >= swallowDuration) {
        removeFromParent();
        return;
      }
      // Cae deprisa al agua del váter (que puede estar moviéndose) y frena
      final double t = _swallowAge / swallowDuration;
      final double k = 1 - (1 - t) * (1 - t);
      final Vector2 toilet = game.toilet.position;
      position.setValues(
        _swallowFrom.x + (toilet.x + ToiletPlayer.seatCenter.dx - _swallowFrom.x) * k,
        _swallowFrom.y + (toilet.y + ToiletPlayer.seatCenter.dy - _swallowFrom.y) * k,
      );
      return;
    }
    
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
    if (other is ToiletPlayer && !isSwallowed) {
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
    if (isSwallowed) {
      // Encoge sobre todo al final, cuando ya está en el agua
      final double t = _swallowAge / swallowDuration;
      final double shrink = 1 - t * t;
      canvas.scale(shrink, shrink);
    }
    if (type == CatchItemType.bacteria) {
      _drawBacteria(canvas, age);
    } else {
      canvas.rotate(swayAngle(age, _swayPhase));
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
