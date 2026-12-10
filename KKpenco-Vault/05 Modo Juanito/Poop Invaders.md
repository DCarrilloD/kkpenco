---
tags: [kkpenco, juanito, juegos]
aliases: [PoopInvadersFlameGame]
---
# Poop Invaders

`flame_games/flame_poop_invaders.dart` (1090 líneas, el juego más grande) · wrapper `poop_invaders_game.dart`

**Idea:** un matamarcianos. Mueves una **nave** arrastrando (`PanDetector`), dispara sola y tienes que acabar con **oleadas** de bacterias y aliens, y con **jefes finales**.

## Mecánicas
- **Oleadas:** las columnas y filas crecen con la oleada; la velocidad lateral es `40 + 3.5 × oleada`. Desde la oleada 2, la primera fila es de enemigos `fast`. Hay oleadas de `alien` o de `bacteria` y apariciones de **OVNIs**. Entre oleadas hay una pausa de 1,4 s.
- **Jefes:** de tipo `fire`, `electric` o `acid` (rotan), con vida `26 + 8 × nº de jefe`. El bonus de la categoría Social la reduce un 15 %. Al final está el **Virus Supremo**.
- **Power-ups** que caen (`PowerupItem`), **partículas** (`GameParticleComponent`) y textos flotantes con "wobble".
- **Escudo inicial** con el pasivo **Seguro de Vida** (o el escudo de un solo uso).
- Bonus de Estadísticas: la nave se mueve ×1.25. Bonus de Ubicaciones: modifica los láseres enemigos.

## Recompensas
- **10 + 2 × oleada** K$ por cada oleada superada. Se rebajó desde `oleada × 20`, que acumulaba unos 1100 K$ por partida.
- Logros **`invaders_expert`** (más de 100 puntos) e **`invaders_champion`** (vencer al Virus Supremo).

## Historia
- `b72a289`: núcleo del juego con Flame.
- `c38ea61`: se arregló una **fuga de memoria** que lo ralentizaba y la música que no respetaba el silencio.
- `c87ed6f`: se hizo "más calmado" (ajuste de dificultad).

## Componentes
`DeepSpaceBackground` · `PlayerShip` · `LaserComponent` · `InvaderEnemy` · `PowerupItem` · `GameParticleComponent`.

Ver [[Arquitectura de los minijuegos]].
