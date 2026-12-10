---
tags: [kkpenco, firebase, datos]
aliases: [database_service.dart, Servicio de datos]
---
# DatabaseService

`lib/services/database_service.dart`: **2496 líneas**, el servicio de datos único. Cada método tiene una rama Firestore y una rama mock (ver [[Modo simulación (mock)]]). El constructor activa la persistencia offline y, en mock, carga los datos simulados de `SharedPreferences` una sola vez.

## Mapa de métodos

| Área | Métodos |
|---|---|
| **Eventos** | `addEvent`, `deleteEvent`, `getEvents` (stream), `getAllEvents({limit})`, `getUserEvents`, `getEventsPaged` |
| **Ranking** | `getRanking()`: stream de `users` ordenado por `poopCount` desc, límite 100 |
| **Chat** | `getChatMessages({limit: 50})`, `sendChatMessage`, `deleteChatMessage`, `updateChallengeAttempts` (*sin uso*) |
| **Reacciones** | `reactToMessage` (transacción) |
| **Presencia** | `setTypingStatus`, `getTypingUsers` (snapshots + un tick cada 3 s) |
| **Rachas** | `_updateUserStreaks`, `getUserStreaks` |
| **Usuario** | `getUserData`, `isAdminUser`, `updateUserTitle`, `getSharedPreferences` |
| **Push** | `saveFcmToken`, `clearFcmToken`, `getNotificationPrefs`, `updateNotificationPrefs`, `defaultNotifPrefs` |
| **Zen / economía** | `getUserZenProfile`, `addKcoins`, `buySkin` (transacción), `buyPowerupTransaction`, `consumePowerup`, `equipSkin` |
| **Logros** | `unlockAchievement`, `shareAchievementToChat`, stream estático `onAchievementUnlocked`, `_checkAndUnlockAchievements` (solo mock) |
| **Duelos** | `getActiveDuels`, `sendDuelChallenge`, `acceptDuelChallenge`, `sendNudge`, `_updateActiveDuelsCount` |
| **Cuenta** | `deleteAllUserData` (solo mock), `importBackupEvents`, `backfillMissingDisplayNames` |
| **Whitelist** | `getAuthorizedEmails`, `authorizeEmail`, `revokeEmail` |

## addEvent
El corazón de la app. Con Firebase real:
1. Genera el **ID antes del batch** (`_eventsRef.doc()`) para devolver el evento con su ID real. Sin esto, el botón de borrar de los primeros 5 minutos apuntaba a un doc que no existía (fix v2 1.2).
2. Lee `users/{uid}` para obtener el `lastPoop` **previo**, las rachas, `achStats`, `achievements`, `duelsCompleted` y `kcoins`.
3. Calcula:
   - la racha nueva con `KKEvent.calculateIncrementalStreak` (ver [[Rachas]]);
   - los kcoins: 15 de base, +10 con GPS, +5 si la dificultad es ≥ 4 y +5 si las notas tienen más de 20 caracteres;
   - `AchievementStats.fold(event)` y `evaluateUnlockedAchievements(...)` (ver [[Logros]]).
4. Un **batch** con:
   - `events/{id}` ← el evento;
   - `users/{uid}` ← `poopCount +1`, `lastPoop`, las rachas, `kcoins +N`, `achStats` (mapa completo) y `achievements arrayUnion`;
   - `monthly_stats/{YYYY-MM}` ← `count +1`, `estimatedWeight +peso` (merge).
5. `waitForServerAck == false` (la app): hace el `commit` sin esperar (optimista), emite los logros enseguida y lanza `_updateActiveDuelsCount` en segundo plano.
   `waitForServerAck == true` (el widget): espera el commit antes de seguir.
6. Devuelve el `KKEvent` persistido.

> [!note] Condición de carrera aceptada
> `achStats` se sobrescribe entero, así que dos `addEvent` simultáneos del mismo usuario podrían perder un *fold*. `poopCount` y `kcoins` usan `increment` y no tienen ese problema. Para un grupo de amigos, el riesgo se considera aceptable.

## deleteEvent
- En el cliente comprueba que eres el dueño (o admin) y que no han pasado **5 minutos**, salvo que seas admin. Las reglas vuelven a comprobarlo.
- Batch: borrar el evento, `poopCount −1` y `monthly_stats −1/−peso`. Después recalcula la racha con `_updateUserStreaks`, que lee como mucho `currentStreak + 2` eventos.
- ⚠️ **No revierte** `kcoins`, `achStats` ni los puntos de duelo. Ver [[Pendientes, riesgos y hallazgos]].

## Otros detalles
- **`sendChatMessage`**: si `userId == 'system'`, añade `senderUid`. Si es una imagen con una ruta local, la sube a `chat_images/{uid}/…` y sustituye la ruta por la URL. Recompensas: `share_poop` da +10 y el logro `socializer`; una imagen da +15, suma `photoCount` y a las 5 desbloquea `toilet_photo`.
- **`reactToMessage`**: una transacción que alterna el uid en `reactions[emoji]` y suma `reactionsCount`. Añadir una reacción da +2 kcoins; a las 10, logro `critic`.
- **`getTypingUsers`**: combina el snapshot con un `Timer.periodic(3 s)` para que un doc huérfano (alguien cerró la app escribiendo) desaparezca en ≤ 8 s.
- **`addKcoins`**: `increment` y, solo con importes positivos, comprueba el umbral de 500 para `caca_capitalist`. Hay una caché de sesión (`_capitalistDone`) para no releer el saldo en cada moneda de los minijuegos.
- **`importBackupEvents`**: borra tus eventos (en trozos de 500), inserta los del backup **siempre con IDs nuevos**, recalcula `monthly_stats` y reconstruye `poopCount`, `lastPoop`, `achStats` y `currentStreak`.
- **`_updateActiveDuelsCount`**: ver [[Ranking, duelos y empujones]].
