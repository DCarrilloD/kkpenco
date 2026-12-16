---
tags: [kkpenco, juanito, juegos]
aliases: [FlappyPoopFlameGame]
---
# Flappy Poop

`flame_games/flame_flappy_poop.dart` (~680 líneas) · wrapper `flappy_poop_game.dart`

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
- **`ParallaxBackground`:** cielo en degradado y rejilla según el nivel, estrellas que titilan, nubes y una **ciudad en dos capas** con parallax: la lejana, más clara y lenta, y la cercana, oscura y con ventanas encendidas. Las capas se tiñen con el cielo del nivel y se graban en `Picture`s que se rehacen solo al cambiar de nivel o de tamaño. `buildCity` usa una semilla fija y el mosaico empalma sin costura (`test/flappy_background_test.dart`).
- **`PoopPlayer`:** la caca de `PoopSkinDrawer` con **alas** que dan un aletazo al tocar y luego planean, **estirón** con rebote, **parpadeo** cada pocos segundos y **destello** blanco al romper el escudo. Las llamas de 🔥, los destellos de 🦄 y el escáner de 🤖 se pintan en vivo, fuera de la textura. La lógica está en `tickAnimation` y en las funciones puras `squashStretch` y `wingAngle` (`test/flappy_player_test.dart`).
- **`PipePair`:** tuberías en **tonos planos** como la portada: verde con franjas de luz y de sombra y contorno oscuro.

Los colores salen de `GamePalette` (ver [[Arquitectura de los minijuegos]]). Desde la Fase 6 usa un solo `Random` (campo del juego) y `Paint` creados una vez; las estrellas del fondo se precalculan con `Random(123)` (REN-4).

Ver [[Arquitectura de los minijuegos]].
