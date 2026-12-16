import 'package:flutter/material.dart';

/// Tonos planos de una caca, de oscuro a claro: contorno, sombra, base y luz.
typedef PoopTones = ({Color outline, Color shade, Color base, Color light});

/// Paleta común de los minijuegos del Modo Juanito, con el estilo de sus
/// portadas: contorno oscuro grueso, dos o tres tonos planos en vez de
/// degradados, brillo blanco, ojos grandes con reflejo y mofletes.
abstract final class GamePalette {
  static const Color eye = Color(0xFF1B0F0A);
  static const Color highlight = Color(0xE6FFFFFF);
  static const Color cheek = Color(0xB3FF7A93);
  static const Color wingOutline = Color(0xFF3F4A66);

  // Tuberías de Flappy Poop
  static const Color pipeOutline = Color(0xFF0F3D1F);
  static const Color pipeBase = Color(0xFF2FBF4A);
  static const Color pipeLight = Color(0xFF7EE08F);
  static const Color pipeShine = Color(0xFFD3F9D8);
  static const Color pipeShade = Color(0xFF1F8A35);

  // Ventanas encendidas de la ciudad del fondo de Flappy Poop
  static const Color cityWindow = Color(0xCCFDE68A);

  // Globo de Toilet Jump
  static const Color balloonOutline = Color(0xFF7F1D1D);
  static const Color balloonShade = Color(0xFFB91C1C);
  static const Color balloon = Color(0xFFEF4444);

  /// Franjas de la skin 🌈, de arriba abajo
  static const List<Color> rainbow = [
    Color(0xFFEF4444),
    Color(0xFFF97316),
    Color(0xFFFACC15),
    Color(0xFF22C55E),
    Color(0xFF3B82F6),
    Color(0xFF8B5CF6),
  ];

  /// Tonos del cuerpo de cada skin (🌈 usa [rainbow] y estos solo para el
  /// contorno y los pliegues).
  static PoopTones poopTones(String skin) => switch (skin) {
        '🔥' => (outline: const Color(0xFF7F1D1D), shade: const Color(0xFFDC2626), base: const Color(0xFFF97316), light: const Color(0xFFFCD34D)),
        '🦄' => (outline: const Color(0xFFB4457A), shade: const Color(0xFFF49AC1), base: const Color(0xFFFFC2D9), light: const Color(0xFFFFE8F1)),
        '👽' => (outline: const Color(0xFF14532D), shade: const Color(0xFF2EA11A), base: const Color(0xFF55E038), light: const Color(0xFFB4F7A0)),
        '🤖' => (outline: const Color(0xFF1E293B), shade: const Color(0xFF475569), base: const Color(0xFF64748B), light: const Color(0xFF94A3B8)),
        '🌈' => (outline: const Color(0xFF312E81), shade: const Color(0x55000000), base: const Color(0xFF3B82F6), light: const Color(0xFFFACC15)),
        '👑' => (outline: const Color(0xFF3A1E14), shade: const Color(0xFF6E3524), base: const Color(0xFF8E4A33), light: const Color(0xFFB86B4E)),
        _ => (outline: const Color(0xFF3E2414), shade: const Color(0xFF6B3E23), base: const Color(0xFF8D5634), light: const Color(0xFFB27650)),
      };

  /// Tonos derivados de un color suelto (cacas tintadas)
  static PoopTones tonesFrom(Color c) => (
        outline: Color.lerp(c, Colors.black, 0.6)!,
        shade: Color.lerp(c, Colors.black, 0.25)!,
        base: c,
        light: Color.lerp(c, Colors.white, 0.3)!,
      );
}
