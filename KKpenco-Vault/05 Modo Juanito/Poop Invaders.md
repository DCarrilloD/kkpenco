---
tags: [kkpenco, juanito, juegos]
aliases: [PoopInvadersFlameGame]
---
# Poop Invaders

`flame_games/flame_poop_invaders.dart` (~1140 líneas, el juego más grande) · wrapper `poop_invaders_game.dart`

**Idea:** un matamarcianos. Mueves una **nave** arrastrando (`PanDetector`), dispara sola y tienes que acabar con **oleadas** de bacterias y aliens, y con **jefes finales**.

## Mecánicas
- **Oleadas:** las columnas y filas crecen con la oleada; la velocidad lateral es `40 + 3.5 × oleada`. Desde la oleada 2, la primera fila es de enemigos `fast`. Hay oleadas de `alien` o de `bacteria` y apariciones de **OVNIs**. Entre oleadas hay una pausa de 1,4 s.
- **Jefes:** de tipo `fire`, `electric` o `acid` (rotan), con vida `26 + 8 × nº de jefe`. El bonus de la categoría Social la reduce un 15 %. Al final está el **Virus Supremo**.
- **Power-ups** que caen (`PowerupItem`), **partículas** (`GameParticleComponent`) y textos flotantes con "wobble".
- **Escudo inicial** solo con el pasivo **Seguro de Vida**. El Escudo Burbuja de un solo uso no se aplica en este juego.
- Bonus de Estadísticas: la nave se mueve ×1.25. Bonus de Ubicaciones: modifica los láseres enemigos.

## Recompensas
- **10 + 2 × oleada** K$ por cada oleada superada. Se rebajó desde `oleada × 20`, que acumulaba unos 1100 K$ por partida.
- **+25 K$ por OVNI y +40 K$ por jefe.** Eran 50 y 80 hasta la Fase 7.2 (`61ea7aa`): este juego pagaba 3-5 veces más K$ por minuto que los demás.
- Logros **`invaders_expert`** (más de 100 puntos) e **`invaders_champion`** (vencer al Virus Supremo).

## Historia
- `b72a289`: núcleo del juego con Flame.
- `c38ea61`: se arregló una **fuga de memoria** que lo ralentizaba y la música que no respetaba el silencio.
- `c87ed6f`: se hizo "más calmado" (ajuste de dificultad).
- `9541a04` (Fase 6, REN-4): un solo `Random` y `Paint` creados una vez, en vez de nuevos por enemigo, láser, partícula y frame.
- `61ea7aa` (Fase 7.2): recompensas de OVNI y jefes a la mitad.

## Componentes
`DeepSpaceBackground` · `PlayerShip` · `LaserComponent` · `InvaderEnemy` · `PowerupItem` · `GameParticleComponent`.

Ver [[Arquitectura de los minijuegos]].
