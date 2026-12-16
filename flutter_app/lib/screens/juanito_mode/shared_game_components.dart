import 'package:flutter/material.dart';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flame_audio/flame_audio.dart';
import '../juanito_mode_screen.dart';
import 'game_palette.dart';

/// SFX de los minijuegos sobre AudioPools reutilizables: FlameAudio.play
/// instancia y desecha un AudioPlayer nativo por llamada, y a 3-7 efectos/s
/// (disparos, monedas, saltos) eso produce churn de GC y microparones en
/// Android. Los pools se crean una vez al precargar el Modo Juanito ([init]).
class GameAudio {
  static final Map<String, AudioPool> _pools = {};
  static Future<void>? _initFuture;

  static Future<void> init() {
    return _initFuture ??= _createPools();
  }

  static Future<void> _createPools() async {
    // maxPlayers según cadencia máxima de cada efecto en partida
    const maxPlayersPerSfx = {
      'shoot.wav': 3,
      'explosion.wav': 2,
      'hit.wav': 2,
      'coin.wav': 3,
      'jump.wav': 3,
    };
    for (final entry in maxPlayersPerSfx.entries) {
      try {
        _pools[entry.key] = await FlameAudio.createPool(entry.key, maxPlayers: entry.value);
      } catch (e) {
        // Sin pool, play() cae al FlameAudio.play de siempre; no es crítico.
        debugPrint('Error creando AudioPool de ${entry.key}: $e');
      }
    }
  }

  static void play(String file, {double volume = 1.0}) {
    if (JuanitoModeScreen.isMuted) return;
    // Si queremos reducir el volumen de Poop Invaders de forma nativa:
    final double volMultiplier = (file == 'shoot.wav' || file == 'explosion.wav') ? 0.35 : 1.0;
    final pool = _pools[file];
    if (pool != null) {
      pool.start(volume: volume * volMultiplier);
    } else {
      FlameAudio.play(file, volume: volume * volMultiplier);
    }
  }
}

/// Texto flotante de feedback («+10», «¡NIVEL 2!»…) compartido por los cuatro
/// minijuegos. El texto es inmutable: se rasteriza UNA vez en onLoad y el
/// desvanecido se aplica con el alpha del Paint al dibujar la textura.
/// Re-layoutear el TextPainter cada frame solo para cambiar el alpha era caro
/// (shaping de texto con emoji) y además inútil: los glifos emoji de color
/// ignoran el fill de TextStyle, así que el fade ni siquiera se veía.
/// [wobble] añade la rotación aleatoria y el «pop» de escala de Poop Invaders.
class FloatingTextComponent extends PositionComponent {
  final String text;
  final Color color;
  final double fontSize;
  final bool wobble;

  double life = 1.0;
  double _targetAngle = 0.0;
  ui.Image? _image;

  // Margen para que la sombra del texto no quede recortada al rasterizar
  static const double _pad = 8.0;
  static const double _rasterScale = 2.0;

  FloatingTextComponent({
    required this.text,
    required this.color,
    required this.fontSize,
    this.wobble = false,
  }) {
    anchor = Anchor.center;
    if (wobble) {
      _targetAngle = (Random().nextDouble() - 0.5) * 0.3;
      angle = _targetAngle;
    }
  }

  @override
  void onLoad() {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1))],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final width = (textPainter.width + _pad * 2) * _rasterScale;
    final height = (textPainter.height + _pad * 2) * _rasterScale;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
    canvas.scale(_rasterScale);
    textPainter.paint(canvas, const Offset(_pad, _pad));
    final picture = recorder.endRecording();
    _image = picture.toImageSync(max(1, width.ceil()), max(1, height.ceil()));
    picture.dispose();
  }

  @override
  void onRemove() {
    // Textura por instancia (el texto varía): sí se libera al desaparecer
    _image?.dispose();
    _image = null;
    super.onRemove();
  }

  @override
  void update(double dt) {
    super.update(dt);
    life -= dt;
    position.y -= dt * 50;

    if (wobble) {
      angle = ui.lerpDouble(angle, _targetAngle, dt * 5.0) ?? angle;
      final scaleVal = life > 0.8 ? 1.0 + (life - 0.8) * 1.8 : 1.0;
      scale = Vector2.all(scaleVal);
    }

    if (life <= 0) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final img = _image;
    if (img == null) return;
    final width = img.width / _rasterScale;
    final height = img.height / _rasterScale;
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      Paint()
        ..color = Colors.white.withAlpha((life.clamp(0.0, 1.0) * 255).toInt())
        ..filterQuality = FilterQuality.low,
    );
  }
}

