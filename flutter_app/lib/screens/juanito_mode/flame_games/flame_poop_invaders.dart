import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../shared_game_components.dart' show PoopBlink, PoopSkinDrawer, GameAudio, FloatingTextComponent;
import '../../../models/achievement.dart';
import 'sprite_rasterizer.dart';

// REN-4: un único generador para todo el juego; antes se creaba un Random()
// por enemigo, láser, partícula y frame
final Random _rng = Random();

class PoopInvadersFlameGame extends FlameGame with PanDetector, HasCollisionDetection {
  final String equippedSkin;
  final bool hasInitialTripleShot;
  final bool hasInitialBurstShot;
  final bool hasInitialShield;
  final AchievementCategory? activeBuffCategory;

  final void Function(int) onGameOver;
  final void Function(int) onAddKcoins;
  final void Function(int) onScoreChanged;
  final void Function(int) onLivesChanged;
  final void Function(int) onWaveChanged;
  final void Function(double) onTimeChanged;
  // Se llama una vez al vencer al Virus Supremo (logro invaders_champion)
  final void Function()? onVirusDefeated;

  late PlayerShip player;
  late DeepSpaceBackground sky;

  int score = 0;
  int lives = 5;
  int maxLives = 5;
  int wave = 1;
  double gameTimeSeconds = 0.0;
  
  // Boss state
  bool isBossActive = false;
  int nextBossIndex = 1;
  final List<int> bossSpawnTimes = [30, 75, 135, 210, 295, 390, 495, 610];
  // El 4.º jefe (a los 210 s) es el Virus Supremo; después siguen los normales
  static const int virusBossNumber = 4;
  double ufoTimer = 0.0;

  // Gracia al inicio de cada oleada: durante estos segundos los enemigos no
  // disparan (evita muertes injustas nada más aparecer, sobre todo tras un jefe)
  double waveGraceTimer = 0.0;

  // Screen shake state
  double shakeTimer = 0.0;
  double shakeIntensity = 0.0;

  PoopInvadersFlameGame({
    required this.equippedSkin,
    required this.hasInitialTripleShot,
    required this.hasInitialBurstShot,
    this.hasInitialShield = false,
    required this.activeBuffCategory,
    required this.onGameOver,
    required this.onAddKcoins,
    required this.onScoreChanged,
    required this.onLivesChanged,
    required this.onWaveChanged,
    required this.onTimeChanged,
    this.onVirusDefeated,
  });

  @override
  Future<void> onLoad() async {
    super.onLoad();

    if (activeBuffCategory == AchievementCategory.games) {
      lives++;
      maxLives++; // El corazón 💖 no debe restar la vida extra del buff al hacer clamp
    }

    // Background
    sky = DeepSpaceBackground();
    add(sky);

    // Player
    player = PlayerShip(
      skin: equippedSkin,
      startTriple: hasInitialTripleShot,
      startBurst: hasInitialBurstShot,
    );
    player.hasShield = hasInitialShield; // Seguro de Vida de la tienda
    player.position = Vector2(size.x / 2, size.y * 0.86);
    add(player);

    _spawnWave();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (paused) return;

    gameTimeSeconds += dt;
    ufoTimer += dt;
    if (waveGraceTimer > 0) waveGraceTimer -= dt;
    onTimeChanged(gameTimeSeconds);

    if (shakeTimer > 0) {
      shakeTimer -= dt;
      if (shakeTimer <= 0) shakeIntensity = 0.0;
    }

    // Boss spawning logic
    if (nextBossIndex - 1 < bossSpawnTimes.length &&
        gameTimeSeconds >= bossSpawnTimes[nextBossIndex - 1] &&
        !isBossActive) {
      _spawnBoss(nextBossIndex);
      nextBossIndex++;
    }

    // Normal wave progression (only if no boss is active)
    if (!isBossActive) {
      bool hasEnemies = children.whereType<InvaderEnemy>().isNotEmpty;
      if (!hasEnemies) {
        // Recompensa plana con crecimiento suave: wave*20 acumulaba ~1100 K$
        // en 10 oleadas y rompía la economía frente al resto de juegos
        onAddKcoins(10 + wave * 2);
        wave++;
        onWaveChanged(wave);
        _spawnWave();
      }
    }

    // Golden UFO Spawner
    if (ufoTimer > 25.0) {
      if (_rng.nextDouble() < 0.4 && !isBossActive) {
        add(InvaderEnemy(type: 'ufo', maxHp: 3, bossType: 'none', visualType: 'ufo')
          ..position = Vector2(-20, size.y * 0.06)
          ..velocity = Vector2(100.0, 0));
        addFloatingText('🛸 ¡OVNI DEL BOTÍN!', Vector2(size.x / 2, size.y * 0.1), Colors.yellowAccent);
      }
      ufoTimer = 0.0;
    }
  }

  void _spawnWave() {
    addFloatingText('¡OLEADA $wave! 👾', Vector2(size.x / 2, size.y * 0.45), Colors.greenAccent, size: 24);

    // Respiro al empezar la oleada: nadie dispara durante ~1.4 s. Importa sobre
    // todo en la oleada que sigue a un jefe, que antes te mataba al aparecer.
    waveGraceTimer = 1.4;

    // Reducir cantidad de enemigos para un gameplay más calmado
    int cols = wave == 1 ? 3 : (wave == 2 ? 4 : 3);
    int rows = wave < 3 ? 1 : 2;
    // Escalado de velocidad más suave para evitar locura en oleadas altas
    double speedX = 40.0 + wave * 3.5;
    bool isAlienWave = nextBossIndex > 1;
    double startX = size.x * (1 - (cols - 1) * 0.17) / 2;

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        String type = (r == 0 && wave > 1) ? 'fast' : 'normal';
        add(InvaderEnemy(
          type: type,
          maxHp: isAlienWave ? 2 : 1,
          bossType: 'none',
          visualType: isAlienWave ? 'alien' : 'bacteria',
        )
          ..position = Vector2(startX + c * (size.x * 0.17), size.y * 0.12 + r * (size.y * 0.12))
          ..velocity = Vector2(c % 2 == 0 ? speedX : -speedX, 0));
      }
    }
  }

  void _spawnBoss(int bossNumber) {
    final isVirus = bossNumber == virusBossNumber;
    addFloatingText('⚠️ ¡ALERTA DE JEFE FINAL! ⚠️', Vector2(size.x / 2, size.y * 0.45), Colors.redAccent, size: 24);
    if (isVirus) {
      addFloatingText('☣️ ¡EL VIRUS SUPREMO! ☣️', Vector2(size.x / 2, size.y * 0.52), InvaderEnemy.virusColor, size: 20);
    }

    // Clear normal enemies
    for (var enemy in children.whereType<InvaderEnemy>()) {
      enemy.die(silent: true);
    }

    isBossActive = true;

    String bType = 'fire';
    int maxHp = isVirus ? 80 : 26 + bossNumber * 8;
    if (activeBuffCategory == AchievementCategory.social) {
      maxHp = (maxHp * 0.85).toInt();
    }

    if (isVirus) {
      bType = 'virus';
    } else if (bossNumber == 2) {
      bType = 'electric';
    } else if (bossNumber == 3) {
      bType = 'acid';
    } else {
      final types = ['fire', 'electric', 'acid'];
      bType = types[(bossNumber - 1) % 3];
    }

    add(InvaderEnemy(
      type: 'boss',
      maxHp: maxHp,
      bossType: bType,
      visualType: 'poop', // Bosses use the big alien poop drawing
    )
      ..position = Vector2(size.x / 2, size.y * 0.18)
      ..velocity = Vector2(isVirus ? 70.0 : 80.0, 0));
  }

  @override
  void onPanUpdate(DragUpdateInfo info) {
    if (paused) return;
    
    double speedMultiplier = activeBuffCategory == AchievementCategory.stats ? 1.25 : 1.0;
    double deltaX = info.delta.global.x * speedMultiplier;
    double deltaY = info.delta.global.y * speedMultiplier;

    player.position.x = (player.position.x + deltaX).clamp(size.x * 0.08, size.x * 0.92);
    player.position.y = (player.position.y + deltaY).clamp(size.y * 0.15, size.y * 0.92);

    // Añadida inercia premium aerodinámica basada en el movimiento horizontal
    player.tiltAngle = (player.tiltAngle + deltaX * 0.015).clamp(-0.5, 0.5);
  }

  void hitPlayer() {
    if (player.hasShield) {
      player.hasShield = false;
      addFloatingText('¡ESCUDO ROTO! 🫧', player.position.clone()..y -= 30, Colors.blueAccent);
      HapticFeedback.heavyImpact();
      shakeScreen(duration: 0.25, intensity: 8.0);
    } else {
      lives--;
      onLivesChanged(lives);
      addFloatingText('💔 -1 Vida', player.position.clone()..y -= 30, Colors.redAccent);
      HapticFeedback.vibrate();
      shakeScreen(duration: 0.35, intensity: 12.0);
      
      if (lives <= 0) {
        triggerGameOver();
      }
    }
  }

  void addScore(int points) {
    score += points;
    onScoreChanged(score);
  }

  void triggerGameOver() {
    pauseEngine();
    onGameOver(score);
  }

  void addFloatingText(String text, Vector2 pos, Color color, {double size = 14.0}) {
    add(FloatingTextComponent(text: text, color: color, fontSize: size, wobble: true)..position = pos);
  }

  void spawnLaser({required Vector2 pos, required double vy, double vx = 0, required bool fromPlayer, String type = 'normal'}) {
    add(LaserComponent(vy: vy, vx: vx, fromPlayer: fromPlayer, type: type)..position = pos.clone());
  }

  void spawnParticles(Vector2 pos, String emoji, int count, {double speed = 1.0}) {
    for (int i = 0; i < count; i++) {
      add(GameParticleComponent(emoji: emoji, speedMod: speed)..position = pos.clone());
    }
  }

  void shakeScreen({double duration = 0.2, double intensity = 6.0}) {
    shakeTimer = duration;
    shakeIntensity = intensity;
  }

  // Elimina los láseres enemigos en vuelo (se usa al morir un jefe para que la
  // oleada siguiente no empiece con proyectiles cayendo encima del jugador).
  void clearEnemyLasers() {
    for (final laser in children.whereType<LaserComponent>().where((l) => !l.fromPlayer).toList()) {
      laser.removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    if (shakeTimer > 0) {
      final dx = (_rng.nextDouble() - 0.5) * 2 * shakeIntensity;
      final dy = (_rng.nextDouble() - 0.5) * 2 * shakeIntensity;
      canvas.save();
      canvas.translate(dx, dy);
      super.render(canvas);
      canvas.restore();
    } else {
      super.render(canvas);
    }
  }
}

