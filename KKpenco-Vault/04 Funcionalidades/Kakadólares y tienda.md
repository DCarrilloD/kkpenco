---
tags: [kkpenco, funcionalidad, economia]
aliases: [Kakadólares, KKKoins, kcoins, Tienda, Skins, Power-ups]
---
# Kakadólares y tienda

La moneda interna se guarda en `users/{uid}.kcoins`. En la UI se llama **Kakadólares**, **KKKoins** o **K$**.

## Cómo se ganan
| Acción | Kakadólares | Dónde |
|---|---|---|
| Registrar una KK | **15** de base | `addEvent` (`KKEvent.kcoinsReward`) |
| … con GPS | +10 | |
| … con dificultad ≥ 4 | +5 | |
| … con notas de más de 20 caracteres | +5 | |
| Compartir una KK en el chat | +10, **3 veces al día** | `sendChatMessage` |
| Enviar una foto al chat | +15, **3 veces al día** | `sendChatMessage` |
| Reaccionar a un mensaje | +2, **10 veces al día** | `reactToMessage` |
| [[Caca Catch]] | +2 por caca dorada; 10 % de probabilidad de +1 por caca normal | `onAddKcoins` |
| [[Flappy Poop]] | +5 por estrella | |
| [[Toilet Jump]] | puntuación ÷ 50 al terminar | |
| [[Poop Invaders]] | 10 + 2 × oleada, por cada oleada superada; +25 por ovni y +40 por jefe | |
| Título de la categoría Rachas | **+25 %** en lo que se gana en los minijuegos | [[Modo Juanito]] |

**Tope diario del chat** (Fase 7.2, `317f374`): antes no había límite, y quitar y volver a poner una reacción daba +2 cada vez. Pasado el tope el chat se usa sin cobrar, y los logros (`socializer`, `toilet_photo`, `critic`) siguen igual. El contador va en `users/{uid}.chatRewards = {day, reaction, share, photo}`, en la misma transacción que los K$, y vuelve a 0 al cambiar el día local (`nextChatRewards`, función pura).

**Minijuegos**: la partida acumula los K$ y los guarda con **una escritura al terminar** (REN-2, Fase 1), no una por moneda. El +25 % del título de Rachas se aplica al total (`Achievement.kcoinsWithBuff`). Antes se redondeaba hacia arriba moneda a moneda, y +1 pasaba a +2. En la Fase 7.2 el ovni bajó de 50 a 25 y el jefe de 80 a 40: Poop Invaders pagaba 3-5 veces más por minuto que los demás.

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
- `addKcoins` usa `FieldValue.increment` y comprueba el umbral de 500 para `caca_capitalist` (con caché de sesión). También se comprueba tras cobrar en el chat.
- Con 500 Kakadólares se consigue `caca_capitalist`.
- Todo vive en `EconomyRepository` (Firestore y mock). Ver [[DatabaseService]].

> [!warning] Economía "de confianza", pero acotada
> - Desde la Fase 4, las reglas limitan lo que el dueño escribe: `kcoins` sube como mucho 5000 por escritura y `unlockedSkins` solo cambia si bajan los `kcoins` (SEG-2). Con un cliente modificado aún se puede hacer trampa dentro de esos límites. Ver [[Reglas de seguridad]].
> - El tope diario del chat lo aplica la app, no las reglas.
> - Borrar una KK de menos de 5 minutos **devuelve sus Kakadólares** (sin bajar de 0) y deshace sus contadores y logros (BUG-4, Fase 3). Antes, registrar y borrar servía para "farmear" monedas.
