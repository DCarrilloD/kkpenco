---
tags: [kkpenco, firebase, seguridad]
aliases: [firestore.rules, storage.rules, Reglas]
---
# Reglas de seguridad

## Firestore
Función auxiliar: `isAdmin()` lee `users/{request.auth.uid}.role == 'admin'`.

| Colección | read | create | update | delete |
|---|---|---|---|---|
| `users/{uid}` | autenticado | el propio uid, sin `role` o con `role == 'user'` | el dueño, **sin tocar `role`**; **cualquiera**, si solo cambia `duelsCompleted`/`achievements`; o un admin | solo admin |
| `users/{uid}/monthly_stats/*` | autenticado | dueño o admin | dueño o admin | dueño o admin |
| `events/{id}` | autenticado | `userId == auth.uid`, `timestamp` de tipo timestamp, `consistency`/`color` string, `difficulty` 1-5 | dueño o admin, sin cambiar `userId` y con `difficulty` válida | admin, o el dueño **antes de 5 min** (`request.time - timestamp`) |
| `chat/{id}` | autenticado | `userId == auth.uid`, o mensaje `system` con `senderUid == auth.uid` | solo cambios en `reactions`/`metadata` | dueño o admin |
| `typing/{uid}` | autenticado | el propio uid | el propio uid | el propio uid |
| `duels/{id}` | participantes o admin | el retador firma, 2 participantes, `status == 'pending'` | participantes, sin cambiar quiénes participan | participantes o admin |
| `authorized_emails/{email}` | solo admin | solo admin | solo admin | solo admin |

### Por qué hay excepciones
- **`duelsCompleted` y `achievements` de otros usuarios**: al terminar un duelo, el cliente de quien registró la última KK escribe las recompensas de **los dos** participantes.
- **Mensajes `system`**: logros, duelos y empujones se publican como "Sistema", pero firmados con `senderUid`.

## Storage
| Ruta | read | write |
|---|---|---|
| `chat_images/{uid}/{file}` | autenticado | el propio uid, menos de 10 MB, `image/*` |
| `avatars/{file}` | autenticado | `file == auth.uid + '.jpg'`, menos de 5 MB, `image/*` |
| resto | ❌ | ❌ |

## Modelo de confianza (lo que las reglas NO protegen)
Las reglas están pensadas para un **grupo de amigos**, no para usuarios hostiles:
- El dueño puede escribir **cualquier campo** de su doc salvo `role`: `kcoins`, `poopCount`, `achievements`, rachas… Se puede hacer trampa con un cliente modificado.
- Cualquier usuario autenticado puede tocar `duelsCompleted`/`achievements` de **otro** usuario.
- `timestamp` de los eventos lo pone el cliente, así que se pueden crear KKs con fechas pasadas.
- **Cualquiera puede registrarse** (la whitelist no se aplica) y, con eso, leer todos los eventos, el chat, las fotos y los perfiles. Es el ítem **2.3** pendiente: [[Plan de mejoras v2 (pendiente)]].

Más contexto en [[Pendientes, riesgos y hallazgos]].