// --- COMPONENTS ---

class DeepSpaceBackground extends PositionComponent with HasGameReference<PoopInvadersFlameGame> {
  final List<GameStar> _stars = [];

  // Fondo y rejilla son estáticos: se graban una vez en un Picture en vez de
  // regenerar el gradiente y ~40 drawLine con sus Paint en cada frame.
  ui.Picture? _staticLayer;

  @override
  void onMount() {
    super.onMount();
    for (int i = 0; i < 40; i++) {
      _stars.add(GameStar(
        x: _rng.nextDouble() * game.size.x,
        y: _rng.nextDouble() * game.size.y,
        speed: 20.0 + _rng.nextDouble() * 80.0,
        size: 0.5 + _rng.nextDouble() * 2.0,
      ));
    }
    _rebuildStaticLayer();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (isMounted) _rebuildStaticLayer();
  }

  @override
  void onRemove() {
    _staticLayer?.dispose();
    _staticLayer = null;
    super.onRemove();
  }

  void _rebuildStaticLayer() {
    _staticLayer?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final bgPaint = Paint()..color = const Color(0xFF030712);
    canvas.drawRect(Rect.fromLTWH(0, 0, game.size.x, game.size.y), bgPaint);

    // Neon grid
    final gridPaint = Paint()..color = Colors.greenAccent.withAlpha(8)..strokeWidth = 0.5;
    for (double i = 0; i < game.size.x; i += 40) {
      canvas.drawLine(Offset(i, 0), Offset(i, game.size.y), gridPaint);
    }
    for (double j = 0; j < game.size.y; j += 40) {
      canvas.drawLine(Offset(0, j), Offset(game.size.x, j), gridPaint);
    }

    _staticLayer = recorder.endRecording();
  }

