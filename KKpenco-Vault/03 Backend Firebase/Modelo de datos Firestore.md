---
tags: [kkpenco, firebase, datos]
aliases: [Esquema Firestore, Colecciones]
---
# Modelo de datos Firestore

Proyecto Firebase: **`kkpenco-app-2026`**. Persistencia offline activada en el cliente (`Settings(persistenceEnabled: true)`).

```mermaid
erDiagram
  USERS ||--o{ MONTHLY_STATS : "subcolección"
  USERS ||--o| PRIVATE_DATA : "private/data"
  USERS ||--o{ EVENTS : "userId"
  USERS ||--o{ CHAT : "userId / senderUid"
  USERS ||--o| TYPING : "doc id = uid"
  USERS }o--o{ DUELS : "participants[]"
  USERS ||--o{ REPORTS : "reporterUid / reportedUid"
  AUTHORIZED_EMAILS }o--|| USERS : "email (sin enlace real)"
```

## `users/{uid}`
Perfil y **contadores agregados**. Es la fuente de verdad del ranking, las rachas, la economía y los logros.

| Campo | Tipo | Quién lo escribe | Nota |
|---|---|---|---|
| `username` | string | registro / editar perfil | Fuente de verdad del nombre (ver [[AuthService]]) |
| `role` | `'user'` \| `'admin'` | registro (siempre `user`) / consola | Las reglas impiden que el usuario se lo cambie |
| `createdAt` | timestamp | registro | `serverTimestamp()` |
| `photoURL` | string | editar perfil / Google | URL de Storage (`avatars/{uid}.jpg`) o de Google |
| `poopCount` | int | `addEvent` (+1), `deleteEvent` (−1), Function `restoreBackup` | Ordena el ranking. Las reglas solo dejan moverlo de uno en uno |
| `lastPoop` | timestamp | `addEvent`, `deleteEvent`, Function `restoreBackup` | Fecha de la última KK |
| `currentStreak`, `maxStreak` | int | `addEvent`, `deleteEvent` y restaurar una copia (los recalculan) | Ver [[Rachas]] |
| `kcoins` | int | `addKcoins`, recompensas del chat, compras (`increment`) | Las reglas limitan la subida a 5000 por escritura. Ver [[Kakadólares y tienda]] |
| `chatRewards` | map `{day, reaction, share, photo}` | recompensas del chat (transacción) | Cuántas recompensas lleva hoy de cada tipo, para el tope diario (Fase 7.2). Ver [[DatabaseService]] |
| `achStats` | map | `addEvent`, `deleteEvent` (mapa completo) y restaurar una copia | Contadores agregados para los logros. Ver [[Logros]] |
| `achievements` | string[] | `arrayUnion`; `deleteEvent` quita con `arrayRemove` los que dejan de cumplirse | IDs de los logros desbloqueados |
| `equippedTitle` | string? | logros | `rewardTitle` equipado; da un bonus en Juanito |
| `equippedSkin`, `unlockedSkins` | string, string[] | tienda | Emojis |
| `activePowerups` | map<string,bool> | tienda / al empezar partida | `shield`, `spring`, `magnet`, `life`, `passive_magnet`, `passive_insurance` |
| `photoCount`, `reactionsCount`, `nudgeCount`, `duelsCompleted` | int | chat / duelos | Contadores de logros sociales. `duelsCompleted` lo sube también la Function `closeExpiredDuels` |
| `notifPrefs` | map `{events, duels, chat}` | ajustes de notificaciones | Por defecto `{true, true, false}` |

> [!note] Campos antiguos del doc público (`email`, `fcmToken`)
> Hasta la Fase 4 el email y el token FCM estaban aquí, a la vista de todo el grupo. Ahora viven en `private/data`. La app los saca del doc público al arrancar (`syncEmailWithFirestore`) y la Function `migratePrivacy` lo hace para todos. Los APK anteriores a la Fase 4 aún pueden escribir `fcmToken`. Ver [[Cloud Functions]].

### `users/{uid}/private/data`
Lo que solo lee su dueño (SEG-4, Fase 4). Las [[Cloud Functions]] lo leen con el Admin SDK.

| Campo | Tipo | Quién lo escribe | Nota |
|---|---|---|---|
| `email` | string | registro / `syncEmailWithFirestore` | Copia del email de Auth, en minúsculas. La fuente de verdad es Auth |
| `fcmTokens` | string[] | `saveFcmToken` / `clearFcmToken` | Un token por dispositivo. Ver [[Notificaciones push]] |
| `blockedUsers` | map `{uid: nombre}` | `blockUser` / `unblockUser` | Usuarios bloqueados. Lo leen la app y `notifyUsers` |
| `termsVersion`, `termsAcceptedAt` | int, timestamp | `acceptTerms` | Versión aceptada de los términos. Ver [[Arranque y navegación]] |

