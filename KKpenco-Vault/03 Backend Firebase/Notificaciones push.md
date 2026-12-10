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
| Preferencias | `NotificationSettingsScreen` + `DatabaseService.get/updateNotificationPrefs` | Interruptores de `events`, `duels` y `chat` |
| Envío | [[Cloud Functions]] | Triggers de Firestore → FCM |

## Flujo
```mermaid
sequenceDiagram
  participant App
  participant FCM
  participant FS as Firestore users/{uid}
  participant CF as Cloud Function
  App->>FCM: requestPermission + getToken
  App->>FS: fcmToken = token (merge)
  App->>FCM: onTokenRefresh → guardar el token nuevo
  Note over CF: otro usuario crea una KK, un duelo o un mensaje
  CF->>FS: leer fcmToken + notifPrefs
  CF->>FCM: sendEachForMulticast
  FCM-->>App: en segundo plano la pinta el SO; en primer plano, flutter_local_notifications
```

- **Al iniciar sesión** (`MainNavigationScreen.initState`): `init()` + `registerDeviceForUser(uid)`. Cancela la suscripción anterior a `onTokenRefresh`: sin eso, al cambiar de cuenta el token se escribía en los **dos** docs.
- **Al cerrar sesión o borrar la cuenta**: `unregisterDeviceForUser(uid)` borra `fcmToken` (`FieldValue.delete()`) y hace `deleteToken()`. Así el móvil deja de recibir los avisos (y el contenido del chat) de la cuenta anterior (fix v2 2.4).
- **Canales Android**: `kkpenco_channel_id` ("KKpenco Notifications") para los push en primer plano, y `kkpenco_quick` ("Registros Rápidos") para las notificaciones de los [[Widgets de escritorio]].

## Preferencias por defecto
| Clave | Defecto | Qué avisa |
|---|---|---|
| `events` | ✅ | Alguien registró una KK |
| `duels` | ✅ | Te retan, aceptan o termina un duelo |
| `chat` | ❌ (opt-in) | Mensajes nuevos en el COS |

> [!note] Limitación
> `users.fcmToken` guarda **un solo token**: si un usuario usa dos móviles, solo recibe avisos el último que registró. Ver [[Pendientes, riesgos y hallazgos]].