  @override
  void update(double dt) {
    super.update(dt);
    for (var star in _stars) {
      star.y += star.speed * dt;
      if (star.y > game.size.y) {
        star.y = 0;
        star.x = _rng.nextDouble() * game.size.x;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    final staticLayer = _staticLayer;
    if (staticLayer != null) canvas.drawPicture(staticLayer);

    for (var star in _stars) {
      canvas.drawCircle(Offset(star.x, star.y), star.size, star.paint);
    }
  }
}

class GameStar {
  double x, y, speed;
  final double size;
  // El brillo solo depende del tamaño: un Paint por estrella, no por frame (REN-4)
  final Paint paint;
  GameStar({required this.x, required this.y, required this.speed, required this.size})
      : paint = Paint()..color = Colors.white.withAlpha((150 * (size / 2.5)).clamp(40, 255).toInt());
}

class PlayerShip extends PositionComponent with HasGameReference<PoopInvadersFlameGame>, CollisionCallbacks {
  final String skin;
  double tiltAngle = 0;
  double fireCooldown = 0;
  
  double tripleShotTime = 0;
  double burstShotTime = 0;
  bool hasShield = false;

  // Tiempo acumulado con dt para animar los propulsores y los efectos de la
  // skin (no avanza en pausa y evita leer el reloj del sistema en cada frame)
  double _flameTime = 0;
  final PoopBlink _blink = PoopBlink();

  bool get isBlinking => _blink.isClosed;

  // El váter (igual para todas las skins) y el piloto, en texturas aparte para
  // pintar entre medias los efectos de la skin en vivo
  ui.Image? cachedShipImage;
  ui.Image? cachedPilotImage;
  ui.Image? cachedPilotBlinkImage;

  // Centro del piloto respecto al de la nave, y su tamaño
  static const Offset _pilotOffset = Offset(0, -11);
  static const double _pilotSize = 32;

  PlayerShip({required this.skin, bool startTriple = false, bool startBurst = false}) {
    size = Vector2(60, 60);
    anchor = Anchor.center;
    add(CircleHitbox(radius: 20));

    if (startTriple) tripleShotTime = 6.0;
    if (startBurst) burstShotTime = 6.0;
  }

  @override
  Future<void> onLoad() async {
    // Texturas compartidas entre partidas; se liberan al salir del modo. Antes
    // el piloto iba en la textura del váter con sus efectos (llamas de 🔥…),
    // que quedaban congelados
    cachedShipImage = await SpriteCache.getOrCreate('invaders_ship', 100, 100, (canvas) {
      _drawToiletVectorStatic(canvas, const Offset(50, 50), 60);
    });
    cachedPilotImage = await SpriteCache.getOrCreate('invaders_pilot|$skin', 64, 64, (canvas) {
      PoopSkinDrawer.drawPoop(canvas, const Offset(32, 32), _pilotSize, skin: skin, withEffects: false);
    });
    cachedPilotBlinkImage = await SpriteCache.getOrCreate('invaders_pilot|$skin|blink', 64, 64, (canvas) {
      PoopSkinDrawer.drawPoop(canvas, const Offset(32, 32), _pilotSize, skin: skin, withEffects: false, eyesClosed: true);
    });
  }

  /// Avanza el reloj de los propulsores, los efectos y el parpadeo (no
  /// depende del juego)
  void tickAnimation(double dt) {
    _flameTime += dt;
    _blink.tick(dt);
  }

  @override
  void update(double dt) {
    super.update(dt);

    tickAnimation(dt);
    tiltAngle *= 0.88; // Decaimiento suave de la inercia

    if (tripleShotTime > 0) tripleShotTime -= dt;
    if (burstShotTime > 0) burstShotTime -= dt;

    if (fireCooldown > 0) {
      fireCooldown -= dt;
    } else {
      // 0.30 s (antes 0.36): probado en el taller de minijuegos, se pedía más cadencia
      fireCooldown = burstShotTime > 0 ? 0.15 : 0.30;
      _fireLaser();
    }

    if (_rng.nextDouble() < 0.22) {
      game.spawnParticles(position.clone() + Vector2(0, 20), '🧼', 1, speed: 0.5);
    }
  }

  void _fireLaser() {
    // Sin háptico: el disparo es automático y continuo (hasta ~7/s con burst)
    // y vibrar en cada tick castigaba la batería sin aportar nada.
    double lSpeed = -400.0;
    
    if (tripleShotTime > 0) {
      game.spawnLaser(pos: position.clone() + Vector2(0, -25), vy: lSpeed, vx: 0, fromPlayer: true);
      game.spawnLaser(pos: position.clone() + Vector2(-15, -20), vy: lSpeed, vx: -80, fromPlayer: true);
      game.spawnLaser(pos: position.clone() + Vector2(15, -20), vy: lSpeed, vx: 80, fromPlayer: true);
    } else {
      game.spawnLaser(pos: position.clone() + Vector2(0, -25), vy: lSpeed, vx: 0, fromPlayer: true);
    }
    GameAudio.play('shoot.wav', volume: 0.06);
  }

  // Paints fijos compartidos (REN-4: antes se creaban en cada frame)
  static final Paint _shieldPaint = Paint()..color = Colors.blueAccent.withAlpha(60)..style = PaintingStyle.fill;
  static final Paint _shieldBorderPaint = Paint()..color = Colors.blueAccent..style = PaintingStyle.stroke..strokeWidth = 2.0;
  static final Paint _tripleProgressPaint = Paint()
    ..color = Colors.amberAccent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0;
  static final Paint _burstProgressPaint = Paint()
    ..color = Colors.cyanAccent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0;
  // Degradado de las llamas en una altura unidad: se escala con el lienzo a
  // la altura de cada frame, en vez de crear un ui.Gradient por frame
  static final Paint _flamePaint = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 1), [Colors.cyanAccent, Colors.blueAccent.withAlpha(0)]);

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);

    if (hasShield) {
      canvas.drawCircle(center, 44, _shieldPaint);
      canvas.drawCircle(center, 44, _shieldBorderPaint);
    }

    if (tripleShotTime > 0) {
      final rect = Rect.fromCircle(center: center, radius: 36);
      double sweepAngle = (tripleShotTime / 6.0) * 2 * pi;
      canvas.drawArc(rect, -pi / 2, sweepAngle, false, _tripleProgressPaint);
    }
    if (burstShotTime > 0) {
      final rect = Rect.fromCircle(center: center, radius: 32);
      double sweepAngle = (burstShotTime / 6.0) * 2 * pi;
      canvas.drawArc(rect, -pi / 2, sweepAngle, false, _burstProgressPaint);
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(tiltAngle);
    canvas.translate(-center.dx, -center.dy);

    // Dibujar propulsores animados (fuego) debajo de la nave
    _drawAnimatedFlames(canvas, center, 60);

    if (cachedShipImage != null) {
      SpriteCache.draw(canvas, cachedShipImage!, Offset(center.dx - 50, center.dy - 50));
    }

    // Piloto: efectos de detrás, cuerpo (con los ojos cerrados al parpadear) y
    // efectos de delante
    final pilot = center + _pilotOffset;
    PoopSkinDrawer.drawBackEffects(canvas, pilot, _pilotSize, skin: skin, time: _flameTime);
    final body = isBlinking ? (cachedPilotBlinkImage ?? cachedPilotImage) : cachedPilotImage;
    if (body != null) {
      SpriteCache.draw(canvas, body, pilot - const Offset(32, 32));
    }
    PoopSkinDrawer.drawFrontEffects(canvas, pilot, _pilotSize, skin: skin, time: _flameTime);

    canvas.restore();
  }

  void _drawAnimatedFlames(Canvas canvas, Offset center, double size) {
    final double half = size / 2;
    final double fireHeight = half * 0.55 + sin(_flameTime * 35.0) * 3.5;
    canvas.save();
    canvas.translate(0, center.dy + half * 0.9);
    canvas.scale(1, fireHeight);
    canvas.drawRect(Rect.fromLTWH(center.dx - half * 1.18, 0, 6, 1), _flamePaint);
    canvas.drawRect(Rect.fromLTWH(center.dx + half * 0.98, 0, 6, 1), _flamePaint);
    canvas.restore();
  }

  void _drawToiletVectorStatic(Canvas canvas, Offset center, double size) {
    final double half = size / 2;
    // Alas propulsoras laterales
    final wingPaint = Paint()
      ..shader = ui.Gradient.linear(Offset(center.dx - half, center.dy), Offset(center.dx + half, center.dy), [const Color(0xFF334155), const Color(0xFF64748B), const Color(0xFF334155)], [0.0, 0.5, 1.0]);
    final wingPath = Path()
      ..moveTo(center.dx - half * 0.35, center.dy + half * 0.2)..lineTo(center.dx - half * 1.3, center.dy + half * 0.75)..lineTo(center.dx - half * 1.15, center.dy + half * 1.0)..lineTo(center.dx - half * 0.25, center.dy + half * 0.85)
      ..moveTo(center.dx + half * 0.35, center.dy + half * 0.2)..lineTo(center.dx + half * 1.3, center.dy + half * 0.75)..lineTo(center.dx + half * 1.15, center.dy + half * 1.0)..lineTo(center.dx + half * 0.25, center.dy + half * 0.85);
    canvas.drawPath(wingPath, wingPaint);
    canvas.drawPath(wingPath, Paint()..color = Colors.cyanAccent..style = PaintingStyle.stroke..strokeWidth = 1.6);

    // Tanque
    final tankRect = Rect.fromLTWH(center.dx - half * 0.5, center.dy - half * 0.8, half * 1.0, half * 0.6);
    final tankPaint = Paint()..shader = ui.Gradient.linear(Offset(tankRect.left, tankRect.top), Offset(tankRect.right, tankRect.bottom), [const Color(0xFFE2E8F0), const Color(0xFF94A3B8)]);
    canvas.drawRRect(RRect.fromRectAndRadius(tankRect, const Radius.circular(5)), tankPaint);

    // Taza
    final bowlPaint = Paint()..shader = ui.Gradient.radial(Offset(center.dx - 6, center.dy + 2), half * 0.95, [Colors.white, const Color(0xFFE2E8F0), const Color(0xFFCBD5E1)], [0.0, 0.5, 1.0]);
    final Path bowlPath = Path()
      ..moveTo(center.dx - half * 0.65, center.dy - half * 0.1)..quadraticBezierTo(center.dx - half * 0.55, center.dy + half * 0.55, center.dx - half * 0.2, center.dy + half * 0.75)
      ..lineTo(center.dx + half * 0.2, center.dy + half * 0.75)..quadraticBezierTo(center.dx + half * 0.55, center.dy + half * 0.55, center.dx + half * 0.65, center.dy - half * 0.1)
      ..quadraticBezierTo(center.dx, center.dy + half * 0.12, center.dx - half * 0.65, center.dy - half * 0.1);
    canvas.drawPath(bowlPath, bowlPaint);

    // Aro
    final rimRect = Rect.fromCenter(center: Offset(center.dx, center.dy - half * 0.1), width: half * 1.35, height: half * 0.45);
    final rimPaint = Paint()..shader = ui.Gradient.linear(Offset(rimRect.left, rimRect.top), Offset(rimRect.right, rimRect.bottom), [const Color(0xFF64748B), const Color(0xFF1E293B)]);
    canvas.drawOval(rimRect, rimPaint);
    
    // Agua interior
    final innerRect = Rect.fromCenter(center: Offset(center.dx, center.dy - half * 0.1), width: half * 0.95, height: half * 0.28);
    final innerPaint = Paint()..shader = ui.Gradient.radial(Offset(center.dx, center.dy - half * 0.1), half * 0.5, [Colors.cyanAccent, const Color(0xFF0891B2)]);
    canvas.drawOval(innerRect, innerPaint);
  }
}

class LaserComponent extends PositionComponent with HasGameReference<PoopInvadersFlameGame>, CollisionCallbacks {
  double vy, vx;
  bool fromPlayer;
  String type; // 'normal', 'meteor', 'lightning', 'acid', 'acid_sub'

  LaserComponent({required this.vy, this.vx = 0, required this.fromPlayer, this.type = 'normal'}) {
    double lWidth = 6.0;
    double lHeight = 16.0;
    
    if (!fromPlayer) {
      if (type == 'meteor') { lWidth = 24.0; lHeight = 24.0; }
      else if (type == 'lightning') { lWidth = 7.0; lHeight = 20.0; }
      else if (type == 'acid' || type == 'acid_sub') { lWidth = 10.0; lHeight = 10.0; }
    }
    
    size = Vector2(lWidth, lHeight);
    anchor = Anchor.center;
    add(CircleHitbox(radius: lWidth / 2));
  }

  ui.Image? cachedLaserImage;

  // Tiempo de vuelo acumulado con dt (zigzag del rayo del jefe eléctrico)
  double _age = 0;

  @override
  Future<void> onLoad() async {
    // Solo existen ~6 variantes visuales de láser: la textura se comparte por
    // tipo entre instancias y partidas en vez de rasterizar en cada disparo
    // (con burst eran ~7 PictureRecorder→toImage por segundo).
    cachedLaserImage = await SpriteCache.getOrCreate(
      'invaders_laser|$type|$fromPlayer',
      size.x * 3,
      size.y * 3,
      (canvas) => _renderLaser(canvas, Offset(size.x * 1.5, size.y * 1.5)),
    );
  }

