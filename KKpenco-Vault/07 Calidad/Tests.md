---
tags: [kkpenco, calidad, tests]
aliases: [Tests, flutter test]
---
# Tests

Hay dos baterías, y la CI ejecuta las dos en cada push y en cada PR a `main`:
- **Flutter** (`flutter_app/test/`): **38 ficheros, 223 tests** (2026-12-23). Van en [[Modo simulación (mock)]] (`useMockData = true` y `SharedPreferences.setMockInitialValues({})` en `setUp`), sin Firebase. Los de repositorios crean los `Mock*Repository` a mano.
- **Reglas y Cloud Functions** (`flutter_app/rules_tests/`, Node): 51 tests de las [[Reglas de seguridad]] y 14 de las [[Cloud Functions]], contra los emuladores de Firebase.

## Flutter

| Fichero | Tests | Qué cubre |
|---|---|---|
| `achievement_stats_test.dart` | 17 | `AchievementStats.fold` y `evaluateUnlockedAchievements` (umbrales, sin repetir logros, `toMap`/`fromMap`) |
| `economy_repository_test.dart` | 15 | K$ (empieza en 50, no baja de 0, `caca_capitalist`), tienda (skins, power-ups, mejoras pasivas) y el tope diario del chat |
| `event_repository_test.dart` | 12 | Registrar (id propio, GPS a ~1 km, K$, ranking), persistencia, borrar (devuelve K$, doble borrado, permisos de 5 minutos y admin), paginación, restaurar copia, reparar nombres; helpers `refundFor` y `maxStreakAfterDelete` |
| `duel_repository_test.dart` | 12 | Retar, aceptar, puntos (solo en duelos activos, primero a 5), plazo vencido, `duel_master`, revertir el punto al borrar, `nudge_master`, `isDuelVisible` |
| `admin_logic_test.dart` | 10 | Rol admin en mock, whitelist, permisos de borrado, borrado de mensajes por un admin, perfil mock, logros anuales, Poop Invaders y fórmula de peso |
| `moderation_test.dart` | 8 | Bloquear y denunciar: mock, chat, ranking, «Privacidad y normas» y la pantalla de denuncias del admin |
| `monthly_stats_test.dart` | 10 | `MonthlyStat` (clave, lectura, agregación), los huecos del gráfico mensual y el widget del gráfico (también con texto al 200 %) |
| `data_integrity_test.dart` | 9 | Racha mostrada (BUG-6), utilidades de economía y rachas, y que borrar una KK revierte K$, logros, racha y punto de duelo (BUG-4) |
| `widget_quick_tap_test.dart` | 9 | `shouldIgnoreQuickTap` y `mojonaTapConfirms` del widget (ventanas y reloj que retrocede) |
| `admin_profile_repository_test.dart` | 9 | `MockAdminRepository` (rol, lista blanca, migración, borrar cuentas) y `MockProfileRepository` (títulos, logros, preferencias, FCM) |
| `chat_repository_test.dart` | 8 | Mensajes de ejemplo y límite, enviar y persistir, reacciones (K$ y `critic`), compartir (`socializer`), fotos (`toilet_photo` y tope), typing |
| `error_messages_test.dart` | 7 | Traducción de errores a mensajes para el usuario (Firebase, reautenticación con Google, JSON, genéricos) |
| `streak_logic_test.dart` | 7 | `calculateIncrementalStreak` en todos sus casos |
| `group_events_cache_test.dart` | 6 | Caché de eventos del grupo (invalidación, copia, cierre de sesión, lecturas en vuelo) y el `RateLimiter` de Nominatim |
| `login_screen_test.dart` | 4 | Validación del formulario, registro y login en simulación |
| `terms_gate_test.dart` | 5 | No se entra sin aceptar los términos, versión nueva, cerrar sesión y textos legales desde el login |
| `event_lifecycle_test.dart` | 3 | ID real al guardar, guardar y borrar deja todo igual, fin de duelo a 5 puntos |
| `flame_render_smoke_test.dart` | 3 | Que los componentes de Flame pintan frame tras frame sin fallar |
| `mock_capabilities_test.dart` | 3 | Ubicación simulada, capacidades de `AuthService` y borrado de cuenta simulado |
| `tracker_screen_test.dart` | 3 | Registrar muestra la confirmación, color y dificultad se guardan (BUG-8), historial perezoso (REN-1) |
| `gps_privacy_test.dart` | 2 | Coordenadas redondeadas a ~1 km (SEG-4) |
| `mock_achievements_test.dart` | 2 | Logros en el modo simulado (mismos umbrales que Firestore) |
| `admin_panel_screen_test.dart` | 1 | Borrar la cuenta de otra persona desde el panel |
| `main_navigation_test.dart` | 1 | La transición entre pestañas |

`coverage_helper_test.dart` no es un test: la CI lo genera para que la cobertura cuente todos los ficheros de `lib/`, y exige un mínimo (`MIN_COVERAGE` en el workflow).

## Qué NO está cubierto
- La **rama Firestore** de los repositorios en Flutter: se prueba la lógica compartida (funciones puras) y el mock, pero no las queries reales. Las reglas y las Functions sí tienen tests con emulador.
- La mayoría de las **pantallas**: solo login, tracker, navegación y el gráfico mensual tienen tests de widget.
- La **jugabilidad** de los minijuegos (solo hay un smoke test de pintado).
- Los **widgets Android** (RemoteViews): solo se pueden probar a mano. Ver [[Plan del widget Android (pendiente)]].

## Cómo ejecutar
```bash
cd flutter_app
flutter test
flutter test test/streak_logic_test.dart
flutter analyze   # la CI usa --no-fatal-infos

# Reglas y Functions (Java 21+ y Node 22)
npm ci --prefix rules_tests && npm ci --prefix functions
npx --yes firebase-tools@15 emulators:exec --only firestore --project demo-kkpenco "npm --prefix rules_tests test"
npx --yes firebase-tools@15 emulators:exec --only auth,firestore,functions,storage --project demo-kkpenco "npm --prefix rules_tests run test:functions"
```

> [!tip] Patrón
> La lógica crítica se extrae a **funciones puras** (rachas, `AchievementStats`, topes del chat, reembolsos al borrar, el anti-doble-toque), muchas en la interfaz del repositorio, para que la usen las dos implementaciones y se pueda testear sin Firebase. Conviene seguir haciéndolo.
