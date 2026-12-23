---
tags: [kkpenco, firebase, datos]
aliases: [database_service.dart, Servicio de datos, Repositorios]
---
# DatabaseService

`lib/services/database_service.dart` (~340 líneas) es la **fachada** de la capa de datos. Desde la Fase 7 (ARQ-1) cada dominio vive en su repositorio de `lib/repositories/`. Antes era un servicio único de ~2500 líneas.

Cada dominio tiene tres archivos:
- `X_repository.dart`: la interfaz (clase abstracta) y las funciones puras compartidas por las dos implementaciones (topes, cálculos, mensajes);
- `firestore_X_repository.dart`: la implementación real;
- `mock_X_repository.dart`: la simulada (ver [[Modo simulación (mock)]]).

La fachada guarda una instancia estática de cada implementación y elige **en cada llamada**: `useMockData ? _mockX : _firestoreX`. Es así porque los tests cambian `useMockData` en caliente. Las dependencias entre repositorios entran por el constructor: por ejemplo, el chat recibe la economía de su mismo modo, y los duelos reciben la economía y el chat. Las pantallas siguen llamando a `DatabaseService()` sin saber nada de los repositorios.

El constructor activa la persistencia offline de Firestore (una sola vez) y, en mock, carga los eventos y el chat simulados de `SharedPreferences`.

## Mapa de métodos

| Repositorio | Métodos |
|---|---|
| **`EventRepository`** | `addEvent`, `deleteEvent`, `getAllEvents({limit})`, `getUserEvents`, `getEventsPaged`, `getMonthlyStats`, `getRanking()` (stream de `users` por `poopCount` desc, límite 100), `getUserStreaks`, `importBackupEvents`, `backfillMissingDisplayNames` |
| **`EconomyRepository`** | `getUserZenProfile`, `addKcoins`, `grantChatReward` (tope diario), `buySkin`, `buyPowerup`, `consumePowerup`, `equipSkin`, `unlockAchievement` |
| **`ChatRepository`** | `getChatMessages({limit: 50})`, `sendChatMessage`, `deleteChatMessage`, `reactToMessage`, `setTypingStatus`, `getTypingUsers` |
| **`DuelRepository`** | `getActiveDuels`, `sendDuelChallenge`, `acceptDuelChallenge`, `sendNudge`, `scoreNewEvent`, `revertEventPoint` |
| **`AdminRepository`** | `isAdminUser`, `getAuthorizedEmails`, `authorizeEmail`, `revokeEmail`, `migratePrivacy`, `deleteUserAccount` |
| **`ProfileRepository`** | `getUserData`, `updateUserTitle`, `saveFcmToken`, `clearFcmToken`, `getNotificationPrefs`, `updateNotificationPrefs`, `hasAcceptedTerms`, `acceptTerms` |
| **`ModerationRepository`** | `getBlockedUsers`, `blockUser`, `unblockUser`, `sendReport`, `getReports`, `dismissReport` |
| **Solo en la fachada** | `getRecentGroupEvents` (caché), `invalidateGroupEventsCache`, `deleteAllUserData` (solo mock), `defaultNotifPrefs` |

En la fachada, `buyPowerup` se llama `buyPowerupTransaction`, y `unlockAchievement` recibe además un `username` que no se usa.

## Caché de eventos del grupo
El mapa de calor y el panel de estadísticas comparten `getRecentGroupEvents()`, que devuelve los 2000 eventos más recientes y los guarda en memoria **10 minutos** (REN-3). Registrar, borrar o restaurar KKs propias la invalida al terminar, y cerrar sesión la vacía. Las KKs de los demás aparecen al caducar la caché o con el botón de refrescar.

## addEvent
El corazón de la app. Con Firebase real:
1. Genera el **ID antes del batch** (`_eventsRef.doc()`) para devolver el evento con su ID real: la UI lo necesita para el botón de borrar de los primeros 5 minutos.
2. Redondea las coordenadas a ~1 km antes de guardarlas (SEG-4); los logros se calculan con lo guardado.
3. Lee `users/{uid}` para obtener el `lastPoop` **previo**, las rachas, `achStats`, `achievements`, `duelsCompleted` y `kcoins`.
4. Calcula:
   - la racha nueva con `KKEvent.calculateIncrementalStreak` (ver [[Rachas]]);
   - los K$ con `KKEvent.kcoinsReward`: 15 de base, +10 con GPS, +5 si la dificultad es ≥ 4 y +5 si las notas tienen más de 20 caracteres;
   - `AchievementStats.fold(event)` y `evaluateUnlockedAchievements(...)` (ver [[Logros]]).
