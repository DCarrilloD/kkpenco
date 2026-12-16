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

  // Plataformas de Toilet Jump: tonos (sombra, base, luz) por tipo
  static const Color platformOutline = Color(0xFF1E293B);
  static const (Color, Color, Color) platformNormal = (Color(0xFF16A34A), Color(0xFF4ADE80), Color(0xFFBBF7D0));
  static const (Color, Color, Color) platformMoving = (Color(0xFF2563EB), Color(0xFF60A5FA), Color(0xFFBFDBFE));
  static const (Color, Color, Color) platformFragile = (Color(0xFF8B5A2B), Color(0xFFC08A5A), Color(0xFFE7C9A0));
  static const (Color, Color, Color) platformSuper = (Color(0xFFDC2626), Color(0xFFF87171), Color(0xFFFECACA));
  static const Color platformCrack = Color(0xFF5B3A1E);
  static const Color springMetal = Color(0xFFCBD5E1);
  static const Color springMetalShade = Color(0xFF94A3B8);

  // Váter de Caca Catch
  static const Color toiletOutline = Color(0xFF334155);
  static const Color toiletShade = Color(0xFFCBD5E1);
  static const Color toilet = Color(0xFFF8FAFC);
  static const Color toiletWater = Color(0xFF0E7490);
  static const Color toiletWaterLight = Color(0x8867E8F9);
  static const Color tongue = Color(0xFFFB7185);

  // Objetos que caen en Caca Catch
  static const Color itemOutline = Color(0xFF1E293B);
  static const Color paper = Color(0xFFF8FAFC);
  static const Color paperShade = Color(0xFFCBD5E1);
  static const Color paperCore = Color(0xFFC08A5A);
  static const Color paperCoreHole = Color(0xFF6B4423);
  static const Color soap = Color(0xFF7DD3FC);
  static const Color soapShade = Color(0xFF38BDF8);
  static const Color soda = Color(0xFF22D3EE);
  static const Color sodaShade = Color(0xFF0891B2);
  static const Color metal = Color(0xFFCBD5E1);
  static const Color bolt = Color(0xFFFDE047);
  static const Color bomb = Color(0xFF475569);
  static const Color bombShade = Color(0xFF1E293B);
  static const Color fuse = Color(0xFFB45309);
  static const Color spark = Color(0xFFFDE047);
  static const Color bacteria = Color(0xFFC084FC);
  static const Color bacteriaShade = Color(0xFF9333EA);
  static const Color bacteriaOutline = Color(0xFF3B0764);
  static const Color gold = Color(0xFFFBBF24);
  static const Color goldGlow = Color(0x66FBBF24);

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
