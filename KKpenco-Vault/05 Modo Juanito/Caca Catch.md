---
tags: [kkpenco, juanito, juegos]
aliases: [CacaCatchFlameGame]
---
# Caca Catch

`flame_games/flame_caca_catch.dart` (565 líneas) · wrapper `caca_catch_game.dart`

**Idea:** mueves un **inodoro** de lado a lado (arrastrando, con `PanDetector`) para **atrapar lo que cae** y esquivar lo malo.

## Mecánicas
- **Objetos que caen** (`CatchItemType`): `poop`, `paper` (rollo), `bacteria`, `soap`, `goldenPoop`, `soda` y `chlorineBomb`.
- **Vidas:** 3 de base, +1 con el power-up **Vida Extra** y +1 con el bonus de la categoría Juegos.
- **Modo fiebre** (5 s): caen **cacas doradas** y refrescos. La barra de progreso se avisa con `onFeverChanged` en pasos del 5 %.
- **Imán:** el de un solo uso (`magnet`) actúa durante la fiebre; el **Imán Pasivo** actúa siempre, con más alcance.
- **Escudo:** absorbe un golpe.
- La velocidad de caída aumenta con el progreso (`catchSpeed`).

## Recompensas
- +2 K$ por cada caca dorada y un 10 % de probabilidad de +1 K$ por caca normal.
- Logro **`high_scorer`** con más de 50 puntos.

## Componentes
`BackgroundComponent` · `ToiletPlayer` · `FallingItem`.

Ver [[Arquitectura de los minijuegos]] · [[Kakadólares y tienda]].
