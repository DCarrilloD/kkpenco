---
tags: [kkpenco, firebase, seguridad]
aliases: [firestore.rules, storage.rules, Reglas]
---
# Reglas de seguridad

`flutter_app/firestore.rules` (~230 líneas) y `flutter_app/storage.rules`. La Fase 4 endureció las de Firestore (SEG-2, SEG-3, SEG-4 y SEG-5).

> [!success] Desplegadas el 2026-12-16
> Estas reglas están en producción desde el 2026-12-16, antes de repartir el APK nuevo como pedía el orden: con las reglas viejas no se podía escribir `users/{uid}/private`. Los APK anteriores pueden fallar al guardar algunos datos. Ver [[Comandos, build y despliegue#Despliegue pendiente de las fases 1-7 (en este orden)]].

> [!warning] Sin desplegar: `reports` (2026-12-23)
> El bloque de la colección `reports` es posterior a ese despliegue. Hasta desplegarlo, denunciar falla con un error de permisos.

Tienen 51 tests contra el emulador en `rules_tests/firestore.test.js`. Ver [[Tests]].

## Firestore
Funciones auxiliares:
- `isAdmin()` lee `users/{request.auth.uid}.role == 'admin'`.
- `shortText(data, key, max)`: el texto, si está, no pasa de `max` caracteres (SEG-5). La UI corta antes, con límites más estrictos (`lib/utils/text_limits.dart`).
- `ownerFieldsOk`, `rivalRewardOk`, `reactionsOk` y `metadataOk`: ver abajo.

| Colección | read | create | update | delete |
|---|---|---|---|---|
| `users/{uid}` | autenticado | el propio uid, sin `role` o con `role == 'user'`, y `ownerFieldsOk` | el dueño, **sin tocar `role`** y con `ownerFieldsOk`; otro usuario, solo `rivalRewardOk`; o un admin | solo admin |
| `users/{uid}/private/{docId}` | **solo el dueño** | solo el dueño | solo el dueño | solo el dueño |
| `users/{uid}/monthly_stats/*` | autenticado | dueño o admin | dueño o admin | dueño o admin |
| `events/{id}` | autenticado | `userId == auth.uid`, `timestamp` de tipo timestamp, `consistency`/`color` string, `difficulty` 1-5, notas ≤ 1000 | dueño o admin, sin cambiar `userId`, con `difficulty` válida y notas ≤ 1000 | admin, o el dueño **antes de 5 min** (`request.time - timestamp`) |
| `chat/{id}` | autenticado | `content` string ≤ 2000, `timestamp`, y `userId == auth.uid` o mensaje `system` con `senderUid == auth.uid` | solo `reactions` (con `reactionsOk`) y `metadata` (con `metadataOk`) | dueño o admin |
| `typing/{uid}` | autenticado | el propio uid | el propio uid | el propio uid |
| `duels/{id}` | participantes o admin | el retador firma, 2 participantes, `status == 'pending'` | participantes o admin, sin cambiar quiénes participan | participantes o admin |
| `reports/{id}` | solo admin | `reportOk` | `reportOk` (repetir la denuncia) | solo admin |
| `authorized_emails/{email}` | solo admin | solo admin | solo admin | solo admin |

### Límites de la economía (SEG-2)
`ownerFieldsOk` comprueba solo las claves que cambian:
- **`kcoins`**: bajar es libre; subir, como mucho **5000 por escritura** (una partida larga vuelca cientos). Hasta 5000 se permite siempre, para salir de un saldo negativo antiguo.
- **`poopCount`**: solo cambia de uno en uno (`addEvent` suma 1 y `deleteEvent` resta 1). Restaurar una copia lo escribe en absoluto, pero eso lo hace la Function `restoreBackup`.
- **`duelsCompleted`**: solo sube de uno en uno.
- **`unlockedSkins`**: solo cambia si en la misma escritura bajan los `kcoins` (las skins se compran).
- **`username`**: como mucho 100 caracteres.

No se limitan las rachas, `achStats` ni `activePowerups`: hay datos antiguos desfasados, y un límite rompería el batch de `addEvent` o `deleteEvent`.

`rivalRewardOk` es lo único que un usuario puede escribir en el doc de otro: al cerrar un duelo, `duelsCompleted + 1` y añadir el logro `duelist`, sin quitar nada.

### Chat (SEG-3)
- **Reacciones**: cada escritura toca como mucho un emoji de los 6 fijos (👍 💩 😂 🔥 👏 👑), y solo añade o quita el uid de quien escribe.
- **`metadata`** (retos de minijuego): solo `attempts` (y de ahí, solo la entrada propia), `leaderName` y `leaderScore`. La app ya no crea retos: se borraron con el código muerto en la Fase 7 (`9d43e88`). Si nadie los recupera, `metadataOk` se puede quitar en un despliegue futuro de las reglas.
- **Mensajes `system`**: logros, duelos y empujones se publican como "Sistema", pero firmados con `senderUid`.

### Denuncias
`reportOk` exige que firme quien denuncia, que no se denuncie a sí mismo, que el ID corresponda, un motivo de la lista fija y la hora del servidor. Si se denuncia un mensaje, `reportedMessageOk` comprueba que el autor, el texto y la foto coinciden con los del mensaje real: nadie puede inventarse lo que otro dijo.

## Storage
| Ruta | read | write |
|---|---|---|
| `chat_images/{uid}/{file}` | autenticado | el propio uid, menos de 10 MB, `image/*` |
| `avatars/{file}` | autenticado | `file == auth.uid + '.jpg'`, menos de 5 MB, `image/*` |
| resto | ❌ | ❌ |

## Modelo de confianza (lo que las reglas NO protegen)
Siguen pensadas para un **grupo de amigos**. Desde la Fase 4 los abusos están acotados, pero no cerrados:
- Dentro de los límites, el dueño sigue escribiendo su doc: con un cliente modificado puede sumarse hasta 5000 K$ por escritura, o tocar sus rachas y `achStats`.
- El tope diario de K$ del chat lo aplica la app, no las reglas.
- `timestamp` de los eventos lo pone el cliente, así que se pueden crear KKs con fechas pasadas.
- Cualquier usuario registrado puede leer todos los eventos, el chat, las fotos y los perfiles públicos. Quién puede registrarse lo decide la lista blanca, que aplica en el servidor la Function `checkWhitelist` (SEG-1). Ver [[Panel de administración y whitelist]].
- El email y los tokens FCM ya no están en el doc público: viven en `private/data` (SEG-4).

Más contexto en [[Pendientes, riesgos y hallazgos]].
