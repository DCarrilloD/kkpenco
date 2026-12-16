---
tags: [kkpenco, juanito, juegos]
aliases: [ToiletJumpFlameGame]
---
# Toilet Jump

`flame_games/flame_toilet_jump.dart` (~970 líneas) · wrapper `toilet_jump_game.dart`

**Idea:** un juego de plataformas vertical, al estilo *Doodle Jump*. La caca **salta sola** y tú la mueves de lado (`HorizontalDragDetector` y toques).

## Mecánicas
- **Plataformas** (`PlatformType`): `normal`, `moving`, `fragile` y `superSpring`.
- **Objetos** (`ItemType`): `spring` (muelle), `jetpack` y `balloon`.
- **Enemigos:** `BacteriaEnemy`. Si las pisas, dan puntos extra que se suman a la puntuación por altura.
- **Puntuación** = altura alcanzada + bonus. El cielo cambia con la altura: día, atardecer (~8000 px), noche (~14000) y espacio (~24000).
- **Power-ups:**
  - `spring` (Súper Impulso): un salto inicial gigante;
  - `shield` (o el bonus de Juegos): **despegue con jetpack**.
- Bonus de Calendario: **+20 %** de probabilidad de que aparezcan objetos. Bonus de Ubicaciones: −10 % de gravedad.

## Recompensas
- K$ = **puntuación ÷ 50** al terminar (`onGameOver(score, coinsEarned)`).
- Logro **`jump_master`** con 1000 m.

## Componentes
`ParallaxSky` · `JumpingPoop` · `JumpPlatform` · `BacteriaEnemy`, con el estilo de la portada y los colores de `GamePalette`.

**`ParallaxSky`** (PR del 2026-12-16, el segundo):
- Empieza de día, azul claro con nubes como en la portada, y al subir se vuelve atardecer, noche y espacio (`skyColors`, por tramos).
- El degradado se rehace cada 40 px de ascenso o si cambia la pantalla.
- Nubes en tres formas (texturas `jump_cloud|i`) con parallax, que se desvanecen al atardecer (`cloudOpacity`).
- Estrellas que salen de noche (`starOpacity`) y destellos siempre; titilan con el reloj del juego.
- El marcador del wrapper lleva fondo oscuro para leerse sobre el cielo claro.

**`JumpPlatform`:**
- Píldoras planas con contorno y el color de siempre por tipo, con su marca: flechas en la móvil, grieta en la frágil y flechas hacia arriba en la de supersalto.
- Texturas `jump_platform|tipo` y `jump_item|objeto`, preparadas al cargar (`preload`).
- Se hunden un poco al aterrizar (`landDip`).
- La frágil se parte por la grieta y sus trozos caen (`breakDuration`).
- El jetpack flota, el globo se mece y el muelle se encoge al usarlo.

**`BacteriaEnemy`:**
- La de Caca Catch (`BacteriaDrawer`, compartida), a la medida de su hitbox.
- Al pisarla se aplasta y cae (`squash`, `squashDuration`) en vez de desaparecer.

**`JumpingPoop`** (el jugador):
- Desde el PR del 2026-12-16 se pinta centrado en su hitbox; antes se veía 15 px arriba y a la izquierda y parecía flotar sobre las plataformas.
- Se estira y se aplasta desde la base, contra la plataforma.
- Las llamas de 🔥, los destellos de 🦄 y el escáner de 🤖 se animan en cada frame, y parpadea con `PoopBlink`.
- El globo sale en tonos planos.
- Tests en `test/toilet_jump_player_test.dart`.

Tests del resto en `test/toilet_jump_bacteria_test.dart`, `toilet_jump_platforms_test.dart` y `toilet_jump_sky_test.dart`. Sin `Paint`, `Random` ni degradados creados en cada frame (REN-4).

Ver [[Arquitectura de los minijuegos]].