5. Un **batch** con:
   - `events/{id}` ← el evento;
   - `users/{uid}` ← `poopCount +1`, `lastPoop`, las rachas, `kcoins +N`, `achStats` (mapa completo) y `achievements arrayUnion`;
   - `users/{uid}/monthly_stats/{YYYY-MM}` ← `count +1`, `estimatedWeight +peso` (merge).
6. Suma el punto de duelo con `DuelRepository.scoreNewEvent`.
   - `waitForServerAck == false` (la app): hace el `commit` sin esperar (optimista) y suma el punto en segundo plano.
   - `waitForServerAck == true` (el widget): espera el commit antes de seguir.
7. Devuelve el `KKEvent` persistido.

> [!note] Condición de carrera aceptada
> `achStats` se sobrescribe entero, así que dos `addEvent` simultáneos del mismo usuario podrían perder un *fold*. `poopCount` y `kcoins` usan `increment` y no tienen ese problema. Para un grupo de amigos, el riesgo se considera aceptable.

## deleteEvent
- Comprueba con `ensureCanDeleteEvent` que eres el dueño y que no han pasado **5 minutos**, salvo que seas admin. Las reglas vuelven a comprobarlo.
- Lee tu historial y recalcula sin esa KK todo lo que `addEvent` sumó (BUG-4, Fase 3).
- En una **transacción**, si el evento sigue existiendo:
  - lo borra;
  - resta `poopCount` y los K$ que dio (sin bajar de 0);
  - reescribe `achStats`, `lastPoop`, `currentStreak` y `maxStreak`;
  - retira los logros que ya no se cumplen;
  - resta el evento de `monthly_stats`.

  Si el evento ya no existe (doble toque u otro dispositivo), no revierte nada dos veces: lanza un error que ve el usuario y no toca el duelo.
- Al final quita el punto de duelo con `DuelRepository.revertEventPoint`.

## Otros detalles
- **`sendChatMessage`**: si `userId == 'system'`, añade `senderUid` (las reglas exigen `senderUid == request.auth.uid`). Si es una imagen con una ruta local, la sube a `chat_images/{uid}/…` y sustituye la ruta por la URL. Compartir una KK da K$ y el logro `socializer`; una foto da K$, suma `photoCount` y a las 5 desbloquea `toilet_photo`.
- **Tope diario de K$ del chat** (`grantChatReward`, PR 7.2):
  - reacción: +2, hasta 10 al día;
  - KK compartida: +10, hasta 3 al día;
  - foto: +15, hasta 3 al día.

  El contador vive en `users.chatRewards` (`{day, reaction, share, photo}`) y se actualiza en la misma transacción que los K$. Pasado el tope se usa el chat sin cobrar. El tope lo aplica el cliente, no las reglas.
- **`reactToMessage`**: una transacción que alterna el uid en `reactions[emoji]` y suma `reactionsCount`. A las 10 reacciones, logro `critic`.
- **`getTypingUsers`**: combina el snapshot con un `Timer.periodic(3 s)` para que un doc huérfano (alguien cerró la app escribiendo) desaparezca solo.
- **`addKcoins`**: `increment` y, solo con importes positivos, comprueba el umbral de 500 para `caca_capitalist`. Hay una caché de sesión (`_capitalistDone`) para no releer el saldo en cada moneda de los minijuegos.
- **`importBackupEvents`**: la Cloud Function **`restoreBackup`** sustituye tus eventos por los de la copia, validando y acotando cada campo; lo hace en el servidor porque las reglas no dejan al cliente borrar eventos de más de 5 minutos. Con lo que la función guardó de verdad, el cliente recalcula `monthly_stats` y reconstruye `poopCount`, `lastPoop`, `achStats` y las rachas. Ver [[Cloud Functions]].
- **Borrado de cuenta**: en producción lo hace la Cloud Function `deleteMyAccount`. `deleteAllUserData` solo existe para el modo simulación.
- **Duelos**: ver [[Ranking, duelos y empujones]].
