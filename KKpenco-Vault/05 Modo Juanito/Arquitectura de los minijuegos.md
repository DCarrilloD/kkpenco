---
tags: [kkpenco, juanito, juegos, flame]
aliases: [Flame, Minijuegos, FlameGameHost]
---
# Arquitectura de los minijuegos

Los cuatro minijuegos usan **Flame 1.38** (subió desde 1.37 en la Fase 7.7, pendiente de probar en un móvil) con el *Flame Component System*. La migración desde la implementación anterior (CustomPainter + Timer) está **terminada**.

## Capas
```mermaid
flowchart TB
  JMS[JuanitoModeScreen] --> W["*_game.dart (wrapper StatefulWidget)"]
  W --> H[FlameGameHost: cabecera, borde, HUD, pausa/fin]
  H --> GW[GameWidget]
  GW --> FG["Flame*Game extends FlameGame"]
  FG --> C1[Componentes: jugador, enemigos, objetos, fondo]
  H --> OV[InGameOverlay: pausa / game over]
  FG -. callbacks tipados .-> W
```

| Fichero | Papel |
|---|---|
| `juanito_mode/caca_catch_game.dart`, `flappy_poop_game.dart`, `toilet_jump_game.dart`, `poop_invaders_game.dart` | **Wrappers** finos: crean el `FlameGame` con sus parámetros (skin, power-ups, bonus) y llevan la puntuación y las vidas en el estado de Flutter |
| `juanito_mode/flame_game_host.dart` | Envoltorio común: puntuación, título, botones de silencio, pausa y salir, contenedor con borde, HUD encima y overlay |
| `juanito_mode/in_game_overlay.dart` | Pantalla de pausa y de fin de partida |
| `juanito_mode/shared_game_components.dart` | `GameAudio`, `FloatingTextComponent` `PoopSkinDrawer` (la caca de cada skin con el estilo de las portadas: contorno, sombreado plano, ojos con brillos; efectos animados aparte con `drawBackEffects`/`drawFrontEffects`, que los tres jugadores pintan en cada frame) `PoopBlink` (el parpadeo común) y `BacteriaDrawer` (la bacteria de Caca Catch y Toilet Jump) |
| `juanito_mode/game_palette.dart` | `GamePalette`: los colores de los minijuegos (tonos de cada skin, alas, tuberías y ciudad de Flappy) |
| `flame_games/flame_*.dart` | La lógica de cada juego (`FlameGame` + componentes) |
| `flame_games/sprite_rasterizer.dart` | `SpriteRasterizer`, `SpriteCache` y `EmojiSprites` |

### Comunicación entre Flutter y Flame
Va por **callbacks tipados en el constructor del juego**: `onGameOver(score)` (o `(score, coins)` en Toilet Jump), `onScoreChanged`, `onAddKcoins`, `onLivesChanged`, `onFeverChanged(isFever, progreso)`, `onWaveChanged`… La interfaz común (pausa, fin) la dibuja `FlameGameHost` en Flutter.

No se usa `GameWidget.overlays`: todo va por callbacks y el host. (`CLAUDE.md` decía lo contrario hasta la Fase 7.8.)

### Componentes
Cada entidad es un `PositionComponent` con `HasGameReference<XGame>` y `CollisionCallbacks`. El juego usa `HasCollisionDetection` y el gesto que necesite (`PanDetector`, `TapCallbacks`, `HorizontalDragDetector`).

## Optimización de rendimiento (Fase 4 del plan v2, terminada)
| # | Problema | Solución |
|---|---|---|
| 4.1 | `TextPainter` creado y maquetado **en cada frame** por cada emoji (el mayor coste) | `EmojiSprites`: cada emoji se rasteriza **una vez** a 3x (`toImageSync`), y luego solo `drawImageRect` con el alpha del `Paint` |
| 4.2 | `FlameAudio.play` creaba un `AudioPlayer` por cada sonido | `GameAudio` con un **`AudioPool`** por efecto, creados una vez por sesión (con *fallback*) |
| 4.3 | Rasterizado **por instancia** | `SpriteCache` **por tipo**: una textura compartida entre instancias y partidas, que se libera una sola vez al salir |
| 4.4 | Fondos y tuberías redibujados enteros en cada frame | `ui.Picture` por nivel o fiebre; el shader de `ParallaxSky` cada 40 px; shaders `static final` en `PipePair` |
| 4.5 | Vibración en **cada** disparo automático | Solo en impactos y eventos importantes |
| 4.6 | Texturas sin `dispose` | Limpieza centralizada con `SpriteCache.clear` |
| — | Los `Picture` de los fondos esperaban al recolector tras cada partida: `GameWidget` no avisa a los componentes al soltar el juego | `FlameGameHost` llama a `FlameGame.dispose()` con el juego anterior al reiniciar (al acabar el frame) y con el último al salir, así que les llega `onRemove` (`test/flame_game_host_test.dart`) |
| 4.8 | Animaciones con `DateTime.now()` en el render | Tiempo acumulado con `dt` |
| — | `FloatingTextComponent` maquetaba el texto en cada frame | Se rasteriza una vez y se desvanece con alpha (`wobble:` para Invaders) |
| REN-4 (Fase 6) | `Random()` y `Paint` nuevos por enemigo, láser, partícula y frame en Flappy e Invaders | Un `Random` por juego, `Paint` estáticos o creados una vez, valores fijos precalculados con la misma semilla, y degradados y `Path` reutilizados (`9541a04`) |

**No se hizo** el *pooling* opcional de láseres y partículas: `_disableAndPool()` sigue siendo `removeFromParent()`. Solo se hará si un perfilado lo pide.

`test/flame_render_smoke_test.dart` pinta varios frames seguidos de los componentes que tocó la Fase 6.

> [!todo] Pendiente
> Validar FPS y batería de los 4 juegos en un **Android real**, ya con Flame 1.38. En Windows (mock) solo se comprobó que compila y que pasan los tests. Ver [[Plan de mejoras v2 (pendiente)]].

Juegos: [[Caca Catch]] · [[Flappy Poop]] · [[Toilet Jump]] · [[Poop Invaders]].
