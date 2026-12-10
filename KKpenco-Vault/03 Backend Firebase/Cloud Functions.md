---
tags: [kkpenco, firebase, functions]
aliases: [functions/index.js, Functions]
---
# Cloud Functions

`flutter_app/functions/index.js` (262 líneas). **Node 22**, `firebase-functions` 7.2.5 (solo APIs **v2**) y `firebase-admin`. Desplegadas en **us-central1**. Requieren el plan **Blaze** (activo).

## Funciones

| Función | Disparador | Qué hace |
|---|---|---|
| `onEventCreated` | `events/{eventId}` creado | Push **"💩 ¡Nueva KK!"** («`username` acaba de registrar una KK») a todo el grupo menos al autor. Preferencia `events` |
| `onDuelCreated` | `duels/{duelId}` creado | Push **"⚔️ ¡Te han retado!"** al desafiado. Preferencia `duels` |
| `onDuelUpdated` | `duels/{duelId}` actualizado | Si el `status` cambia: `active` envía "⚔️ ¡Duelo aceptado!" y `finished` envía "🏁 Duelo finalizado" con el resultado, a los dos participantes |
| `onChatCreated` | `chat/{msgId}` creado | Push con el nombre del autor y el texto (máximo 80 caracteres, o "📷 Foto"). No avisa de los mensajes `system`. Preferencia `chat` (**desactivada por defecto**) |
| `deleteMyAccount` | `onCall` (callable) | Borra la cuenta completa en el servidor (ver abajo) |

## `notifyUsers()` (auxiliar)
1. Quita duplicados y excluye uids.
2. `db.getAll()` de los docs de usuario y filtra por `fcmToken` y la preferencia (`notifPrefs[key]` o el valor por defecto).
3. `messaging.sendEachForMulticast` con `notification` + `data` (strings) y prioridad Android `high`.
4. **Limpia los tokens caducados** (`registration-token-not-registered` / `invalid-registration-token`) con `FieldValue.delete()`.

Los valores por defecto `{events: true, duels: true, chat: false}` son **idénticos** a los de `DatabaseService.defaultNotifPrefs`. Si cambias uno, cambia el otro.

`allOtherUserUids()` lee **toda** la colección `users`. Es barato porque el grupo es pequeño.

## `deleteMyAccount`
Tiene que ir en el servidor (Admin SDK, sin reglas) porque las reglas no dejan al dueño borrar su doc de `users` ni sus KKs de más de 5 minutos. Antes, el borrado desde el cliente **fallaba siempre**.
1. Exige `request.auth` (si no, lanza `unauthenticated`).
2. Junta las referencias de `events where userId == uid`, `users/{uid}/monthly_stats/*` y `users/{uid}`.
3. Las borra en lotes de 500.
4. Storage: `deleteFiles` con los prefijos `avatars/{uid}` y `chat_images/{uid}/`. Si falla, no bloquea el resto.
5. **Al final**, `admin.auth().deleteUser(uid)`. Si algo falla a medias, la cuenta sigue existiendo y se puede reintentar.

No borra los **mensajes de chat** ni las **reacciones** del usuario, ni los **duelos** en los que participó.

## Despliegue
```bash
cd flutter_app/functions && npm install
cd .. && firebase deploy --only functions
firebase functions:list   # verificar
```

> [!todo] Pendiente
> **Alerta de presupuesto** (~5 €) en Google Cloud para las Functions. Está pendiente desde el plan v1. Ver [[Plan de mejoras v2 (pendiente)]].

Relacionado: [[Notificaciones push]].