  void _disableAndPool() {
    removeFromParent();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _age += dt;

    double currentVy = vy;
    if (!fromPlayer && game.activeBuffCategory == AchievementCategory.locations) {
      currentVy *= 0.90;
    }

    if (!fromPlayer) {
      if (type == 'lightning') {
        vx = sin(_age * 20.0) * 250.0;
      } else if (type == 'acid' && position.y >= game.size.y * 0.5) {
        // Divide into 2
        game.spawnLaser(pos: position.clone(), vy: 200.0, vx: -100.0, fromPlayer: false, type: 'acid_sub');
        game.spawnLaser(pos: position.clone(), vy: 200.0, vx: 100.0, fromPlayer: false, type: 'acid_sub');
        game.spawnParticles(position.clone(), '🧪', 5);
        _disableAndPool();
        return;
      }
    }

    position.x += vx * dt;
    position.y += currentVy * dt;

    if (fromPlayer && _rng.nextDouble() < 0.22) {
      game.spawnParticles(position.clone(), '✨', 1, speed: 0.3);
    }

    if (position.y < -50 || position.y > game.size.y + 50 || position.x < -50 || position.x > game.size.x + 50) {
      _disableAndPool();
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    
    if (fromPlayer && other is InvaderEnemy) {
      other.hit();
      _disableAndPool();
    } else if (!fromPlayer && other is PlayerShip) {
      if (type == 'meteor') game.spawnParticles(position.clone(), '🔥', 15, speed: 3.0);
      game.hitPlayer();
      _disableAndPool();
    }
  }

  @override
  void render(Canvas canvas) {
    if (cachedLaserImage != null) {
      SpriteCache.draw(canvas, cachedLaserImage!, Offset(-size.x, -size.y));
    } else {
      _renderLaser(canvas, Offset(size.x / 2, size.y / 2));
    }
  }

  void _renderLaser(Canvas canvas, Offset lCenter) {
    Color laserColor = fromPlayer ? Colors.cyanAccent : Colors.purpleAccent;
    if (!fromPlayer) {
      if (type == 'meteor') {
        laserColor = Colors.orangeAccent;
      } else if (type == 'lightning') {
        laserColor = Colors.cyanAccent;
      } else if (type == 'acid' || type == 'acid_sub') {
        laserColor = Colors.greenAccent[400]!;
      }
    }

    final glowPaint = Paint()..color = laserColor.withAlpha(100)..maskFilter = const MaskFilter.blur(BlurStyle.solid, 4);

    if (type == 'meteor') {
      canvas.drawCircle(lCenter, size.x / 2 + 3, glowPaint);
      canvas.drawCircle(lCenter, size.x / 2, Paint()..shader = ui.Gradient.radial(lCenter, size.x / 2, [Colors.yellow, Colors.orangeAccent[700]!]));
    } else if (type == 'acid' || type == 'acid_sub') {
      canvas.drawCircle(lCenter, size.x / 2 + 2, glowPaint);
      canvas.drawCircle(lCenter, size.x / 2, Paint()..color = Colors.greenAccent[400]!);
    } else {
      // Trail
      final trailPaint = Paint()..shader = ui.Gradient.linear(Offset(lCenter.dx, lCenter.dy - size.y / 2), Offset(lCenter.dx, lCenter.dy + size.y * 2.0 * (fromPlayer ? 1 : -1)), [laserColor.withAlpha(180), laserColor.withAlpha(0)]);
      canvas.drawRect(Rect.fromCenter(center: Offset(lCenter.dx, lCenter.dy + size.y * 0.8 * (fromPlayer ? 1 : -1)), width: size.x * 0.6, height: size.y * 2.0), trailPaint);

      canvas.drawOval(Rect.fromCenter(center: lCenter, width: size.x, height: size.y), glowPaint);
      canvas.drawOval(Rect.fromCenter(center: lCenter, width: size.x / 2, height: size.y * 0.75), Paint()..color = Colors.white);
    }
  }
}

class InvaderEnemy extends PositionComponent with HasGameReference<PoopInvadersFlameGame>, CollisionCallbacks {
  String type;
  String bossType;
  String visualType;
  int hp;
  int maxHp;
  Vector2 velocity = Vector2.zero();
  
  double time = 0;
  double bossAttackTimer = 0;

  ui.Image? cachedEnemyImage;
  ui.Image? cachedDamagedEnemyImage;
  double hitFlashTimer = 0.0;

  // --- Virus Supremo (bossType 'virus') ---
  static const Color virusColor = Color(0xFFFF4FD8);
  // Rota los ataques de los tres jefes elementales, en este orden
  static const List<String> _virusOrder = ['fire', 'electric', 'acid'];
  static const double _virusAttackEvery = 1.8;
  int _virusRot = 0;
  // Altura sobre la que flota arriba y abajo
  double _baseY = 0;
  // Pinchos (giran) y cuerpo con cara y corona: se rasterizan una vez
  ui.Image? _virusSpikesImage;
  ui.Image? _virusBodyImage;

  bool get isVirus => bossType == 'virus';

