---
tags: [kkpenco, arquitectura, mock]
aliases: [Mock, useMockData, Modo simulación]
---
# Modo simulación (mock)

> [!important] La regla de oro
> **Cada método de [[AuthService]] y de [[DatabaseService]] tiene una rama mock.** Si añades o cambias un método de datos, implementa **las dos ramas** (Firestore y mock). Si no, se rompen el desarrollo en Windows y los [[Tests]].

## El interruptor
```dart
// lib/services/auth_service.dart
bool useMockData = false;
```
Se activa (`true`) en tres casos:
1. **Windows**: `main.dart` lo activa enseguida porque no hay `firebase_options` para Windows, a propósito.
2. **Falla `Firebase.initializeApp`**: cualquier plataforma sin configuración válida.
3. **Tests**: todos ponen `useMockData = true` en `setUp`.

## Qué simula

| Pieza | Implementación mock |
|---|---|
| Login | Vale cualquier email y contraseña. `uid = 'mock_uid'` si el email contiene `admin`; si no, `<prefijo-del-email>_uid` |
| Rol admin | Si el email contiene `admin` o `uid == 'mock_uid'` |
| Registro | **Lanza una excepción**: en mock solo se entra como "invitado" con `signIn` |
| Google Sign-In | El botón no se muestra; si se llama, lanza una excepción |
| Eventos, chat y ranking | Listas `static` (`_mockEvents`, `_mockChatMessages`, `_mockRankings` con David, Carlos, Elena y Sonia) + `StreamController.broadcast()` |
| Persistencia | `SharedPreferences` con las claves `mock_events`, `mock_chat` y `mock_rankings` (JSON parseado en un isolate con `compute`) |
| Duelos, typing y whitelist | Listas y mapas `static` con su stream |
| Kakadólares y tienda | `SharedPreferences`: `zen_kcoins_<uid>` (empieza en **50**), `zen_unlocked_skins_<uid>`, `zen_powerup_*`, `zen_passive_*` |
| Logros | `unlocked_achievements_<uid>`. La evaluación usa `_checkAndUnlockAchievements`, la lógica antigua de evento a evento, en lugar del `AchievementStats` del batch real |
| Contadores sociales | `photo_count_<uid>`, `reaction_count_<uid>`, `nudge_count_<uid>`, `duels_completed_<uid>` |
| Borrado de cuenta | `deleteAllUserData` (**solo** mock; en producción lanza `UnsupportedError`) |

## Qué se desactiva en mock
- Push (`PushNotificationService` no hace nada) y el *background handler* de FCM.
- Widgets de escritorio (`WidgetDataService._enabled` es `false`).
- El banner de "sin conexión" (`ConnectivityService` no emite nada).
- La biometría real: `BiometricSimulationDialog` la sustituye.
- La geolocalización fresca al guardar.

## Checklist al añadir un método de datos
- [ ] Rama `if (useMockData) { … }` con el mismo contrato (mismo filtrado y orden que la query real)
- [ ] Si hay un stream, emitir en el `StreamController` mock correspondiente
- [ ] Persistir con `_saveMockData()` si debe sobrevivir a reinicios
- [ ] Rama Firestore, y revisar las [[Reglas de seguridad]] (¿las reglas permiten esa escritura?)
- [ ] Test en modo mock (ver [[Tests]])

> [!note] Divergencias conocidas
> El plan v2 (3.5) ya alineó `getEvents`, `getEventsPaged` y `getChatMessages` mock con las queries reales. La evaluación de logros sigue siendo distinta entre las dos ramas (ver arriba).
