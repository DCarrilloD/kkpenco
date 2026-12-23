---
tags: [kkpenco, funcionalidad, social]
aliases: [Chat, COS, chat_screen.dart]
---
# Chat COS

`lib/screens/chat_screen.dart` (~740 líneas). Es la pestaña 2 ("COS CHAT"). Los datos van por `ChatRepository` (`firestore_chat_repository.dart` y `mock_chat_repository.dart`, Fase 7.3). Ver [[DatabaseService]].

## Tipos de mensaje (`ChatMessage.type`)
| Tipo | Origen | Recompensa |
|---|---|---|
| `text` | Escribir (como mucho 500 caracteres) | — |
| `image` | Foto con `image_picker`, subida a `chat_images/{uid}/{millis}.jpg`; la URL va en `metadata.imagePath` | +15 kcoins (3 al día); con 5 fotos, `toilet_photo` |
| `share_poop` | "Compartir" una KK desde el [[Tracker]]. Se pinta como tarjeta (`_buildSharedPoopCard`) | +10 kcoins (3 al día) y `socializer` |
| `system` | Duelos y empujones. `userId: 'system'` + `senderUid` | — |

`game_challenge` (retos de minijuego) y `updateChallengeAttempts` eran código muerto: nunca se creaban y se borraron en la Fase 7 (ARQ-3, `9d43e88`).

## Funciones
- **Stream** de los últimos **50** mensajes (`orderBy timestamp desc` + `limit`), invertido para mostrarlo en orden cronológico.
- **Auto-scroll** inteligente: baja al final solo en la carga inicial, si ya estabas abajo (`_isNearBottom`) o si el mensaje es tuyo (fix v1 fase 4).
- **Reacciones con emoji**: un toque largo abre el menú con 6 emojis fijos (👍 💩 😂 🔥 👏 👑). Funciona como interruptor (pones o quitas la tuya). Al quitar la última, la clave se borra y no queda «👍 0» (BUG-7, Fase 1). Hay +2 kcoins por reacción añadida, hasta 10 al día, y con 10 reacciones, `critic`. Se hace en una transacción sobre `reactions` y `users.reactionsCount`. Desde la Fase 4, las reglas solo dejan tocar un emoji por escritura y solo el uid propio (SEG-3).
- **"Escribiendo…"**: `typing/{uid}` se escribe al teclear, con *debounce*, y se borra al parar o al salir. Los lectores filtran los docs de menos de 8 s, con un tick de 3 s para que no se queden pegados (fix v1 3.3). Lo muestra un `_TypingBubble` animado.
- **Borrar** mensaje: el autor o un admin (en cliente y en reglas).
- **Denunciar y bloquear** (requisito de Google Play, 2026-12-23): en los mensajes ajenos, el toque largo o los tres puntos junto al nombre abren «Denunciar mensaje» y «Bloquear a X». Los mensajes de un bloqueado, su «escribiendo…» y los avisos de sistema que provoca (`senderUid`) dejan de verse (`isFromBlockedUser`). El chat no se pinta hasta saber a quién se ha bloqueado. Se desbloquea en Perfil → «Privacidad y normas».
- **Push** de chat: desactivado por defecto (opt-in). Ver [[Notificaciones push]].

## Mensajes de sistema que aparecen
- ⚔️ Desafío creado, duelo aceptado y duelo finalizado con el marcador. Los duelos que vencen sin que nadie registre los cierra y anuncia la Function diaria `closeExpiredDuels`. Ver [[Cloud Functions]].
- ⚡ Empujón de racha

El mensaje «¡X ha desbloqueado el logro…!» ya no existe: `shareAchievementToChat` no lo llamaba ninguna pantalla y se borró en la Fase 7.3.

Relacionado: [[Ranking, duelos y empujones]] · [[Logros]] · [[Reglas de seguridad]].