### `users/{uid}/monthly_stats/{YYYY-MM}`
`{ count: int, estimatedWeight: double, month: "YYYY-MM" }`. Se actualiza con `FieldValue.increment` en el batch de cada KK, se descuenta al borrarla y se recalcula al restaurar una copia. Alimenta la evolución mensual del [[Panel de estadísticas]] (Fase 7).

## `events/{id}`: las KKs
| Campo | Tipo | Nota |
|---|---|---|
| `userId` | string | Dueño (lo validan las reglas) |
| `username` | string? | Nombre en el momento del registro (sale de `displayName` de Auth) |
| `timestamp` | timestamp | Lo pone el cliente. Las Functions no avisan de las KKs de más de 1 h |
| `duration` | int? | Segundos |
| `consistency` | string | **`displayName`** del enum: `Normal`, `Jurásica`, `Espurruteo`, `Cabra` |
| `color` | string | `Marrón`, `Amarillo`, `Verde`, `Negro`, `Rojo`, `Arcilla/Blanco` |
| `location` | string | `Casa`, `Trabajo`, `Baño Público`, `Naturaleza`, `Visita` |
| `difficulty` | int 1-5 | Lo validan las reglas |
| `estimatedWeight` | double | Gramos. Ver [[KKEvent y fórmula de peso]] |
| `notes` | string? | La app corta a 300 caracteres; las reglas, a 1000 |
| `latitude`, `longitude` | double? | GPS redondeado a 2 decimales (~1 km) en la app (`KKEvent.roundCoordinate`) y en las Functions (SEG-4, Fase 4) |

## `chat/{id}`
| Campo | Nota |
|---|---|
| `userId` | uid del emisor, o `'system'` en los mensajes automáticos |
| `senderUid` | uid real cuando `userId == 'system'` (lo exigen las reglas) |
| `username`, `content`, `timestamp` | `content` ≤ 500 en la app y ≤ 2000 en las reglas |
| `type` | `text`, `share_poop`, `image`, `system` |
| `reactions` | `{ "😂": [uid, …] }`, solo con los 6 emojis fijos (ver [[Reglas de seguridad]]) |
| `metadata` | `imagePath` (URL de Storage) o los datos de la KK compartida (coordenadas redondeadas) |

## `typing/{uid}`
`{ username, timestamp }`. Se crea al escribir y se borra al parar. Los lectores ignoran los docs de más de 8 s. Ver [[Chat COS]].

## `duels/{id}`
`challengerId/Name`, `challengedId/Name`, `participants: [uid, uid]`, `status: pending|active|finished`, `startDate`, `endDate` (+7 días), `challengerCount`, `challengedCount`, `finishedAt`. La Function diaria `closeExpiredDuels` cierra los vencidos y borra los `pending` de más de 7 días. Ver [[Ranking, duelos y empujones]].

## `reports/{id}`: denuncias
`{ reporterUid, reportedUid, reportedName, reason, messageId?, content?, imageUrl?, timestamp }`. El ID es `{reporterUid}_{messageId}` o, si se denuncia a un usuario, `{reporterUid}_user_{reportedUid}`: repetir una denuncia la sustituye. Guarda una copia del mensaje por si el autor lo borra. Modelo: `ContentReport`. Ver [[Panel de administración y whitelist]].

## `authorized_emails/{email}`
`{ role, registered, addedAt }`. Es la lista blanca: la Function `checkWhitelist` la consulta antes de crear cada cuenta y marca `registered: true` (SEG-1, Fase 4). Ver [[Panel de administración y whitelist]].

## Storage
| Ruta | Contenido | Límite |
|---|---|---|
| `avatars/{uid}.jpg` | Avatar de perfil | 5 MB, `image/*` |
| `chat_images/{uid}/{millis}.jpg` | Fotos del chat | 10 MB, `image/*` |

## Índices compuestos (versión commiteada)
| Colección | Campos | Para |
|---|---|---|
| `events` | `userId ASC`, `timestamp DESC` | Historial paginado, `getUserEvents`, rachas |
| `duels` | `status ASC`, `participants CONTAINS` | Duelos activos del usuario: puntuar una KK nueva (`scoreNewEvent`) y retirar el punto al borrarla (`revertEventPoint`) |

> [!note] Formatos de mes distintos
> `monthly_stats` usa `YYYY-MM` (con cero), y `achStats.monthCounts` usa `YYYY-M` (sin cero). No es un error, pero conviene tenerlo en cuenta al cruzar datos.
