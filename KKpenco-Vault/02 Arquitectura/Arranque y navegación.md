---
tags: [kkpenco, arquitectura]
aliases: [main.dart, Navegación, AuthWrapper]
---
# Arranque y navegación

Todo está en `lib/main.dart` (630 líneas).

## `main()` paso a paso
1. `WidgetsFlutterBinding.ensureInitialized()`
2. **Android**: `FlutterDisplayMode.setLowRefreshRate()` fuerza 60 Hz para ahorrar batería.
3. **Android/iOS**: `HomeWidget.registerInteractivityCallback(interactiveCallback)`. Ver [[Widgets de escritorio]].
4. **Firebase**: en Windows activa el [[Modo simulación (mock)]]; en el resto, `Firebase.initializeApp(DefaultFirebaseOptions.currentPlatform)`. Si falla, también pasa a mock.
5. **Android sin mock**: `FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler)`. Ver [[Notificaciones push]].
6. `runApp(KKpencoApp())` → `MaterialApp(title: 'KKpenco 2026', theme: AppTheme.darkTheme, home: AuthWrapper())`.

## `AuthWrapper`
Un `StreamBuilder<AppUser?>` sobre `AuthService().userChanges`:
- Sin usuario → `LoginScreen` (email/contraseña, registro y "Continuar con Google").
- Con usuario → `MainNavigationScreen`.
- Mientras el stream no esté activo, muestra un spinner. En mock decide directamente con `currentUser`.

## `MainNavigationScreen`: el shell de 4 pestañas

| # | Pestaña | Icono | Pantalla |
|---|---|---|---|
| 0 | Tracker | `assets/2.png` | [[Tracker]] |
| 1 | Ranking | `assets/opt-2.png` | [[Ranking, duelos y empujones]] |
| 2 | COS | burbuja con el texto "COS CHAT" | [[Chat COS]] |
| 3 | Perfil | `assets/3.png` | [[Perfil y gestión de cuenta]] |

- **`IndexedStack` lazy**: una pestaña solo se monta la primera vez que se visita (`_builtTabs`). Después se queda viva, con su estado y sus streams.
- **Transición**: un `AnimationController` de 320 ms con `AnimatedBuilder`. Hace un zoom sutil (escala 1.03 o 0.97 según la dirección) y un fundido de 0.35 a 1, con `easeOutCubic`.
- **Barra inferior** propia (no usa `BottomNavigationBar`): fondo `#181818`, iconos de 44 px, y el seleccionado se ve más grande y opaco.
- **`_OfflineBanner`**: barra naranja con el texto "Sin conexión — tus registros se sincronizarán al volver" cuando `ConnectivityService` dice que no hay red.

### Al montar (`initState`)
- `_setupPushNotifications()`: pide permiso y registra el token FCM del usuario.
- `AuthService().syncEmailWithFirestore()` y `syncDisplayNameFromFirestore()`: reconciliaciones. Ver [[AuthService]].
- `WidgetDataService.refresh()`: publica datos para los widgets.
- **Deep links de los widgets**: `kkpenco://open?tab=N[&trono=1]`, con `HomeWidget.initiallyLaunchedFromHomeWidget()` y `HomeWidget.widgetClicked`. `trono=1` escribe en `TrackerScreen.tronoStartRequest` (un `ValueNotifier` estático) para arrancar el cronómetro.

## Pantallas secundarias (con `Navigator.push`)
- Tracker → [[Modo Juanito]] (devuelve la duración de la sesión en minutos)
- Ranking → [[Mapa de calor y conquista mundial]]
- Perfil → [[Logros]], [[Panel de estadísticas]] (con biometría si está activada), [[Panel de administración y whitelist]] (solo admin) y ajustes de notificaciones

## Riverpod (inactivo)
`lib/providers/auth_provider.dart` define `authServiceProvider`, `databaseServiceProvider`, `authStateProvider`, `currentUserProvider` e `isAdminProvider`, pero **`main.dart` no tiene `ProviderScope`**, así que no hay `ref` en ningún widget. Es código muerto mientras no se adopte. Ver [[Pendientes, riesgos y hallazgos]].

> [!note] Discrepancia con `CLAUDE.md`
> `CLAUDE.md` habla de un `AnimatedSwitcher`. En realidad es `IndexedStack` + `AnimatedBuilder` (con `Opacity` y `Transform.scale`).
