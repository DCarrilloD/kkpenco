---
tags: [kkpenco, funcionalidad, social]
aliases: [Chat, COS, chat_screen.dart]
---
# Chat COS

`lib/screens/chat_screen.dart` (736 líneas). Es la pestaña 2 ("COS CHAT").

## Tipos de mensaje (`ChatMessage.type`)
| Tipo | Origen | Recompensa |
|---|---|---|
| `text` | Escribir | — |
| `image` | Foto con `image_picker`, subida a `chat_images/{uid}/{millis}.jpg`; la URL va en `metadata.imagePath` | +15 kcoins; con 5 fotos, `toilet_photo` |
| `share_poop` | "Compartir" una KK desde el [[Tracker]]. Se pinta como tarjeta (`_buildSharedPoopCard`) | +10 kcoins y `socializer` |
| `system` | Logros, duelos y empujones. `userId: 'system'` + `senderUid` | — |
| `game_challenge` | Declarado, **nunca se crea** (código muerto junto a `updateChallengeAttempts`) | — |

## Funciones
- **Stream** de los últimos **50** mensajes (`orderBy timestamp desc` + `limit`), invertido para mostrarlo en orden cronológico.
- **Auto-scroll** inteligente: baja al final solo en la carga inicial, si ya estabas abajo (`_isNearBottom`) o si el mensaje es tuyo (fix v1 fase 4).
- **Reacciones con emoji**: un toque largo abre el menú. Funciona como interruptor (pones o quitas la tuya). Hay +2 kcoins por reacción añadida y, con 10, `critic`. Se hace en una transacción sobre `reactions` y `users.reactionsCount`.
- **"Escribiendo…"**: `typing/{uid}` se escribe al teclear, con *debounce*, y se borra al parar o al salir. Los lectores filtran los docs de menos de 8 s, con un tick de 3 s para que no se queden pegados (fix v1 3.3). Lo muestra un `_TypingBubble` animado.
- **Borrar** mensaje: el autor o un admin (en cliente y en reglas).
- **Push** de chat: desactivado por defecto (opt-in). Ver [[Notificaciones push]].

## Mensajes de sistema que aparecen
- 🏆 «¡X ha desbloqueado el logro: *"…"*!» (si decides compartir el logro)
- ⚔️ Desafío creado, duelo aceptado y duelo finalizado con el marcador
- ⚡ Empujón de racha

Relacionado: [[Ranking, duelos y empujones]] · [[Logros]] · [[Reglas de seguridad]].