/// Parpadeo de la caca de los jugadores: el primero a los 2 s y luego cada
/// 2,5-4,5 s, con los ojos cerrados [duration] segundos. Avanza con el dt del
/// juego ([tick]), así que se para con la pausa.
class PoopBlink {
  static const double duration = 0.12;
  static final Random _rng = Random();

  double _nextIn = 2.0; // hasta el próximo parpadeo
  double _left = 0; // lo que queda con los ojos cerrados

  bool get isClosed => _left > 0;

  void tick(double dt) {
    if (_left > 0) {
      _left -= dt;
      return;
    }
    _nextIn -= dt;
    if (_nextIn <= 0) {
      _left = duration;
      _nextIn = 2.5 + _rng.nextDouble() * 2.0;
    }
  }
}

class PoopSkinDrawer {
  /// Dibuja la caca de [skin] centrada en [center], con el estilo de las
  /// portadas (ver [GamePalette]). Con [withEffects] incluye las partes
  /// animadas (llamas de 🔥, destellos de 🦄, escáner de 🤖) en el instante
  /// actual: quien guarde la caca en una textura las verá congeladas, así que
  /// puede pasar `false` y pintarlas en cada frame con [drawBackEffects] y
  /// [drawFrontEffects]. [eyesClosed] la dibuja parpadeando.
  static void drawPoop(
    Canvas canvas,
    Offset center,
    double size, {
    required String skin,
    double rotation = 0,
    double scaleX = 1.0,
    double scaleY = 1.0,
    Color? customColor,
    bool withEffects = true,
    bool eyesClosed = false,
  }) {
    final double time = DateTime.now().millisecondsSinceEpoch / 1000.0;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.scale(scaleX, scaleY);
    if (withEffects) drawBackEffects(canvas, Offset.zero, size, skin: skin, time: time);
    _drawBody(canvas, size, skin, customColor, eyesClosed);
    if (withEffects) drawFrontEffects(canvas, Offset.zero, size, skin: skin, time: time);
    canvas.restore();
  }

  // --- Cuerpo (estático: se guarda en textura) ---

  static Path _silhouette(double half) => Path()
    ..moveTo(-half * 0.82, half * 0.52)
    ..cubicTo(-half * 0.82, half * 0.98, half * 0.82, half * 0.98, half * 0.82, half * 0.52)
    ..cubicTo(half * 1.18, half * 0.52, half * 1.12, half * 0.12, half * 0.72, half * 0.05)
    ..cubicTo(half * 0.92, half * 0.05, half * 0.77, -half * 0.28, half * 0.37, -half * 0.33)
    ..cubicTo(half * 0.47, -half * 0.38, half * 0.27, -half * 0.83, 0, -half * 0.83)
    ..cubicTo(-half * 0.22, -half * 0.83, -half * 0.32, -half * 0.63, -half * 0.14, -half * 0.53)
    ..cubicTo(-half * 0.47, -half * 0.53, -half * 0.57, -half * 0.18, -half * 0.37, -half * 0.13)
    ..cubicTo(-half * 0.82, -half * 0.13, -half * 0.92, half * 0.27, -half * 0.72, half * 0.32)
    ..quadraticBezierTo(-half * 0.92, half * 0.42, -half * 0.82, half * 0.52)
    ..close();

