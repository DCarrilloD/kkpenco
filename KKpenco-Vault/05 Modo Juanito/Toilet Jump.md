---
tags: [kkpenco, juanito, juegos]
aliases: [ToiletJumpFlameGame]
---
# Toilet Jump

`flame_games/flame_toilet_jump.dart` (~710 líneas) · wrapper `toilet_jump_game.dart`

**Idea:** un juego de plataformas vertical, al estilo *Doodle Jump*. La caca **salta sola** y tú la mueves de lado (`HorizontalDragDetector` y toques).

## Mecánicas
- **Plataformas** (`PlatformType`): `normal`, `moving`, `fragile` y `superSpring`.
- **Objetos** (`ItemType`): `spring` (muelle), `jetpack` y `balloon`.
- **Enemigos:** `BacteriaEnemy`. Si las pisas, dan puntos extra que se suman a la puntuación por altura.
- **Puntuación** = altura alcanzada + bonus. El cielo cambia de color según la altura (tramos de 2000 y 5000).
- **Power-ups:**
  - `spring` (Súper Impulso): un salto inicial gigante;
  - `shield` (o el bonus de Juegos): **despegue con jetpack**.
- Bonus de Calendario: **+20 %** de probabilidad de que aparezcan objetos. Bonus de Ubicaciones: −10 % de gravedad.

## Recompensas
- K$ = **puntuación ÷ 50** al terminar (`onGameOver(score, coinsEarned)`).
- Logro **`jump_master`** con 1000 m.

## Componentes
`ParallaxSky` (shader regenerado cada 40 px) · `JumpingPoop` · `JumpPlatform` · `BacteriaEnemy`.

**`JumpingPoop`** (el jugador):
- Desde el PR del 2026-12-16 se pinta centrado en su hitbox; antes se veía 15 px arriba y a la izquierda y parecía flotar sobre las plataformas.
- Se estira y se aplasta desde la base, contra la plataforma.
- Las llamas de 🔥, los destellos de 🦄 y el escáner de 🤖 se animan en cada frame, y parpadea con `PoopBlink`.
- El globo sale en tonos planos.
- Tests en `test/toilet_jump_player_test.dart`.

Ver [[Arquitectura de los minijuegos]].
