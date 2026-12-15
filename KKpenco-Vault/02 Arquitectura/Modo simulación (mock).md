---
tags: [kkpenco, arquitectura, mock]
aliases: [Mock, useMockData, Modo simulación]
---
# Modo simulación (mock)

> [!important] La regla de oro
> **Cada operación de datos tiene dos implementaciones: la de Firestore y la simulada.** En [[DatabaseService]] son dos repositorios por dominio (`firestore_X_repository.dart` y `mock_X_repository.dart`); en [[AuthService]], ramas `if (useMockData)`. Si añades o cambias una operación, implementa **las dos**. Si no, se rompen el desarrollo en Windows y los [[Tests]].

## El interruptor
```dart
// lib/services/auth_service.dart
bool useMockData = false;
```
Se activa (`true`) en tres casos:
1. **Windows**: `main.dart` lo activa enseguida porque no hay `firebase_options` para Windows, a propósito.
2. **Falla `Firebase.initializeApp` en debug**. En release **nunca** se cae a la simulación: la app muestra una pantalla de error con «Reintentar», porque la simulación aceptaría cualquier login y lo registrado se perdería.
3. **Tests**: ponen `useMockData = true` en `setUp`.

**Las pantallas no leen `useMockData`** (Fase 7, PR 7.6). La decisión vive en los servicios y en la fachada de datos; solo `main.dart` lo lee, para el arranque y el `AuthWrapper`. Lo que antes eran ramas en la UI son ahora capacidades de los servicios:
- `AuthService.supportsGoogleSignIn`: el botón de Google solo se muestra si es `true`.
- `AuthService.simulatesBiometrics`: el perfil usa `BiometricSimulationDialog` en vez de la huella real.
- `LocationService`: en mock devuelve una ubicación simulada junto a Madrid Río, con una pequeña variación para que no caigan todas en el mismo punto. `current()` tarda 1 s, `lastKnown()` responde al momento y `fresh()` devuelve `null`.

## Qué simula

| Pieza | Implementación mock |
|---|---|
| Login | Vale cualquier email y contraseña. `uid = 'mock_uid'` si el email contiene `admin`; si no, `<prefijo-del-email>_uid` |
| Rol admin | `MockAdminRepository`: si el email contiene `admin` o `uid == 'mock_uid'` |
| Registro | **Lanza una excepción**: en mock solo se entra con `signIn` (cualquier email) |
| Google Sign-In | `supportsGoogleSignIn` es `false` y el botón no se muestra; si se llama, lanza una excepción |
| Eventos y ranking | `MockEventRepository`: listas en memoria (ranking de ejemplo con David, Carlos, Elena y Sonia) y `StreamController.broadcast()` |
| Chat y typing | `MockChatRepository`: lista en memoria, mapa de quién escribe y sus streams |
| Persistencia | `SharedPreferences` con las claves `mock_events`, `mock_chat` y `mock_rankings` (JSON parseado en un isolate con `compute`) |
| Duelos | `MockDuelRepository`, en memoria; los contadores en `duels_completed_<uid>` y `nudge_count_<uid>` |
| Whitelist | `MockAdminRepository`, lista en memoria con su stream |
| Kakadólares y tienda | `MockEconomyRepository` con `SharedPreferences`: `zen_kcoins_<uid>` (empieza en **50**), `zen_unlocked_skins_<uid>`, `zen_equipped_skin_<uid>`, `zen_powerup_*`, `zen_passive_*`; el tope diario del chat en `chat_rewards_<uid>` |
| Logros | `unlocked_achievements_<uid>`. Se evalúan con los mismos umbrales que en Firestore (`evaluateUnlockedAchievements`), con los contadores recalculados desde los eventos simulados (ARQ-2) |
| Contadores sociales | `photo_count_<uid>` y `reaction_count_<uid>` |
| Título equipado | `MockProfileRepository`: `equipped_title_<uid>`, y lo copia al ranking simulado |
| Borrado de cuenta | `AuthService.deleteMyAccountRemote` llama a `deleteAllUserData` (**solo** mock; en producción lanza `UnsupportedError`) y cierra la sesión |

## Qué se desactiva en mock
- Push (`PushNotificationService` no hace nada; guardar y borrar tokens FCM son no-ops) y el *background handler* de FCM.
- Widgets de escritorio (`WidgetDataService._enabled` es `false`).
- El banner de "sin conexión" (`ConnectivityService` no emite nada).
- La biometría real: `BiometricSimulationDialog` la sustituye.
- La geolocalización fresca al guardar (`LocationService.fresh()` devuelve `null`).

## Checklist al añadir una operación de datos
- [ ] Método en la interfaz del repositorio (`X_repository.dart`) y en la fachada `DatabaseService`
- [ ] Implementación en `mock_X_repository.dart` con el mismo contrato (mismo filtrado y orden que la query real)
- [ ] Si hay un stream, emitir en el `StreamController` mock correspondiente
- [ ] Persistir en `SharedPreferences` si debe sobrevivir a reinicios
- [ ] Implementación en `firestore_X_repository.dart`, y revisar las [[Reglas de seguridad]] (¿las reglas permiten esa escritura?)
- [ ] La lógica que comparten las dos implementaciones va como función pura en `X_repository.dart`
- [ ] Test con el repositorio mock (ver [[Tests]])
