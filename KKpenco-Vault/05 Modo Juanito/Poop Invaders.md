---
tags: [kkpenco, juanito, juegos]
aliases: [PoopInvadersFlameGame]
---
# Poop Invaders

`flame_games/flame_poop_invaders.dart` (~1440 líneas, el juego más grande) · wrapper `poop_invaders_game.dart`

**Idea:** un matamarcianos. Mueves una **nave** arrastrando (`PanDetector`), dispara sola y tienes que acabar con **oleadas** de bacterias y aliens, y con **jefes finales**.

## Mecánicas
- **Oleadas:** las columnas y filas crecen con la oleada; la velocidad lateral es `40 + 3.5 × oleada`. Desde la oleada 2, la primera fila es de enemigos `fast`. Hay oleadas de `alien` o de `bacteria` y apariciones de **OVNIs**. Entre oleadas hay una pausa de 1,4 s.
- **Jefes:** llegan por tiempo de partida (30, 75, 135, 210, 295… s). De tipo `fire`, `electric` o `acid` (rotan), con vida `26 + 8 × nº de jefe`. El bonus de la categoría Social la reduce un 15 %.
- **Virus Supremo** (`bossType: 'virus'`): es el **4.º jefe**, a los 210 s; después siguen los normales. Esfera magenta erizada con corona, 80 de vida, flota arriba y abajo y usa por turnos el ataque de cada jefe (meteorito, rayo en zigzag, ácido) cada 1,8 s; tres núcleos en órbita anuncian el siguiente. Al vencerlo da 2000 puntos, 60 K$, 2 power-ups y el logro `invaders_champion` (callback `onVirusDefeated`).
- **Disparo** automático cada 0,30 s (0,15 s con disparo rápido).
- **Power-ups** que caen (`PowerupItem`) en una caja oscura de borde de color que se balancea y late, para no confundirlos con los disparos enemigos (bolas que caen rectas). Se cogen donde se ve la caja: hitbox de radio 16 para la caja de 32 px. También **partículas** (`GameParticleComponent`) y textos flotantes con "wobble".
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

**Jefes:**
- El de fuego lleva un aura en forma de llama cerrada, con tres lenguas que se mueven, que se cierra por debajo del cuerpo. Antes se cortaba recta a la altura del centro.
- Virus Supremo:
  - halo, esfera y corona en tonos planos, como las portadas;
  - sus tres núcleos giran en una órbita achatada (`coreOrbitX`, `coreOrbitY`), como un anillo inclinado: la mitad de atrás pasa por detrás del virus y ninguno llega a la barra de vida;
  - el núcleo que se carga brilla con un círculo translúcido, sin desenfoque.
- `test/poop_invaders_detalles_test.dart` comprueba el aura, el hitbox del power-up y los núcleos.

**`PlayerShip`:**
- El váter es una textura común a todas las skins (`invaders_ship`) y el piloto, otra por skin (`invaders_pilot|skin`, más la de ojos cerrados).
- Entre medias se pintan en cada frame los efectos de la skin (llamas de 🔥, destellos de 🦄, escáner de 🤖); antes iban congelados en la textura.
- El piloto parpadea con `PoopBlink`.

Ver [[Arquitectura de los minijuegos]].
