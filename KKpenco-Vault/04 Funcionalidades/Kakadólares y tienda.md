---
tags: [kkpenco, funcionalidad, economia]
aliases: [Kakadólares, KKKoins, kcoins, Tienda, Skins, Power-ups]
---
# Kakadólares y tienda

La moneda interna se guarda en `users/{uid}.kcoins`. En la UI se llama **Kakadólares**, **KKKoins** o **K$**.

## Cómo se ganan
| Acción | Kakadólares | Dónde |
|---|---|---|
| Registrar una KK | **15** de base | `addEvent` |
| … con GPS | +10 | |
| … con dificultad ≥ 4 | +5 | (no se puede elegir en la UI) |
| … con notas de más de 20 caracteres | +5 | |
| Compartir una KK en el chat | +10 | `sendChatMessage` |
| Enviar una foto al chat | +15 | `sendChatMessage` |
| Reaccionar a un mensaje | +2 | `reactToMessage` |
| [[Caca Catch]] | +2 por caca dorada; 10 % de probabilidad de +1 por caca normal | `onAddKcoins` |
| [[Flappy Poop]] | +5 por estrella | |
| [[Toilet Jump]] | puntuación ÷ 50 al terminar | |
| [[Poop Invaders]] | 10 + 2 × oleada, por cada oleada superada | |
| Título de la categoría Rachas | **+25 %** en lo que se gana en los minijuegos | [[Modo Juanito]] |

En mock, el saldo empieza en **50** de regalo.

## Cómo se gastan: la tienda del [[Modo Juanito]]

### Skins (aspectos)
| Skin | Nombre | Precio |
|---|---|---|
| 💩 | Clásica | 0 |
| 😎 | Molona | 100 |
| 🔥 | Caliente | 120 |
| 👑 | Real | 150 |
| 👽 | Alien | 200 |
| 🤖 | Robot | 250 |
| 🌈 | Arcoíris | 300 |
| 🦄 | Unicornio | 400 |

Con 3 skins desbloqueadas se consigue `fashion_poop`.

### Power-ups
| id | Nombre | Precio | Tipo | Efecto |
|---|---|---|---|---|
| `shield` | Escudo Burbuja | 30 | Un uso | Caca Catch y Flappy: absorbe un golpe. Toilet Jump: despegue con jetpack |
| `spring` | Súper Impulso | 40 | Un uso | Toilet Jump: salto inicial gigante |
| `magnet` | Imán de Caca | 50 | Un uso | Caca Catch: imán durante la fiebre |
| `life` | Vida Extra | 60 | Un uso | Caca Catch: empiezas con 4 vidas en vez de 3 |
| `passive_magnet` | Imán Pasivo | 150 | **Permanente** | Caca Catch: atrae siempre, más rápido y con más rango |
| `passive_insurance` | Seguro de Vida | 250 | **Permanente** | Flappy y Poop Invaders: empiezas con escudo |

- Los de un solo uso se marcan en `activePowerups.<id> = true` y se **consumen** al empezar una partida que los aprovecha (`consumePowerup`).
- Los pasivos se guardan como `activePowerups.passive_<id>` y no se gastan nunca.

## Implementación
- `buySkin` y `buyPowerupTransaction` validan el saldo **dentro de una transacción**. Antes, dos compras simultáneas podían dejar el saldo en negativo (fix v2 3.3).
- `addKcoins` usa `FieldValue.increment` y comprueba el umbral de 500 para `caca_capitalist` (con caché de sesión).
- Con 500 Kakadólares se consigue `caca_capitalist`.

> [!warning] Economía "de confianza"
> - Las reglas dejan al dueño escribir `kcoins` directamente.
> - **Borrar una KK en los primeros 5 minutos no devuelve los Kakadólares**: registrar y borrar varias veces es una forma de "farmear" monedas (y contadores de logros).
> Ver [[Pendientes, riesgos y hallazgos]].