  static Path _midTier(double half) => Path()
    ..moveTo(-half * 0.62, half * 0.27)
    ..cubicTo(-half * 0.62, half * 0.52, half * 0.62, half * 0.52, half * 0.62, half * 0.27)
    ..cubicTo(half * 0.82, half * 0.27, half * 0.72, -half * 0.08, half * 0.32, -half * 0.13)
    ..cubicTo(-half * 0.08, -half * 0.13, -half * 0.42, -half * 0.03, -half * 0.52, half * 0.17)
    ..close();

  static Path _topTier(double half) => Path()
    ..moveTo(-half * 0.37, -half * 0.08)
    ..cubicTo(-half * 0.37, half * 0.12, half * 0.37, half * 0.12, half * 0.37, -half * 0.08)
    ..cubicTo(half * 0.47, -half * 0.08, half * 0.37, -half * 0.48, 0, -half * 0.53)
    ..cubicTo(-half * 0.27, -half * 0.48, -half * 0.37, -half * 0.28, -half * 0.37, -half * 0.08)
    ..close();

  // Franjas de la skin 🌈 sobre todo el alto de la caca (se recortan al clip)
  static void _rainbowBands(Canvas canvas, double half) {
    const colors = GamePalette.rainbow;
    final top = -half * 0.9;
    final band = (half * 1.95) / colors.length;
    final paint = Paint();
    for (int i = 0; i < colors.length; i++) {
      paint.color = colors[i];
      canvas.drawRect(Rect.fromLTRB(-half * 1.3, top + i * band, half * 1.3, top + (i + 1) * band + 0.5), paint);
    }
  }

  static void _drawBody(Canvas canvas, double size, String skin, Color? customColor, bool eyesClosed) {
    final double half = size / 2;
    final tones = customColor != null ? GamePalette.tonesFrom(customColor) : GamePalette.poopTones(skin);
    final bool rainbow = customColor == null && skin == '🌈';
    final body = _silhouette(half);

    // Relleno plano de una zona: color liso, o las franjas en la 🌈
    void fill(Path area, Color color) {
      if (rainbow) {
        canvas.save();
        canvas.clipPath(area);
        _rainbowBands(canvas, half);
        canvas.restore();
      } else {
        canvas.drawPath(area, Paint()..color = color);
      }
    }

    canvas.save();
    canvas.clipPath(body);
    // 1. Sombra plana: el cuerpo en el tono de sombra y el base encima,
    //    desplazado hacia la luz (arriba a la izquierda)
    if (rainbow) _rainbowBands(canvas, half);
    canvas.drawPath(body, Paint()..color = tones.shade);
    fill(body.shift(Offset(-size * 0.04, -size * 0.06)), tones.base);

    // 2. Pisos de la espiral: un pliegue de sombra debajo de cada uno y el
    //    relleno, más claro cuanto más arriba
    final crease = Paint()..color = tones.shade;
    final mid = _midTier(half);
    final top = _topTier(half);
    canvas.drawPath(mid.shift(Offset(0, size * 0.045)), crease);
    fill(mid, Color.lerp(tones.base, tones.light, 0.45)!);
    canvas.drawPath(top.shift(Offset(0, size * 0.04)), crease);
    fill(top, tones.light);

    // 3. Brillos blancos arriba a la izquierda de cada piso
    final shine = Paint()
      ..color = GamePalette.highlight
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.05
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(-half * 0.66, half * 0.78)
          ..quadraticBezierTo(-half * 0.7, half * 0.66, -half * 0.6, half * 0.6),
        shine);
    canvas.drawPath(
        Path()
          ..moveTo(-half * 0.5, half * 0.02)
          ..quadraticBezierTo(-half * 0.42, -half * 0.06, -half * 0.3, -half * 0.08),
        shine);
    canvas.drawPath(
        Path()
          ..moveTo(-half * 0.24, -half * 0.36)
          ..quadraticBezierTo(-half * 0.18, -half * 0.46, -half * 0.06, -half * 0.48),
        shine);
    canvas.drawCircle(Offset(-half * 0.08, -half * 0.68), size * 0.035, Paint()..color = GamePalette.highlight);
    canvas.restore();