  InvaderEnemy({
    required this.type,
    required this.maxHp,
    required this.bossType,
    required this.visualType,
  }) : hp = maxHp {
    double rSize = type == 'boss' ? (bossType == 'virus' ? 72.0 : 54.0) : (type == 'ufo' ? 40.0 : 22.0);
    size = Vector2(rSize, rSize);
    anchor = Anchor.center;
    add(CircleHitbox(radius: rSize / 2));
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _baseY = position.y;

    if (isVirus) {
      _virusSpikesImage = await SpriteCache.getOrCreate('invaders_virus|spikes', 100, 100, (canvas) => _drawVirusSpikes(canvas, const Offset(50, 50), size.x / 2));
      _virusBodyImage = await SpriteCache.getOrCreate('invaders_virus|body', 100, 100, (canvas) => _drawVirusBody(canvas, const Offset(50, 50), size.x / 2));
      return;
    }

    // Textura compartida por tipo visual entre todos los enemigos y partidas
    // (antes cada enemigo de cada oleada regeneraba la misma rasterización).
    // El buffer mide size.x * 2 para evitar recortes visuales de cilios/antenas/formas anchas
    final cacheKey = 'invaders_enemy|$visualType|$type|$bossType';
    cachedEnemyImage = await SpriteCache.getOrCreate(cacheKey, size.x * 2, size.y * 2, (canvas) {
      _drawEnemyVector(canvas, Offset(size.x, size.y), size.x / 2, isDamaged: false);
    });

    if (visualType == 'alien' || type == 'boss') {
      cachedDamagedEnemyImage = await SpriteCache.getOrCreate('$cacheKey|damaged', size.x * 2, size.y * 2, (canvas) {
        _drawEnemyVector(canvas, Offset(size.x, size.y), size.x / 2, isDamaged: true);
      });
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    time += dt;

    if (hitFlashTimer > 0) {
      hitFlashTimer -= dt;
    }

    if (type == 'boss') {
      double healthPct = hp / maxHp;
      double speedMultiplier = healthPct < 0.4 ? 1.5 : 1.0;
      position.x += velocity.x * speedMultiplier * dt;
      if (isVirus) position.y = _baseY + sin(time * 1.5) * 10.0;
    } else if (visualType == 'alien') {
      position.x += velocity.x * dt + sin(time * 5.0) * 1.5;
    } else {
      position.x += velocity.x * dt;
    }

    if (type == 'ufo') {
      if (position.x > game.size.x + 50) removeFromParent();
    } else if (position.x < size.x || position.x > game.size.x - size.x) {
      velocity.x = -velocity.x;
      if (type != 'boss') position.y += 20.0;
      position.x = position.x.clamp(size.x, game.size.x - size.x);
    }

    if (type == 'boss') {
      _bossAttacks(dt);
    } else if (type != 'ufo') {
      // Cadencia por enemigo aún más baja y con un tope más bajo
      // para evitar que se convierta en un infierno de balas.
      double shotsPerSecond = (0.03 + game.wave * 0.01).clamp(0.0, 0.15);
      if (game.waveGraceTimer <= 0 && _rng.nextDouble() < shotsPerSecond * dt) {
         game.spawnLaser(pos: position.clone()..y += size.y / 2, vy: 200.0, fromPlayer: false);
      }
      if (position.y >= game.size.y * 0.84) {
        game.triggerGameOver();
      }
    }
  }

  void _bossAttacks(double dt) {
    double healthPct = hp / maxHp;
    double attackCooldownMod = healthPct < 0.4 ? 1.6 : 1.0;
    bossAttackTimer += dt * attackCooldownMod;

    if (isVirus) {
      if (bossAttackTimer >= _virusAttackEvery) {
        bossAttackTimer = 0;
        _virusAttack(_virusOrder[_virusRot % 3]);
        _virusRot++;
      }
    } else if (bossType == 'fire' && bossAttackTimer >= 2.5) {
      bossAttackTimer = 0;
      game.spawnLaser(pos: Vector2(game.player.position.x, position.y + 30), vy: 120.0, fromPlayer: false, type: 'meteor');
      game.addFloatingText('🔥 ¡METEORITO! 🔥', position.clone()..y += 30, Colors.orangeAccent);
    } else if (bossType == 'electric' && bossAttackTimer >= 2.2) {
      bossAttackTimer = 0;
      game.spawnLaser(pos: position.clone()..y += 30, vy: 240.0, fromPlayer: false, type: 'lightning');
      game.addFloatingText('⚡ ¡RÁPIDO ZIGZAG! ⚡', position.clone()..y += 30, Colors.cyanAccent);
    } else if (bossType == 'acid' && bossAttackTimer >= 2.0) {
      bossAttackTimer = 0;
      game.spawnLaser(pos: position.clone()..x += (_rng.nextDouble() - 0.5) * 60, vy: 180.0, fromPlayer: false, type: 'acid');
    }

    // El Jefe lanza un láser básico aleatoriamente (~1 vez por segundo, o 2 si está furioso)
    double baseAttackChance = healthPct < 0.4 ? 2.0 : 1.0;
    final double shotOffset = isVirus ? 40.0 : 30.0; // el virus es más grande
    if (_rng.nextDouble() < baseAttackChance * dt) {
      game.spawnLaser(pos: position.clone()..y += shotOffset, vy: 220.0, fromPlayer: false);
      if (healthPct < 0.4) {
        // Disparos en diagonal extra cuando está furioso
        game.spawnLaser(pos: position.clone()..y += shotOffset, vy: 200.0, vx: -60.0, fromPlayer: false);
        game.spawnLaser(pos: position.clone()..y += shotOffset, vy: 200.0, vx: 60.0, fromPlayer: false);
      }
    }
  }

  // El Virus Supremo usa por turnos el ataque de cada jefe elemental
  void _virusAttack(String element) {
    final double y = position.y + 40;
    if (element == 'fire') {
      game.spawnLaser(pos: Vector2(game.player.position.x, y), vy: 120.0, fromPlayer: false, type: 'meteor');
      game.addFloatingText('🔥 ¡METEORITO! 🔥', Vector2(position.x, y), Colors.orangeAccent);
    } else if (element == 'electric') {
      game.spawnLaser(pos: Vector2(position.x, y), vy: 240.0, fromPlayer: false, type: 'lightning');
      game.addFloatingText('⚡ ¡RÁPIDO ZIGZAG! ⚡', Vector2(position.x, y), Colors.cyanAccent);
    } else {
      game.spawnLaser(pos: Vector2(position.x + (_rng.nextDouble() - 0.5) * 60, y), vy: 180.0, fromPlayer: false, type: 'acid');
      game.addFloatingText('🧪 ¡ÁCIDO! 🧪', Vector2(position.x, y), Colors.greenAccent[400] ?? Colors.greenAccent);
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerShip) {
      game.hitPlayer();
      if (type != 'boss') {
        die(silent: true);
      } else {
        position.y -= 30; // Boss rebota para no triturar al jugador de un golpe
        _baseY -= 30; // el virus flota sobre _baseY: también rebota
      }
    }
  }

  void hit() {
    hp--;
    hitFlashTimer = 0.08;
    game.spawnParticles(position.clone(), '💥', 3, speed: 2.0);
    
    if (hp <= 0) {
      die();
    }
  }

  void die({bool silent = false}) {
    if (!silent) {
      GameAudio.play('explosion.wav', volume: 0.12);
      if (type == 'boss' && isVirus) {
        game.isBossActive = false;
        game.clearEnemyLasers();
        game.addScore(2000);
        game.onAddKcoins(60);
        game.spawnParticles(position.clone(), '🔥', 20, speed: 4.0);
        game.spawnParticles(position.clone(), '⭐', 15, speed: 3.0);
        game.addFloatingText('🏆 ¡VIRUS SUPREMO DERROTADO! 🏆', Vector2(game.size.x / 2, game.size.y * 0.4), Colors.amberAccent, size: 20);
        game.addFloatingText('Logro: Héroe Galáctico', Vector2(game.size.x / 2, game.size.y * 0.47), Colors.greenAccent, size: 16);
        _dropItem(guaranteed: true, dx: -20);
        _dropItem(guaranteed: true, dx: 20);
        HapticFeedback.heavyImpact();
        game.shakeScreen(duration: 0.8, intensity: 18.0);
        game.onVirusDefeated?.call();
      } else if (type == 'boss') {
        game.isBossActive = false;
        game.clearEnemyLasers(); // pantalla limpia para la siguiente oleada
        int reward = 500 + (game.nextBossIndex - 1) * 100;
        game.addScore(reward);
        game.spawnParticles(position.clone(), '🔥', 20, speed: 4.0);
        game.addFloatingText('¡JEFE DEFEATED! +$reward 🏆', position.clone(), Colors.greenAccent, size: 18);
        // Ovni y jefes a la mitad (balance 7.2): con 50 y 80 K$ este juego
        // pagaba 3-5 veces más por minuto que los demás
        game.onAddKcoins(40);
        HapticFeedback.heavyImpact();
        game.shakeScreen(duration: 0.5, intensity: 15.0);
      } else if (type == 'ufo') {
        game.addScore(250);
        game.onAddKcoins(25);
        game.spawnParticles(position.clone(), '⭐', 15, speed: 3.5);
        game.addFloatingText('+250 💰', position.clone(), Colors.yellowAccent);
        _dropItem(guaranteed: true);
      } else {
        game.addScore(15);
        game.spawnParticles(position.clone(), '💀', 8, speed: 3.5);
        game.addFloatingText('+15 💀', position.clone(), Colors.greenAccent);
        _dropItem();
      }
    }
    removeFromParent();
  }

  void _dropItem({bool guaranteed = false, double dx = 0}) {
    double dropChance = game.activeBuffCategory == AchievementCategory.calendar ? 0.38 : 0.28;
    if (guaranteed || type == 'boss' || _rng.nextDouble() < dropChance) {
      String pType = ['triple', 'burst', 'shield', 'life'][_rng.nextInt(4)];
      game.add(PowerupItem(type: pType)..position = (position.clone()..x += dx));
    }
  }

  // REN-4: Paints y valores aleatorios fuera del render
  // FilterQuality.low: pintan la textura 3x reescalada (ver SpriteCache.draw)
  static final Paint _bodyPaint = Paint()..filterQuality = FilterQuality.low;
  static final Paint _flashPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcATop);
  static final Paint _sparkPaint = Paint()..color = Colors.cyanAccent..strokeWidth = 2.0..style = PaintingStyle.stroke;
  static final Paint _bubblePaint = Paint()..color = (Colors.greenAccent[400] ?? Colors.greenAccent).withAlpha(160);
  static final Paint _barBgPaint = Paint()..color = Colors.black54;
  static final Paint _hpPaint = Paint();
  // Las burbujas del jefe ácido salían de un Random(42) creado en cada frame:
  // siempre los mismos 8 valores, ahora calculados una sola vez
  static final List<double> _bubbleRand = () {
    final r = Random(42);
    return List.generate(8, (_) => r.nextDouble());
  }();
  // Aura del jefe de fuego: el degradado solo depende del tamaño (fijo) y el
  // Path se reutiliza entre frames
  late final Paint _fireAuraPaint = Paint()
    ..shader = ui.Gradient.radial(Offset(size.x / 2, size.y / 2), size.x / 2 * 1.9,
        [Colors.yellow, Colors.orangeAccent, Colors.redAccent, Colors.transparent], [0.0, 0.33, 0.66, 1.0]);
  late final Path _fireAuraPath = Path();
  // Chispas del jefe eléctrico: se renuevan cada 80 ms, no en cada frame
  int _sparkBucket = -1;
  late final List<double> _sparkAngles = List<double>.filled(4, 0);

