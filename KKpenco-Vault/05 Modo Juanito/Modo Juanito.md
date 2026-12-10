---
tags: [kkpenco, juanito, juegos]
aliases: [Juanito, Modo Zen, JuanitoModeScreen]
---
# Modo Juanito

`lib/screens/juanito_mode_screen.dart` (1454 líneas). Es la "sesión en el trono": un modo Zen con cronómetro, música, una tienda y **cuatro minijuegos**. Se abre con el botón **"Modo Juanito"** del [[Tracker]].

## Flujo
```mermaid
flowchart LR
  TR[Tracker] -->|push| Z[Zen: cronómetro + música]
  Z --> M[Menú de juegos]
  M --> CC[Caca Catch] & FP[Flappy Poop] & TJ[Toilet Jump] & PI[Poop Invaders]
  Z --> S[Tienda: skins y power-ups]
  CC & FP & TJ & PI -->|game over: puntuación + K$| Z
  Z -->|Terminar sesión: pop con minutos| TR
```
- `enum ActiveGame { none, selectMenu, cacaCatch, flappyPoop, toiletJump, poopInvaders, storeMenu }` decide qué se pinta en la zona dinámica.
- **Terminar la sesión** (`_finishZenSession`) devuelve al tracker `max(1, minutos transcurridos)`, que se usa como duración de la KK.

## Piezas del modo
| Pieza | Detalle |
|---|---|
| **Reloj Zen** | Vive en un `ValueNotifier`, así que no reconstruye la pantalla cada segundo |
| **Música** | Dos pistas **locales** (`assets/audio/Village_of_Seven_Springs.mp3` y `First_Light_on_the_Ridge.mp3`). Antes se reproducía en streaming desde una URL (fix v2 4.7). Se pausa en segundo plano (fix v1 2.3) |
| **Silencio global** | `JuanitoModeScreen.isMutedNotifier` (`ValueNotifier` estático), guardado en `SharedPreferences` con la clave `games_muted` |
| **Récords** | Por dispositivo, en `SharedPreferences`: `high_score_caca_catch`, `high_score_flappy_poop`, `high_score_toilet_jump` y `high_score_poop_invaders` |
| **Perfil Zen** | `getUserZenProfile`: kcoins, skin equipada, skins desbloqueadas, título y power-ups activos. Si falla la lectura, usa un perfil por defecto para no mostrar errores |
| **Tienda** | Ver [[Kakadólares y tienda]] |
| **Precarga** | Al entrar se precargan los SFX (`AudioPool`) y, al salir, se libera la caché de texturas (`SpriteCache.clear`) |

## Al empezar una partida
1. Se aplican la skin equipada y los power-ups.
2. `_consumeOneTimePowerups` gasta los de un solo uso que ese juego aprovecha: `shield` en Caca Catch, Flappy e Invaders; `spring` en Toilet Jump; `magnet` y `life` en Caca Catch.
3. Los Kakadólares que da el juego llegan por `onAddKcoins` → `DatabaseService.addKcoins`. Con el bonus de la categoría Rachas, ×1.25 redondeado hacia arriba.

## Bonus por título equipado
El título equipado (el `rewardTitle` de un logro) da un bonus según su **categoría** (`Achievement.getCategoryByTitle` + `getBuffDescription`):

| Categoría | Nombre | Efecto en el código |
|---|---|---|
| 🔥 Rachas | Fiebre del Oro | +25 % de K$ en los minijuegos |
| 📅 Calendario | Suerte Madrugadora | +20 % de probabilidad de objetos especiales (muelles en Toilet Jump) |
| 📊 Estadísticas | Atleta del Retrete | Más agilidad (por ejemplo, la nave de Invaders se mueve ×1.25) |
| 📍 Ubicaciones | Trotamundos Flotante | −10 % de gravedad (Flappy, Toilet Jump) y efecto en los láseres enemigos de Invaders |
| 🤝 Social | Carisma Intimidante | −15 % de vida de los jefes de Invaders |
| 🎮 Juegos | Alma de Arcade | +1 vida en Caca Catch, escudo en Flappy, jetpack inicial en Toilet Jump |
| 🐣 Primeros pasos | Moda Inicial | Sin efecto |

Ver [[Logros]] y [[Arquitectura de los minijuegos]].