    // 4. Contorno oscuro grueso
    canvas.drawPath(
        body,
        Paint()
          ..color = tones.outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.07
          ..strokeJoin = StrokeJoin.round);

    // 5. Accesorios
    if (skin == '🦄') _drawHorn(canvas, half, size);
    if (skin == '👑') _drawCrown(canvas, half, size);

    // 6. Cara
    _drawFace(canvas, size, skin, eyesClosed, tones);
  }

  static void _drawHorn(Canvas canvas, double half, double size) {
    final horn = Path()
      ..moveTo(-half * 0.17, -half * 0.68)
      ..lineTo(0, -half * 1.45)
      ..lineTo(half * 0.17, -half * 0.68)
      ..close();
    canvas.drawPath(horn, Paint()..color = const Color(0xFFFFD54F));
    canvas.save();
    canvas.clipPath(horn);
    final stripe = Paint()
      ..color = const Color(0xFFE5A93C)
      ..strokeWidth = size * 0.035;
    for (final y in const [0.85, 1.05, 1.25]) {
      canvas.drawLine(Offset(-half * 0.2, -half * (y - 0.06)), Offset(half * 0.2, -half * (y + 0.06)), stripe);
    }
    canvas.restore();
    canvas.drawPath(
        horn,
        Paint()
          ..color = const Color(0xFF9A6A00)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.04
          ..strokeJoin = StrokeJoin.round);
  }

  static void _drawCrown(Canvas canvas, double half, double size) {
    final crown = Path()
      ..moveTo(-half * 0.4, -half * 0.62)
      ..lineTo(-half * 0.46, -half * 1.16)
      ..lineTo(-half * 0.17, -half * 0.88)
      ..lineTo(0, -half * 1.28)
      ..lineTo(half * 0.17, -half * 0.88)
      ..lineTo(half * 0.46, -half * 1.16)
      ..lineTo(half * 0.4, -half * 0.62)
      ..close();
    canvas.drawPath(crown, Paint()..color = const Color(0xFFFFC107));
    canvas.save();
    canvas.clipPath(crown);
    canvas.drawRect(Rect.fromLTRB(-half, -half * 0.74, half, -half * 0.6), Paint()..color = const Color(0xFFF59E0B));
    canvas.restore();
    canvas.drawPath(
        crown,
        Paint()
          ..color = const Color(0xFF7A4A00)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.04
          ..strokeJoin = StrokeJoin.round);

    final white = Paint()..color = Colors.white;
    for (final (pos, r, color) in [
      (Offset(0, -half * 0.86), size * 0.055, const Color(0xFFE53935)),
      (Offset(-half * 0.25, -half * 0.76), size * 0.04, const Color(0xFF43A047)),
      (Offset(half * 0.25, -half * 0.76), size * 0.04, const Color(0xFF1E88E5)),
    ]) {
      canvas.drawCircle(pos, r, Paint()..color = color);
      canvas.drawCircle(pos + Offset(-r * 0.35, -r * 0.35), r * 0.35, white);
    }
    final pearl = Paint()..color = const Color(0xFFFFF8E1);
    for (final pos in [Offset(-half * 0.46, -half * 1.16), Offset(0, -half * 1.28), Offset(half * 0.46, -half * 1.16)]) {
      canvas.drawCircle(pos, size * 0.045, pearl);
    }
  }

  static void _drawFace(Canvas canvas, double size, String skin, bool eyesClosed, PoopTones tones) {
    final double half = size / 2;
    final eyePaint = Paint()..color = GamePalette.eye;
    final white = Paint()..color = Colors.white;
    final line = Paint()
      ..color = GamePalette.eye
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.045
      ..strokeCap = StrokeCap.round;

    if (skin == '🤖') {
      // Visor con la línea del láser (el punto del escáner se mueve en
      // drawFrontEffects), rejilla de altavoz y remaches
      final visor = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(0, -half * 0.1), width: size * 0.64, height: size * 0.22), Radius.circular(size * 0.08));
      canvas.drawRRect(visor, Paint()..color = const Color(0xFF0F172A));
      canvas.drawRRect(
          visor,
          Paint()
            ..color = tones.outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = size * 0.04);
      canvas.drawLine(
          Offset(-half * 0.42, -half * 0.1),
          Offset(half * 0.42, -half * 0.1),
          Paint()
            ..color = const Color(0xFFFF5252)
            ..strokeWidth = size * 0.05
            ..strokeCap = StrokeCap.round);
      final grill = Paint()
        ..color = tones.outline
        ..strokeWidth = size * 0.04
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(-half * 0.2, half * 0.28), Offset(half * 0.2, half * 0.28), grill);
      for (final x in const [-0.1, 0.0, 0.1]) {
        canvas.drawLine(Offset(half * x, half * 0.22), Offset(half * x, half * 0.34), grill);
      }
      final rivet = Paint()..color = tones.light;
      for (final s in const [-1.0, 1.0]) {
        canvas.drawCircle(Offset(s * half * 0.56, half * 0.14), size * 0.04, rivet);
      }
      return;
    }

    if (skin == '👽') {
      // Ojos almendrados inclinados y boquita
      for (final s in const [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(s * half * 0.3, -half * 0.08);
        canvas.rotate(-s * 0.35);
        if (eyesClosed) {
          canvas.drawPath(
              Path()
                ..moveTo(-size * 0.08, 0)
                ..quadraticBezierTo(0, size * 0.07, size * 0.08, 0),
              line);
        } else {
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: size * 0.19, height: size * 0.32), eyePaint);
          canvas.drawCircle(Offset(s * size * 0.03, -size * 0.07), size * 0.045, white);
          canvas.drawCircle(Offset(-s * size * 0.02, size * 0.08), size * 0.02, white);
        }
        canvas.restore();
      }
      canvas.drawArc(Rect.fromCenter(center: Offset(0, half * 0.3), width: size * 0.16, height: size * 0.08), 0.2, pi - 0.4, false,
          line..color = tones.outline);
      return;
    }

    // Mofletes
    final cheek = Paint()..color = GamePalette.cheek;
    for (final s in const [-1.0, 1.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(s * half * 0.56, half * 0.14), width: size * 0.14, height: size * 0.08), cheek);
    }

    if (skin == '😎') {
      _drawGlasses(canvas, half, size);
    } else {
      // Ojos grandes con reflejo doble
      final double ew = size * 0.17;
      final double eh = size * 0.21;
      for (final s in const [-1.0, 1.0]) {
        final c = Offset(s * half * 0.3, -half * 0.1);
        if (eyesClosed) {
          canvas.drawPath(
              Path()
                ..moveTo(c.dx - ew / 2, c.dy)
                ..quadraticBezierTo(c.dx, c.dy + eh * 0.45, c.dx + ew / 2, c.dy),
              line);
        } else {
          canvas.drawOval(Rect.fromCenter(center: c, width: ew, height: eh), eyePaint);
          canvas.drawCircle(c + Offset(-ew * 0.2, -eh * 0.2), size * 0.05, white);
          canvas.drawCircle(c + Offset(ew * 0.2, eh * 0.24), size * 0.022, white);
        }
      }
    }

    // Sonrisa
    canvas.drawArc(Rect.fromCenter(center: Offset(0, half * 0.2), width: size * 0.18, height: size * 0.12), 0.35, pi - 0.7, false, line);
  }

  static void _drawGlasses(Canvas canvas, double half, double size) {
    final lens = Paint()..color = const Color(0xFF2E1065);
    final frame = Paint()
      ..color = const Color(0xFF0F0A1E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.05
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final shine = Paint()
      ..color = const Color(0xFF67E8F9)
      ..strokeWidth = size * 0.045
      ..strokeCap = StrokeCap.round;
    for (final s in const [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(s * half * 0.58, -half * 0.26)
        ..lineTo(s * half * 0.06, -half * 0.26)
        ..quadraticBezierTo(s * half * 0.08, half * 0.16, s * half * 0.32, half * 0.16)
        ..quadraticBezierTo(s * half * 0.55, half * 0.16, s * half * 0.58, -half * 0.26)
        ..close();
      canvas.drawPath(p, lens);
      canvas.drawPath(p, frame);
      final x = s * half * 0.32 - half * 0.1;
      canvas.drawLine(Offset(x - half * 0.05, -half * 0.14), Offset(x + half * 0.05, half * 0.04), shine);
    }
    canvas.drawLine(Offset(-half * 0.08, -half * 0.2), Offset(half * 0.08, -half * 0.2), frame);
  }

  // --- Partes animadas (se pintan en cada frame: Paints y trazos reutilizados) ---

  static final Path _flamePath = Path();
  static final Paint _flameEdge = Paint()
    ..color = const Color(0xFF7F1D1D)
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;
  static final Paint _flameOuter = Paint()..color = const Color(0xFFEF4444);
  static final Paint _flameMid = Paint()..color = const Color(0xFFF97316);
  static final Paint _flameInner = Paint()..color = const Color(0xFFFDE047);
  static final Paint _sparkPaint = Paint();
  static const List<double> _sparkSeeds = [0.13, 0.42, 0.67, 0.91];
  static final Paint _magicPaint = Paint();
  static final Path _sparklePath = Path();
  static final Paint _scanGlow = Paint()..color = const Color(0x99FF5252);
  static final Paint _scanCore = Paint()..color = Colors.white;

  /// Partes animadas que van detrás del cuerpo (llamas y chispas de 🔥) en el
  /// instante [time], en segundos
  static void drawBackEffects(Canvas canvas, Offset center, double size, {required String skin, required double time}) {
    if (skin != '🔥') return;
    final double half = size / 2;
    final double w1 = sin(time * 15) * half * 0.3;
    final double w2 = cos(time * 20) * half * 0.25;
    _flamePath
      ..reset()
      // Lenguas laterales que suben pegadas al cuerpo y una central más alta
      ..moveTo(-half * 0.8, half * 0.25)
      ..quadraticBezierTo(-half * 1.15 + w1, -half * 0.55 + w2, -half * 0.5, -half * 0.95)
      ..quadraticBezierTo(-half * 0.6, -half * 0.1, -half * 0.3, half * 0.25)
      ..close()
      ..moveTo(-half * 0.4, half * 0.2)
      ..quadraticBezierTo(w1 * 0.6, -half * 1.9 + w2, half * 0.2, -half * 1.25)
      ..quadraticBezierTo(0, -half * 0.3, half * 0.4, half * 0.2)
      ..close()
      ..moveTo(half * 0.8, half * 0.25)
      ..quadraticBezierTo(half * 1.15 - w2, -half * 0.55 + w1, half * 0.5, -half * 0.95)
      ..quadraticBezierTo(half * 0.6, -half * 0.1, half * 0.3, half * 0.25)
      ..close();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    // Contorno, llama roja y, encima, dos copias encogidas hacia la base,
    // más a lo ancho que a lo alto para que asomen en las puntas (naranja y
    // amarilla)
    _flameEdge.strokeWidth = size * 0.05;
    canvas.drawPath(_flamePath, _flameEdge);
    canvas.drawPath(_flamePath, _flameOuter);
    _drawScaledFlame(canvas, half, 0.7, 0.88, _flameMid);
    _drawScaledFlame(canvas, half, 0.45, 0.75, _flameInner);

    // Chispas que suben
    for (int i = 0; i < _sparkSeeds.length; i++) {
      final double seed = _sparkSeeds[i];
      final double y = half * 0.5 - ((time * 50 * (0.8 + seed) + i * 20) % (half * 2.0));
      if (y > -half * 1.6) {
        _sparkPaint.color = const Color(0xFFFFD54F).withAlpha((180 + seed * 75).toInt());
        canvas.drawCircle(Offset((seed - 0.5) * half * 1.8, y), size * (0.05 + seed * 0.06), _sparkPaint);
      }
    }
    canvas.restore();
  }

  static void _drawScaledFlame(Canvas canvas, double half, double sx, double sy, Paint paint) {
    canvas.save();
    canvas.translate(0, half * 0.3);
    canvas.scale(sx, sy);
    canvas.translate(0, -half * 0.3);
    canvas.drawPath(_flamePath, paint);
    canvas.restore();
  }

  /// Partes animadas que van delante (destellos de 🦄, escáner de 🤖) en el
  /// instante [time], en segundos
  static void drawFrontEffects(Canvas canvas, Offset center, double size, {required String skin, required double time}) {
    final double half = size / 2;
    if (skin == '🦄') {
      final double glow = 0.4 + 0.6 * sin(time * 5).abs();
      _magicPaint.color = const Color(0xFFFFF59D).withAlpha((glow * 255).toInt());
      drawSparkle(canvas, center + Offset(-half * 0.45, -half * 1.12), size * 0.1 * (0.7 + 0.3 * glow), _magicPaint);
      drawSparkle(canvas, center + Offset(half * 0.42, -half * 0.98), size * 0.08 * (1.0 - 0.3 * glow), _magicPaint);
    } else if (skin == '🤖') {
      final scan = Offset(center.dx + sin(time * 6) * half * 0.36, center.dy - half * 0.1);
      canvas.drawCircle(scan, size * 0.11, _scanGlow);
      canvas.drawCircle(scan, size * 0.05, _scanCore);
    }
  }

  // Destello de cuatro puntas de radio [r]
  /// Destello de cuatro puntas de radio [r] centrado en [c] (reutiliza un
  /// Path, así que vale para pintarlo en cada frame)
  static void drawSparkle(Canvas canvas, Offset c, double r, Paint paint) {
    _sparklePath
      ..reset()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(_sparklePath, paint);
  }
}

/// Bacteria de los minijuegos (Caca Catch y Toilet Jump), con el estilo de
/// las portadas: morada, con pinchos que ondulan y cara de enfado. Se pinta
/// en cada frame, centrada en el origen; Paints y Path fijos (REN-4)
class BacteriaDrawer {
  /// Radio del cuerpo, sin los pinchos (llegan hasta unos 18)
  static const double bodyRadius = 12;

  static final Paint _bodyPaint = Paint()..color = GamePalette.bacteria;
  static final Paint _shadePaint = Paint()..color = GamePalette.bacteriaShade;
  static final Paint _outlinePaint = Paint()
    ..color = GamePalette.bacteriaOutline
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  static final Paint _thinPaint = Paint()
    ..color = GamePalette.bacteriaOutline
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  static final Paint _eyeWhitePaint = Paint()..color = Colors.white;
  static final Paint _pupilPaint = Paint()..color = GamePalette.eye;
  static final Path _path = Path();

  static void draw(Canvas c, double time) {
    const double half = bodyRadius;
    const int points = 10;
    _path.reset();
    for (int i = 0; i < points; i++) {
      final double angle = i * 2 * pi / points;
      final double wave = sin(time * 10.0 + i) * 2.5;
      final double r = half + (i.isEven ? 4.0 + wave : -1.5);
      final double px = cos(angle) * r;
      final double py = sin(angle) * r;
      if (i == 0) {
        _path.moveTo(px, py);
      } else {
        _path.lineTo(px, py);
      }
    }
    _path.close();
    c.drawPath(_path, _shadePaint);
    c.drawCircle(const Offset(-1.5, -1.5), half * 0.82, _bodyPaint);
    c.drawPath(_path, _outlinePaint);
    for (final side in const [-1.0, 1.0]) {
      final eye = Offset(4.2 * side, -1.5);
      c.drawCircle(eye, 3.6, _eyeWhitePaint);
      c.drawCircle(eye, 3.6, _thinPaint);
      c.drawCircle(eye + Offset(-0.6 * side, 0.8), 1.7, _pupilPaint);
      c.drawLine(Offset(7.5 * side, -7), Offset(2 * side, -4.6), _outlinePaint);
    }
    c.drawArc(Rect.fromCenter(center: const Offset(0, 6.5), width: 7, height: 4.5), pi * 1.15, pi * 0.7, false, _thinPaint);
  }
}
