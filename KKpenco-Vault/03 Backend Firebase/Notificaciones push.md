---
tags: [kkpenco, firebase, push]
aliases: [FCM, Push, PushNotificationService]
---
# Notificaciones push

## Piezas
| Pieza | Fichero | Papel |
|---|---|---|
| `PushNotificationService` (singleton) | `lib/services/push_notification_service.dart` | Permisos, token FCM y notificación local en primer plano |
| `firebaseMessagingBackgroundHandler` | mismo fichero, `@pragma('vm:entry-point')` | Inicializa Firebase en el isolate de background. El SO muestra las notificaciones solo |
| Preferencias | `NotificationSettingsScreen` + `DatabaseService.get/updateNotificationPrefs` (en `ProfileRepository`) | Interruptores de `events`, `duels` y `chat`, guardados en `users/{uid}.notifPrefs` |
| Tokens | `DatabaseService.saveFcmToken` / `clearFcmToken` (en `ProfileRepository`) | Lista `fcmTokens` en `users/{uid}/private/data`, un token por dispositivo |
| Envío | [[Cloud Functions]] | Triggers de Firestore → FCM |

## Flujo
```mermaid
sequenceDiagram
  participant App
  participant FCM
  participant FS as Firestore users/{uid}/private/data
  participant CF as Cloud Function
  App->>FCM: requestPermission + getToken
  App->>FS: fcmTokens arrayUnion(token)
  App->>FCM: onTokenRefresh → quitar el viejo y añadir el nuevo
  Note over CF: otro usuario crea una KK, un duelo o un mensaje
  CF->>FS: leer fcmTokens (+ notifPrefs de users/{uid})
  CF->>FCM: sendEachForMulticast
  FCM-->>App: en segundo plano la pinta el SO; en primer plano, flutter_local_notifications
```

- **Al iniciar sesión** (`MainNavigationScreen.initState`): `init()` + `registerDeviceForUser(uid)`. Cancela la suscripción anterior a `onTokenRefresh`: sin eso, al cambiar de cuenta el token se escribía en los **dos** docs.
- **Al cerrar sesión o borrar la cuenta**: `unregisterDeviceForUser(uid)` quita **solo el token de este dispositivo** de `fcmTokens` (`arrayRemove`, con `update` para no recrear el doc de una cuenta recién borrada), deja de pintar los push en primer plano y hace `deleteToken()`. Así el móvil deja de recibir los avisos (y el contenido del chat) de la cuenta anterior (fix v2 2.4), y los demás móviles del usuario siguen recibiéndolos. Si el borrado de la cuenta falla, el perfil vuelve a registrar el dispositivo.
- **Canales Android**: `kkpenco_channel_id` ("KKpenco Notifications") para los push en primer plano, y `kkpenco_quick` ("Registros Rápidos") para las notificaciones de los [[Widgets de escritorio]].

## Preferencias por defecto
| Clave | Defecto | Qué avisa |
|---|---|---|
| `events` | ✅ | Alguien registró una KK |
| `duels` | ✅ | Te retan, aceptan o termina un duelo |
| `chat` | ❌ (opt-in) | Mensajes nuevos en el COS |

> [!success] Varios dispositivos por usuario (Fase 4, `fe0ea4f`)
> Antes `users.fcmToken` guardaba **un solo token** y solo recibía avisos el último móvil registrado (BUG-12). Ahora es una lista en `private/data`, que solo lee su dueño. Mientras dure la migración, las [[Cloud Functions]] siguen leyendo también el `fcmToken` antiguo, que escriben los APK anteriores a la Fase 4; `migratePrivacy` lo mueve a la lista. Las Functions están desplegadas desde el 2026-12-16; falta repartir el APK nuevo y lanzar la migración desde el panel de administración.

> [!warning] API obsoleta (deuda del PR 7.7)
> En `firebase_messaging` 17, `getToken`, `onTokenRefresh` y `deleteToken` están marcados como obsoletos (hay 5 `ignore` en el servicio). La API nueva (`register()`/`onRegistered`) devuelve el FID y no el token FCM, así que migrar obliga a cambiar también `functions/index.js` y probarlo en un móvil.
