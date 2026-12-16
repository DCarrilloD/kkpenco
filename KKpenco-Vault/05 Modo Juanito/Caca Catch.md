---
tags: [kkpenco, juanito, juegos]
aliases: [CacaCatchFlameGame]
---
# Caca Catch

`flame_games/flame_caca_catch.dart` (~930 líneas) · wrapper `caca_catch_game.dart`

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
Desde el PR del 2026-12-16, con el estilo de la portada y los colores de `GamePalette`:
- **`BackgroundComponent`:**
  - Cielo en degradado en diagonal con los colores de cada nivel, y dorado en la fiebre (`skyColors`).
  - Manchas de luz difusas y cuadraditos de colores, grabados en un `Picture` que se rehace al cambiar de nivel, de fiebre o de tamaño.
  - Destellos que titilan en cada frame.
- **`ToiletPlayer`:**
  - Váter blanco con tapa levantada, cuyo asiento coincide con el hitbox. La textura `caca_toilet` no lleva la cara.
  - La cara se pinta en cada frame con cuatro expresiones: normal, parpadeo (`PoopBlink`), contenta al tragar (`celebrate`) y de dolor al hacerse daño (`hurt`, con destello rojo). `startHitFlash` da un destello blanco cuando el escudo para el golpe.
  - Rebota al tragar (`gulp`) y se inclina hacia donde se mueve, girando sobre el asiento.
  - Todo lo avisa `handleItemCaught`.
- **`FallingItem`:**
  - La caca común (`PoopSkinDrawer`) con la skin equipada y sus efectos en vivo, y la dorada en oro.
  - Rollo, jabón, lata y bomba en texturas por tipo (`textureKey`), que se preparan al cargar (`preload`). La mecha de la bomba chisporrotea.
  - La bacteria (`BacteriaDrawer`, compartida con Toilet Jump) ondula y se pinta en cada frame; los demás se balancean al caer.
  - Lo bueno que atrapa el váter se hunde en el agua y encoge (`swallow`, 0,14 s): puntúa al tocar el asiento y desde entonces ya no choca. Lo malo desaparece al momento.
- Sin `Paint`, degradados ni desenfoques creados en cada frame (REN-4).
- Tests en `test/caca_catch_items_test.dart`, `caca_catch_toilet_test.dart` y `caca_catch_background_test.dart`.

Ver [[Arquitectura de los minijuegos]] · [[Kakadólares y tienda]].
