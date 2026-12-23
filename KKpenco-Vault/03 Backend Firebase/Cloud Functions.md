---
tags: [kkpenco, firebase, functions]
aliases: [functions/index.js, Functions]
---
# Cloud Functions

`flutter_app/functions/index.js` (~700 líneas). **Node 22**, `firebase-functions` 7.2.5 (solo APIs **v2**) y `firebase-admin` 12. Se despliegan en **us-central1** (la región por defecto) y requieren el plan **Blaze** (activo).

> [!warning] Falta `checkWhitelist`
> El 2026-12-16 se desplegaron todas las de la tabla salvo `checkWhitelist`, que espera a que el proyecto pase a Identity Platform: ver [[Comandos, build y despliegue#Despliegue pendiente de las fases 1-7 (en este orden)]].

## Funciones

| Función | Disparador | Qué hace |
|---|---|---|
| `onEventCreated` | `events/{eventId}` creado | Redondea a ~1 km las coordenadas si llegan exactas (APK anteriores a la Fase 4). Si la KK es de ahora (±1 h), envía **"💩 ¡Nueva KK!"** («`username` acaba de registrar una KK») a todo el grupo menos al autor. Preferencia `events` |
| `onDuelCreated` | `duels/{duelId}` creado | Push **"⚔️ ¡Te han retado!"** al desafiado. Preferencia `duels` |
| `onDuelUpdated` | `duels/{duelId}` actualizado | Si el `status` cambia: `active` envía "⚔️ ¡Duelo aceptado!" y `finished` envía "🏁 Duelo finalizado" con el resultado, a los dos participantes |
| `onChatCreated` | `chat/{msgId}` creado | Redondea las coordenadas de una KK compartida si llegan exactas. Push con el nombre del autor y el texto (máximo 80 caracteres, o "📷 Foto"). No avisa de los mensajes del sistema. Preferencia `chat` (**desactivada por defecto**) |
| `deleteMyAccount` | callable | Borra la cuenta completa en el servidor (ver abajo) |
| `deleteUserAccount` | callable, solo admin | Lo mismo con la cuenta de otra persona, por su correo. Para quien lo pide sin tener la app (**sin desplegar**) |
| `restoreBackup` | callable (300 s, 512 MiB) | Sustituye el historial del usuario por el de una copia (BUG-2, Fase 3; ver abajo) |
| `closeExpiredDuels` | programada, cada día a las 04:00 | Cierra los duelos vencidos y borra los pendientes de más de 7 días (Fase 3; ver abajo) |
| `migratePrivacy` | callable, solo admin (540 s) | Mueve el email y el `fcmToken` antiguos a `private/data` y redondea las coordenadas de eventos y KKs compartidas (Fase 4; ver abajo) |
| `checkWhitelist` | `beforeUserCreated` (*blocking*) | Rechaza el registro si el email no está en `authorized_emails` (SEG-1, Fase 4). Ver [[Panel de administración y whitelist]] |

Las callables no exigen App Check (no usan `enforceAppCheck`). App Check se controla desde la consola, por servicio.

## `notifyUsers()` (auxiliar)
1. Quita duplicados y excluye uids.
2. `db.getAll()` de los docs de usuario **y de sus `private/data`**, y filtra por la preferencia (`notifPrefs[key]` o el valor por defecto). También descarta a quien tenga bloqueado (`private/data.blockedUsers`) a quien provoca el aviso (desplegado el 2026-12-23).
3. Junta los tokens de cada usuario: la lista `fcmTokens` de `private/data` (un token por dispositivo) y, mientras dure la migración, el `fcmToken` antiguo del doc público, que aún escriben los APK anteriores a la Fase 4.
4. `messaging.sendEachForMulticast` con `notification` + `data` (strings) y prioridad Android `high`.
5. **Limpia los tokens caducados** (`registration-token-not-registered` / `invalid-registration-token`) de los dos sitios.

Los valores por defecto `{events: true, duels: true, chat: false}` son **idénticos** a los de la app (`defaultNotificationPrefs` en `profile_repository.dart`). Si cambias uno, cambia el otro.

`allOtherUserUids()` lee **toda** la colección `users`. Es barato porque el grupo es pequeño.

## `deleteMyAccount` y `deleteUserAccount`
Las dos usan `deleteAccount(uid)`. `deleteUserAccount` recibe `{ email }`, exige el rol de admin (`requireAdmin`) y rechaza un correo sin cuenta y la cuenta propia.

Borra también las denuncias (`reports`) que la cuenta envió o recibió (desplegado el 2026-12-23).

Tiene que ir en el servidor (Admin SDK, sin reglas) porque las reglas no dejan al dueño borrar su doc de `users` ni sus KKs de más de 5 minutos. El cliente reautentica antes de llamarla.
1. Exige `request.auth` (si no, lanza `unauthenticated`).
2. Junta las referencias de:
   - sus `events`, `users/{uid}/monthly_stats/*` y `users/{uid}/private/*`;
   - sus mensajes de `chat` y los del sistema que firmó (`senderUid`, por ejemplo logros compartidos);
   - los `duels` en los que participa;
   - su doc de `typing` y su doc de `users`;
   - su correo en `authorized_emails`: para volver a registrarse habrá que invitarle (sin desplegar).
3. Las borra en lotes de 500, sin repetir ninguna.
4. Storage: borra los prefijos `avatars/{uid}` y `chat_images/{uid}/`. Si falla, no bloquea el resto.
5. **Al final**, `admin.auth().deleteUser(uid)`. Si algo falla a medias, la cuenta sigue existiendo y se puede reintentar.

Lo que no borra: sus reacciones en mensajes de otros.

## `restoreBackup`
Desde el cliente era imposible: las reglas solo dejan borrar eventos de menos de 5 minutos.
- Acepta como mucho **5000** registros. Valida y acota cada campo: fecha entre el año 2000 y ahora, dificultad 1-5, peso 0-5000, duración ≤ 24 h, notas ≤ 500, coordenadas válidas y redondeadas a ~1 km. Descarta los registros inválidos.
- Orden seguro: escribe primero los nuevos (con IDs nuevos) y después borra los antiguos. Si falla a medias puede haber duplicados, pero nunca se pierde el historial, y reintentar lo deja bien.
- Fija `poopCount` y `lastPoop` en el doc del usuario. El resto (`achStats`, rachas, `monthly_stats`) lo recalcula la app con lo que la función devuelve. Ver [[DatabaseService]].

## `closeExpiredDuels`
- Duelos `active` con `endDate` pasada: en una transacción los pasa a `finished` y suma 1 a `duelsCompleted` de los dos. Después publica el resultado en el chat como mensaje del sistema y da el logro `duelist` al ganador, si no hay empate.
- Duelos `pending` de más de **7 días**: los borra, salvo que hayan cambiado mientras tanto.

## `migratePrivacy`
El admin la lanza una vez, después de desplegar, desde el [[Panel de administración y whitelist]] («Migrar datos privados (una vez)»). Es idempotente: si hubo fallos, se repite. Es temporal: se puede retirar cuando todos usen un APK de la Fase 4.
- Mueve el `email` y el `fcmToken` del doc público a `private/data` (si la app ya guardó el email en privado, manda ese) y los borra del doc público.
- Redondea a ~1 km las coordenadas de todos los eventos y de las KKs compartidas en el chat.
- Devuelve cuántos usuarios, eventos y mensajes migró, y cuántos fallaron.

## Despliegue
```bash
cd flutter_app/functions && npm ci
cd .. && firebase deploy --only functions
firebase functions:list   # verificar
```
`checkWhitelist` es una *blocking function*: antes de desplegarla hay que pasar el proyecto a **Identity Platform** (consola → Authentication → Settings).

Los tests de las funciones están en `rules_tests/functions.test.js` y se ejecutan contra los emuladores. Ver [[Tests]].

> [!todo] Pendiente
> **Alerta de presupuesto** (~5 €) en Google Cloud para las Functions. Está pendiente desde el plan v1. Ver [[Plan de mejoras v2 (pendiente)]].

Relacionado: [[Notificaciones push]].