  @override
  void render(Canvas canvas) {
    if (isVirus) {
      _renderVirus(canvas);
      _renderBossBar(canvas);
      return;
    }

    // 1. Auras del Boss (se dibujan antes del cuerpo en tiempo real con animación)
    if (type == 'boss') {
      final center = Offset(size.x / 2, size.y / 2);
      final double half = size.x / 2;
      // Tiempo acumulado con dt del propio componente (pausa-safe)
      final timeMs = (time * 1000).toInt();
      if (bossType == 'fire') {
        final double wave1 = sin(timeMs * 0.02) * 4.0;
        final double wave2 = cos(timeMs * 0.025) * 3.0;
        // Llama cerrada con tres lenguas que se mueven; se cierra por debajo
        // del cuerpo (antes se cerraba en recto a la altura del centro y se
        // veía cortada)
        // x() e y(): fracción del radio, desde el centro
        double x(double f) => center.dx + f * half;
        double y(double f) => center.dy + f * half;
        final double lx = wave2 * 0.5;
        _fireAuraPath
          ..reset()
          ..moveTo(x(-0.95), y(0.45))
          ..quadraticBezierTo(x(-1.3) + wave1, y(-0.3), x(-0.7) + lx, y(-1.3) + wave1)
          ..quadraticBezierTo(x(-0.45), y(-1.05), x(-0.32), y(-0.95))
          ..quadraticBezierTo(x(-0.25), y(-1.35), x(0) + lx, y(-1.8) + wave2)
          ..quadraticBezierTo(x(0.25), y(-1.35), x(0.32), y(-0.95))
          ..quadraticBezierTo(x(0.45), y(-1.05), x(0.7) + lx, y(-1.3) - wave1)
          ..quadraticBezierTo(x(1.3) - wave1, y(-0.3), x(0.95), y(0.45))
          ..quadraticBezierTo(x(0), y(1.25), x(-0.95), y(0.45))
          ..close();
        canvas.drawPath(_fireAuraPath, _fireAuraPaint);
      } else if (bossType == 'electric') {
        final bucket = timeMs ~/ 80;
        if (bucket != _sparkBucket) {
          _sparkBucket = bucket;
          for (int i = 0; i < _sparkAngles.length; i++) {
            _sparkAngles[i] = _rng.nextDouble() * 2 * pi;
          }
        }
        for (final angle in _sparkAngles) {
          canvas.drawLine(Offset(center.dx + cos(angle) * half * 0.9, center.dy + sin(angle) * half * 0.9), Offset(center.dx + cos(angle + 0.1) * half * 1.5, center.dy + sin(angle + 0.1) * half * 1.5), _sparkPaint);
        }
      } else if (bossType == 'acid') {
        for (int i = 0; i < 4; i++) {
          double offsetTime = (timeMs * 0.03 * (0.8 + _bubbleRand[2 * i]) + i * 20) % (half * 1.5);
          canvas.drawCircle(Offset(center.dx + (_bubbleRand[2 * i + 1] - 0.5) * half * 1.2, center.dy + half * 0.4 + offsetTime), 3, _bubblePaint);
        }
      }
    }

    // 2. Dibujar Cuerpo (desde la imagen cacheada)
    var img = cachedEnemyImage;
    if ((visualType == 'alien' || type == 'boss') && hp < maxHp && cachedDamagedEnemyImage != null) {
      img = cachedDamagedEnemyImage;
    }

    if (img != null) {
      // Dibuja la imagen cacheada de 2x tamaño centrada en la posición del componente
      SpriteCache.draw(canvas, img, Offset(-size.x / 2, -size.y / 2), hitFlashTimer > 0 ? _flashPaint : _bodyPaint);
    }

    // 3. Barra de vida del Boss (se dibuja encima del cuerpo)
    if (type == 'boss') _renderBossBar(canvas);
  }

  void _renderBossBar(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final double barW = isVirus ? 84 : 60;
    final barRect = Rect.fromCenter(center: Offset(center.dx, center.dy - (isVirus ? 62 : 44)), width: barW, height: 6);
    canvas.drawRRect(RRect.fromRectAndRadius(barRect, const Radius.circular(3)), _barBgPaint);
    double lifePct = (hp / maxHp).clamp(0.0, 1.0);
    final lifeRect = Rect.fromLTWH(barRect.left, barRect.top, barW * lifePct, 6);
    Color hpColor = Colors.redAccent;
    if (bossType == 'electric') hpColor = Colors.cyanAccent;
    if (bossType == 'acid') hpColor = Colors.greenAccent[400] ?? Colors.greenAccent;
    if (isVirus) hpColor = virusColor;
    _hpPaint.color = hpColor;
    canvas.drawRRect(RRect.fromRectAndRadius(lifeRect, const Radius.circular(3)), _hpPaint);
  }

  // --- Virus Supremo: dibujo ---
  // Paints creados una vez (REN-4), en tonos planos como las portadas: el
  // halo son dos círculos translúcidos que laten (antes, un degradado)
  static final Paint _virusGlowPaint = Paint()..color = virusColor.withAlpha(34);
  static final Paint _virusRageGlowPaint = Paint()..color = virusColor.withAlpha(58); // más intenso con furia
  static final Paint _virusFlashPaint = Paint()..color = Colors.white.withAlpha(191);
  static final Paint _coreOutlinePaint = Paint()
    ..color = const Color(0xFF3A0040)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  // Por elemento: relleno, centro y halo del núcleo que orbita (el halo,
  // translúcido y sin desenfoque: antes era un MaskFilter.blur en cada frame)
  static final Map<String, List<Paint>> _virusCorePaints = {
    'fire': _corePaints(const Color(0xFFFF6D00), const Color(0xFFFFEB3B)),
    'electric': _corePaints(const Color(0xFF00B8D4), Colors.white),
    'acid': _corePaints(const Color(0xFF00C853), const Color(0xFFCCFF90)),
  };
  static List<Paint> _corePaints(Color outer, Color inner) => [
        Paint()..color = outer,
        Paint()..color = inner,
        Paint()..color = outer.withAlpha(90),
      ];

  // Órbita de los núcleos, achatada: por arriba no llegan a la barra de
  // vida (antes, en círculo, pasaban por debajo de ella)
  static const double coreOrbitX = 1.42;
  static const double coreOrbitY = 1.1;

  void _renderVirus(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final double half = size.x / 2;
    final bool rage = hp / maxHp < 0.4;
    final glow = rage ? _virusRageGlowPaint : _virusGlowPaint;
    final double beat = 0.05 * sin(time * 4);
    canvas.drawCircle(center, half * (1.45 + beat), glow);
    canvas.drawCircle(center, half * (1.2 + beat), glow);
    _renderCores(canvas, front: false); // los de atrás, tapados por el virus

    // Pinchos que giran, más deprisa con furia
    final spikes = _virusSpikesImage;
    if (spikes != null) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(time * (rage ? 1.3 : 0.6));
      SpriteCache.draw(canvas, spikes, const Offset(-50, -50));
      canvas.restore();
    }
    final body = _virusBodyImage;
    if (body != null) SpriteCache.draw(canvas, body, Offset(center.dx - 50, center.dy - 50));
    if (hitFlashTimer > 0) canvas.drawCircle(center, half * 0.8, _virusFlashPaint);
    _renderCores(canvas, front: true);
  }

  // Tres núcleos en órbita (fuego, rayo, ácido), como un anillo inclinado: la
  // mitad de atrás pasa por detrás del virus. El del próximo ataque crece y
  // brilla mientras se carga, para que se pueda leer qué viene
  void _renderCores(Canvas canvas, {required bool front}) {
    final center = Offset(size.x / 2, size.y / 2);
    final double half = size.x / 2;
    final next = _virusOrder[_virusRot % 3];
    final charge = (bossAttackTimer / _virusAttackEvery).clamp(0.0, 1.0);
    for (int k = 0; k < 3; k++) {
      final element = _virusOrder[k];
      final paints = _virusCorePaints[element]!;
      final angle = -time * 0.9 + k * 2 * pi / 3;
      if ((sin(angle) >= 0) != front) continue;
      final core = Offset(center.dx + cos(angle) * half * coreOrbitX, center.dy + sin(angle) * half * coreOrbitY);
      final isNext = element == next;
      final double r = isNext ? 6 + charge * 4 : 5;
      if (isNext) canvas.drawCircle(core, r + 3 + charge * 4, paints[2]);
      canvas.drawCircle(core, r, paints[0]);
      canvas.drawCircle(core, r * 0.45, paints[1]);
      canvas.drawCircle(core, r, _coreOutlinePaint);
    }
  }

  // Doce pinchos con bola en la punta, alrededor de [c]; [h] es el radio del virus
  static void _drawVirusSpikes(Canvas canvas, Offset c, double h) {
    final stalk = Paint()
      ..color = const Color(0xFFB0128F)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final knob = Paint()..color = virusColor;
    final knobEdge = Paint()
      ..color = const Color(0xFF3A0040)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (int i = 0; i < 12; i++) {
      final a = i * 2 * pi / 12;
      final ca = cos(a), sa = sin(a);
      canvas.drawLine(Offset(c.dx + ca * h * 0.75, c.dy + sa * h * 0.75), Offset(c.dx + ca * h * 1.1, c.dy + sa * h * 1.1), stalk);
      final tip = Offset(c.dx + ca * h * 1.16, c.dy + sa * h * 1.16);
      canvas.drawCircle(tip, 4.5, knob);
      canvas.drawCircle(tip, 4.5, knobEdge);
    }
  }

