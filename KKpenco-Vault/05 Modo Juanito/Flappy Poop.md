---
tags: [kkpenco, juanito, juegos]
aliases: [FlappyPoopFlameGame]
---
# Flappy Poop

`flame_games/flame_flappy_poop.dart` (~470 líneas) · wrapper `flappy_poop_game.dart`

**Idea:** un "Flappy" con una caca. Tocas la pantalla para **aletear** (`TapCallbacks`) y pasar entre **tuberías**.

## Mecánicas
- +1 punto por cada pareja de tuberías superada.
- **Niveles:** la velocidad de las tuberías es `160 + 20 × nivel`, y el fondo (paralaje) cambia con el nivel.
- **Estrellas:** +5 K$ cada una.
- **Escudo inicial** si tienes el power-up Escudo Burbuja, el pasivo **Seguro de Vida** o el bonus de Juegos.
- Bonus de Ubicaciones: **−10 % de gravedad**.

## Recompensas
- Logro **`flappy_expert`** con 25 puntos.

## Componentes
`ParallaxBackground` · `PoopPlayer` · `PipePair` (shaders `static final`).

Desde la Fase 6 usa un solo `Random` (campo del juego) y `Paint` creados una vez; las estrellas del fondo se precalculan con `Random(123)` (REN-4).

Ver [[Arquitectura de los minijuegos]].
