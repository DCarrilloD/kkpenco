---
tags: [kkpenco, firebase, datos]
aliases: [Esquema Firestore, Colecciones]
---
# Modelo de datos Firestore

Proyecto Firebase: **`kkpenco-app-2026`**. Persistencia offline activada en el cliente (`Settings(persistenceEnabled: true)`).

```mermaid
erDiagram
  USERS ||--o{ MONTHLY_STATS : "subcolección"
  USERS ||--o{ EVENTS : "userId"
  USERS ||--o{ CHAT : "userId / senderUid"
  USERS ||--o| TYPING : "doc id = uid"
  USERS }o--o{ DUELS : "participants[]"
  AUTHORIZED_EMAILS }o--|| USERS : "email (sin enlace real)"
```

## `users/{uid}`
Perfil y **contadores agregados**. Es la fuente de verdad del ranking, las rachas, la economía y los logros.

| Campo | Tipo | Quién lo escribe | Nota |
|---|---|---|---|
| `username` | string | registro / editar perfil | Fuente de verdad del nombre (ver [[AuthService]]) |
| `email` | string | registro / `syncEmailWithFirestore` | Copia del email de Auth, en minúsculas |
| `role` | `'user'` \| `'admin'` | registro (siempre `user`) / consola | Las reglas impiden que el usuario se lo cambie |
| `createdAt` | timestamp | registro | `serverTimestamp()` |
| `photoURL` | string | editar perfil / Google | URL de Storage (`avatars/{uid}.jpg`) o de Google |
| `poopCount` | int | `addEvent` (+1), `deleteEvent` (−1), importar | Ordena el ranking |
| `lastPoop` | timestamp | `addEvent`, importar | Fecha de la última KK |
| `currentStreak`, `maxStreak` | int | `addEvent`, `_updateUserStreaks` | Ver [[Rachas]] |
| `kcoins` | int | `addKcoins`, compras (`increment`) | Ver [[Kakadólares y tienda]] |
| `achStats` | map | `addEvent` (mapa completo), importar | Contadores agregados para los logros. Ver [[Logros]] |
| `achievements` | string[] | `arrayUnion` | IDs de los logros desbloqueados |
| `equippedTitle` | string? | logros | `rewardTitle` equipado; da un bonus en Juanito |
| `equippedSkin`, `unlockedSkins` | string, string[] | tienda | Emojis |
| `activePowerups` | map<string,bool> | tienda / al empezar partida | `shield`, `spring`, `magnet`, `life`, `passive_magnet`, `passive_insurance` |
| `photoCount`, `reactionsCount`, `nudgeCount`, `duelsCompleted` | int | chat / duelos | Contadores de logros sociales |
| `fcmToken` | string? | `PushNotificationService` | **Un solo token** por usuario |
| `notifPrefs` | map `{events, duels, chat}` | ajustes de notificaciones | Por defecto `{true, true, false}` |

### `users/{uid}/monthly_stats/{YYYY-MM}`
`{ count: int, estimatedWeight: double, month: "YYYY-MM" }`. Se actualiza con `FieldValue.increment` en el batch de cada KK y se recalcula al importar un backup.

## `events/{id}`: las KKs
| Campo | Tipo | Nota |
|---|---|---|
| `userId` | string | Dueño (lo validan las reglas) |
| `username` | string? | Nombre en el momento del registro (sale de `displayName` de Auth) |
| `timestamp` | timestamp | Lo pone el cliente |
| `duration` | int? | Segundos |
| `consistency` | string | **`displayName`** del enum: `Normal`, `Jurásica`, `Espurruteo`, `Cabra` |
| `color` | string | `Marrón`, `Amarillo`, `Verde`, `Negro`, `Rojo`, `Arcilla/Blanco` |
| `location` | string | `Casa`, `Trabajo`, `Baño Público`, `Naturaleza`, `Visita` |
| `difficulty` | int 1-5 | Lo validan las reglas |
| `estimatedWeight` | double | Gramos. Ver [[KKEvent y fórmula de peso]] |
| `notes` | string? | |
| `latitude`, `longitude` | double? | GPS |

## `chat/{id}`
| Campo | Nota |
|---|---|
| `userId` | uid del emisor, o `'system'` en los mensajes automáticos |
| `senderUid` | uid real cuando `userId == 'system'` (lo exigen las reglas) |
| `username`, `content`, `timestamp` | |
| `type` | `text`, `share_poop`, `image`, `system` (`game_challenge` está declarado pero no se usa) |
| `reactions` | `{ "😂": [uid, …] }` |
| `metadata` | `imagePath` (URL de Storage), datos de la KK compartida, etc. |

## `typing/{uid}`
`{ username, timestamp }`. Se crea al escribir y se borra al parar. Los lectores ignoran los docs de más de 8 s. Ver [[Chat COS]].

## `duels/{id}`
`challengerId/Name`, `challengedId/Name`, `participants: [uid, uid]`, `status: pending|active|finished`, `startDate`, `endDate` (+7 días), `challengerCount`, `challengedCount`, `finishedAt`. Ver [[Ranking, duelos y empujones]].

## `authorized_emails/{email}`
`{ role, registered, addedAt }`. Es la lista blanca, y hoy **nadie la consulta** al registrarse. Ver [[Panel de administración y whitelist]].

## Storage
| Ruta | Contenido | Límite |
|---|---|---|
| `avatars/{uid}.jpg` | Avatar de perfil | 5 MB, `image/*` |
| `chat_images/{uid}/{millis}.jpg` | Fotos del chat | 10 MB, `image/*` |

## Índices compuestos (versión commiteada)
| Colección | Campos | Para |
|---|---|---|
| `events` | `userId ASC`, `timestamp DESC` | Historial paginado, `getUserEvents`, rachas |
| `duels` | `status ASC`, `participants CONTAINS` | `_updateActiveDuelsCount` |

> [!note] Formatos de mes distintos
> `monthly_stats` usa `YYYY-MM` (con cero), y `achStats.monthCounts` usa `YYYY-M` (sin cero). No es un error, pero conviene tenerlo en cuenta al cruzar datos.