  // Esfera magenta con manchas, ojos enfadados, boca con dientes y corona, en
  // tonos planos como las portadas (antes, degradados)
  static void _drawVirusBody(Canvas canvas, Offset c, double h) {
    const dark = Color(0xFF1A0020);
    final sphere = Rect.fromCircle(center: c, radius: h * 0.8);
    canvas.drawOval(sphere, Paint()..color = const Color(0xFFC2189A)); // sombra
    canvas.save();
    canvas.clipPath(Path()..addOval(sphere));
    canvas.drawCircle(c.translate(-h * 0.1, -h * 0.12), h * 0.8, Paint()..color = virusColor);
    canvas.drawOval(Rect.fromCenter(center: c.translate(-h * 0.36, -h * 0.42), width: h * 0.42, height: h * 0.26), Paint()..color = const Color(0xFFFF9CEB));
    canvas.restore();
    canvas.drawCircle(c, h * 0.8, Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
    final blotch = Paint()..color = const Color(0x593A0040);
    for (final (bx, by, br) in [(-0.45, 0.3, 4.0), (0.5, 0.25, 3.5), (0.1, 0.55, 3.0), (-0.15, -0.55, 2.5)]) {
      canvas.drawCircle(Offset(c.dx + bx * h, c.dy + by * h), br, blotch);
    }

    final eye = Paint()..color = Colors.yellowAccent;
    final eyeEdge = Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final pupil = Paint()..color = Colors.red;
    final brow = Paint()
      ..color = dark
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final s in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(c.dx + s * h * 0.3, c.dy - h * 0.18);
      canvas.rotate(s * 0.35);
      final eyeRect = Rect.fromCenter(center: Offset.zero, width: h * 0.42, height: h * 0.28);
      canvas.drawOval(eyeRect, eye);
      canvas.drawOval(eyeRect, eyeEdge);
      canvas.drawCircle(Offset(-s * 1.5, 1), h * 0.07, pupil);
      canvas.restore();
      canvas.drawLine(Offset(c.dx + s * h * 0.55, c.dy - h * 0.42), Offset(c.dx + s * h * 0.1, c.dy - h * 0.28), brow);
    }

    final mouth = Path()
      ..moveTo(c.dx - h * 0.38, c.dy + h * 0.22)
      ..quadraticBezierTo(c.dx, c.dy + h * 0.62, c.dx + h * 0.38, c.dy + h * 0.22)
      ..quadraticBezierTo(c.dx, c.dy + h * 0.36, c.dx - h * 0.38, c.dy + h * 0.22)
      ..close();
    canvas.drawPath(mouth, Paint()..color = dark);
    final tooth = Paint()..color = Colors.white;
    for (int i = -1; i <= 1; i++) {
      final tx = c.dx + i * h * 0.18;
      canvas.drawPath(Path()..moveTo(tx - 3, c.dy + h * 0.29)..lineTo(tx + 3, c.dy + h * 0.29)..lineTo(tx, c.dy + h * 0.38)..close(), tooth);
    }

    final crown = Path()
      ..moveTo(c.dx - h * 0.42, c.dy - h * 0.72)
      ..lineTo(c.dx - h * 0.5, c.dy - h * 1.1)
      ..lineTo(c.dx - h * 0.22, c.dy - h * 0.9)
      ..lineTo(c.dx, c.dy - h * 1.25)
      ..lineTo(c.dx + h * 0.22, c.dy - h * 0.9)
      ..lineTo(c.dx + h * 0.5, c.dy - h * 1.1)
      ..lineTo(c.dx + h * 0.42, c.dy - h * 0.72)
      ..close();
    // Corona dorada: base y sombra abajo, planas
    canvas.drawPath(crown, Paint()..color = const Color(0xFFFF8F00));
    canvas.save();
    canvas.clipPath(crown);
    canvas.drawPath(crown.shift(Offset(0, -h * 0.1)), Paint()..color = const Color(0xFFFFC94A));
    canvas.restore();
    canvas.drawPath(crown, Paint()
      ..color = const Color(0xFF5D4037)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5);
    canvas.drawCircle(Offset(c.dx, c.dy - h * 0.88), 2.5, Paint()..color = Colors.redAccent);
  }

  void _drawEnemyVector(Canvas canvas, Offset center, double half, {required bool isDamaged}) {
    if (type == 'ufo') {
      final goldPaint = Paint()..shader = ui.Gradient.linear(Offset(center.dx - half, center.dy - half), Offset(center.dx + half, center.dy + half), [Colors.yellow, Colors.orangeAccent, Colors.yellowAccent], [0.0, 0.5, 1.0]);
      final ufoPath = Path()..moveTo(center.dx - half * 1.5, center.dy)..quadraticBezierTo(center.dx, center.dy - half, center.dx + half * 1.5, center.dy)..quadraticBezierTo(center.dx, center.dy + half * 0.8, center.dx - half * 1.5, center.dy);
      canvas.drawPath(ufoPath, goldPaint);
      canvas.drawPath(ufoPath, Paint()..color = Colors.white24..style = PaintingStyle.stroke..strokeWidth = 2);
      canvas.drawCircle(Offset(center.dx, center.dy - half * 0.4), half * 0.6, Paint()..color = Colors.cyanAccent.withAlpha(150));
      return;
    }

    Color color1 = Colors.brown[400] ?? Colors.brown;
    Color color2 = Colors.brown[800] ?? Colors.brown;
    if (type == 'fast') { color1 = Colors.greenAccent[400] ?? Colors.greenAccent; color2 = Colors.teal[900] ?? Colors.teal; }
    else if (type == 'boss') {
      if (bossType == 'fire') { color1 = Colors.orangeAccent[700] ?? Colors.orangeAccent; color2 = const Color(0xFF6F0000); }
      else if (bossType == 'electric') { color1 = Colors.cyanAccent[400] ?? Colors.cyanAccent; color2 = const Color(0xFF003050); }
      else if (bossType == 'acid') { color1 = Colors.greenAccent[400] ?? Colors.greenAccent; color2 = const Color(0xFF004400); }
    }

    if (type == 'boss' || visualType == 'poop') {
      final poopPaint = Paint()..shader = ui.Gradient.radial(Offset(center.dx - half * 0.15, center.dy - half * 0.2), half * 1.1, [color1, color2]);
      final strokePaint = Paint()..color = const Color(0xFF3B2314)..style = PaintingStyle.stroke..strokeWidth = type == 'boss' ? 2.5 : 1.2;

      final baseRect = Rect.fromCenter(center: Offset(center.dx, center.dy + half * 0.4), width: half * 1.7, height: half * 0.55);
      canvas.drawOval(baseRect, poopPaint); canvas.drawOval(baseRect, strokePaint);

      final midRect = Rect.fromCenter(center: Offset(center.dx, center.dy + half * 0.02), width: half * 1.3, height: half * 0.48);
      canvas.drawOval(midRect, poopPaint); canvas.drawOval(midRect, strokePaint);

      final topRect = Rect.fromCenter(center: Offset(center.dx, center.dy - half * 0.32), width: half * 0.85, height: half * 0.42);
      canvas.drawOval(topRect, poopPaint); canvas.drawOval(topRect, strokePaint);

      // Antena del boss
      canvas.save();
      canvas.translate(center.dx, center.dy - half * 0.5);
      canvas.drawLine(Offset.zero, const Offset(0, -9), Paint()..color = Colors.grey[400]!..strokeWidth = 1.5);
      canvas.drawCircle(const Offset(0, -10), 3.0, Paint()..color = Colors.greenAccent);
      canvas.restore();

      final eyePaint = Paint()..color = type == 'boss' ? Colors.yellowAccent : Colors.redAccent;
      final pupilPaint = Paint()..color = type == 'boss' ? Colors.red : Colors.white;

      if (type == 'boss') {
        canvas.drawCircle(Offset(center.dx - 12, center.dy - 2), 7, eyePaint); canvas.drawCircle(Offset(center.dx - 12, center.dy - 2), 2, pupilPaint);
        canvas.drawCircle(Offset(center.dx + 12, center.dy - 2), 7, eyePaint); canvas.drawCircle(Offset(center.dx + 12, center.dy - 2), 2, pupilPaint);
        canvas.drawCircle(Offset(center.dx, center.dy - 10), 8, eyePaint); canvas.drawCircle(Offset(center.dx, center.dy - 10), 3, pupilPaint);
      } else {
        canvas.drawCircle(Offset(center.dx - half * 0.3, center.dy + 2), 3.5, eyePaint); canvas.drawCircle(Offset(center.dx - half * 0.3, center.dy + 2), 1.0, pupilPaint);
        canvas.drawCircle(Offset(center.dx + half * 0.3, center.dy + 2), 3.5, eyePaint); canvas.drawCircle(Offset(center.dx + half * 0.3, center.dy + 2), 1.0, pupilPaint);
      }
    } else if (visualType == 'bacteria') {
      final cilioPaint = Paint()..color = Colors.purpleAccent.withAlpha(200);
      for (int i = 0; i < 10; i++) {
        double angle = i * 2 * pi / 10;
        double radiusOffset = half * 1.12;
        canvas.drawCircle(Offset(center.dx + cos(angle) * radiusOffset, center.dy + sin(angle) * radiusOffset), 3, cilioPaint);
      }
      canvas.drawCircle(center, half * 0.95, Paint()..shader = ui.Gradient.radial(Offset(center.dx - 2, center.dy - 2), half * 0.95, [Colors.purpleAccent, Colors.purple[900]!]));
      canvas.drawCircle(center, half * 0.95, Paint()..color = Colors.purple[800]!..style = PaintingStyle.stroke..strokeWidth = 1.2);
      canvas.drawCircle(center, half * 0.35, Paint()..color = Colors.cyanAccent.withAlpha(180));
      canvas.drawCircle(center, half * 0.15, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(center.dx - half * 0.35, center.dy - half * 0.2), 3, Paint()..color = Colors.redAccent);
      canvas.drawCircle(Offset(center.dx + half * 0.35, center.dy - half * 0.2), 3, Paint()..color = Colors.redAccent);
    } else if (visualType == 'alien') {
      final aliColor1 = isDamaged ? Colors.orangeAccent : (Colors.greenAccent[400] ?? Colors.greenAccent);
      final aliColor2 = isDamaged ? (Colors.red[900] ?? Colors.red) : (Colors.green[900] ?? Colors.green);
      final headPaint = Paint()..shader = ui.Gradient.radial(Offset(center.dx - 2, center.dy - 3), half * 1.05, [aliColor1, aliColor2]);
      final alienPath = Path()
        ..moveTo(center.dx - half * 0.75, center.dy - half * 0.3)
        ..cubicTo(center.dx - half * 0.85, center.dy - half * 0.95, center.dx + half * 0.85, center.dy - half * 0.95, center.dx + half * 0.75, center.dy - half * 0.3)
        ..cubicTo(center.dx + half * 0.65, center.dy + half * 0.35, center.dx + half * 0.3, center.dy + half * 0.75, center.dx, center.dy + half * 0.75)
        ..cubicTo(center.dx - half * 0.3, center.dy + half * 0.75, center.dx - half * 0.65, center.dy + half * 0.35, center.dx - half * 0.75, center.dy - half * 0.3)..close();
      canvas.drawPath(alienPath, headPaint);
      canvas.drawPath(alienPath, Paint()..color = const Color(0xFF0F172A)..style = PaintingStyle.stroke..strokeWidth = 1.2);

      final eyePaint = Paint()..color = const Color(0xFF020617);
      canvas.save(); canvas.translate(center.dx - half * 0.3, center.dy - half * 0.05); canvas.rotate(0.22);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: half * 0.45, height: half * 0.75), eyePaint); canvas.drawCircle(const Offset(-1.5, -2), 1.5, Paint()..color = Colors.white); canvas.restore();
      canvas.save(); canvas.translate(center.dx + half * 0.3, center.dy - half * 0.05); canvas.rotate(-0.22);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: half * 0.45, height: half * 0.75), eyePaint); canvas.drawCircle(const Offset(1.5, -2), 1.5, Paint()..color = Colors.white); canvas.restore();

      canvas.drawLine(Offset(center.dx, center.dy - half * 0.8), Offset(center.dx, center.dy - half * 1.15), Paint()..color = Colors.grey[400]!..strokeWidth = 1.2);
      canvas.drawCircle(Offset(center.dx, center.dy - half * 1.2), 2.5, Paint()..color = Colors.greenAccent);
    }
  }
}

class PowerupItem extends PositionComponent with HasGameReference<PoopInvadersFlameGame>, CollisionCallbacks {
  final String type;

  // Caen en una caja oscura de borde vivo, balanceándose y latiendo: los
  // disparos enemigos son bolas que caen rectas, y antes se confundían
  static const double _swayPx = 12.0; // balanceo lateral
  static const double _swayHz = 0.6; // balanceos por segundo
  static const double _pulse = 0.1; // latido, fracción del tamaño
  double _t = 0;
  double _x0 = 0;
  ui.Image? _cachedBox;

  PowerupItem({required this.type}) {
    // Del tamaño de la caja que se ve (32 px; antes el hitbox medía 28)
    size = Vector2(32, 32);
    anchor = Anchor.center;
    add(CircleHitbox(radius: 16));
  }

  @override
  Future<void> onLoad() async {
    _x0 = position.x;
    // Una textura por tipo, compartida (el brillo usa MaskFilter: no por frame)
    _cachedBox = await SpriteCache.getOrCreate('invaders_powerup|$type', 52, 52, (canvas) => _drawBox(canvas, const Offset(26, 26), _look.$1));
  }

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    position.y += 100.0 * dt;
    position.x = (_x0 + sin(_t * 2 * pi * _swayHz) * _swayPx).clamp(18.0, game.size.x - 18.0);
    if (position.y > game.size.y + 50) removeFromParent();
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerShip) {
      HapticFeedback.heavyImpact();
      game.spawnParticles(position.clone(), '⭐', 15);
      
      if (type == 'triple') {
        other.tripleShotTime = 6.0;
        game.addFloatingText('¡TRIPLE DISPARO! ⭐', other.position.clone()..y -= 30, Colors.amberAccent);
      } else if (type == 'burst') {
        other.burstShotTime = 6.0;
        game.addFloatingText('¡DISPARO RÁPIDO! ⚡', other.position.clone()..y -= 30, Colors.cyanAccent);
      } else if (type == 'life') {
        game.lives = (game.lives + 1).clamp(0, game.maxLives);
        game.onLivesChanged(game.lives);
        game.addFloatingText('+1 VIDA 💖', other.position.clone()..y -= 30, Colors.redAccent);
      } else {
        other.hasShield = true;
        game.addFloatingText('¡ESCUDO ACTIVADO! 🧼', other.position.clone()..y -= 30, Colors.blueAccent);
      }
      removeFromParent();
    }
  }

  // REN-4: color y emoji fijos por tipo
  late final (Color, String) _look = switch (type) {
    'burst' => (Colors.cyan, '⚡'),
    'shield' => (Colors.blue, '🧼'),
    'life' => (Colors.redAccent, '💖'),
    _ => (Colors.amber, '⭐'),
  };

  // Caja de 32 px con brillo, fondo oscuro, borde del color del tipo y un
  // filo blanco interior; se rasteriza una vez por tipo
  static void _drawBox(Canvas canvas, Offset c, Color color) {
    final box = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 32, height: 32), const Radius.circular(8));
    canvas.drawRRect(box, Paint()
      ..color = color.withAlpha(150)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawRRect(box, Paint()..color = const Color(0xEB0F172A));
    canvas.drawRRect(box, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
    final inner = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 25, height: 25), const Radius.circular(5.5));
    canvas.drawRRect(inner, Paint()
      ..color = Colors.white.withAlpha(128)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1);
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(size.x / 2, size.y / 2);
    final scale = 1 + sin(_t * 7.5) * _pulse; // late
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);
    final box = _cachedBox;
    if (box != null) SpriteCache.draw(canvas, box, Offset(center.dx - 26, center.dy - 26));
    EmojiSprites.draw(canvas, _look.$2, 20, center);
    canvas.restore();
  }
}

class GameParticleComponent extends PositionComponent with HasGameReference<PoopInvadersFlameGame> {
  String emoji;
  final double speedMod;
  double vx = 0;
  double vy = 0;
  double life = 1.0;
  double scaleMod = 1.0;

  GameParticleComponent({required this.emoji, required this.speedMod}) {
    reset(speedMod);
  }

  void reset(double speed) {
    vx = (_rng.nextDouble() - 0.5) * 300 * speed;
    vy = (_rng.nextDouble() - 0.5) * 300 * speed;
    scaleMod = 0.5 + _rng.nextDouble() * 0.5;
    life = 1.0;
  }

  void _disableAndPool() {
    removeFromParent();
  }

  @override
  void update(double dt) {
    super.update(dt);
    position.x += vx * dt;
    position.y += vy * dt;
    life -= dt * 2.0; // Desaparece rápido
    if (life <= 0) _disableAndPool();
  }

  @override
  void render(Canvas canvas) {
    canvas.save();
    canvas.scale(scaleMod);
    // Textura de emoji cacheada: nada de TextPainter por partícula y por frame
    EmojiSprites.draw(canvas, emoji, 16, Offset.zero, opacity: life);
    canvas.restore();
  }
}
