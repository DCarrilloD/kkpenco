---
tags: [kkpenco, revision, informe, mejoras]
aliases: [Informe de mejoras, Informe ECC 2026-12-10]
---
# Informe de mejoras (2026-12-10)

Este informe junta cuatro fuentes, sin duplicados:
- el diagnóstico con el plugin **ECC** (`flutter-build`, `flutter-test` y `flutter-review` con el agente `flutter-reviewer`);
- la revisión anterior del mismo día → [[Pendientes, riesgos y hallazgos]];
- los pendientes de [[Plan de mejoras v2 (pendiente)]];
- los pendientes de [[Plan del widget Android (pendiente)]].

El orden de ejecución está en [[Plan de desarrollo (propuesto 2026-12-10)]].

Leyenda de tamaño: **S** = menos de medio día · **M** = 1-3 días · **L** = más de 3 días. ✔ = comprobado a mano en el código durante esta revisión.

---

## Estado medido

| Comprobación | Resultado |
|---|---|
| `flutter analyze` (Flutter 3.44.4, local) | ✅ *No issues found* |
| `flutter test` | ✅ 47/47 |
| Cobertura de líneas | 35,6 % de los 8 archivos que cargan los tests; **≈8 % de `lib/`** (~20.000 líneas). Las pantallas, los juegos y `main.dart` tienen 0 tests |
| CI (GitHub Actions) | ❌ **Nunca había pasado** (13/13 ejecuciones fallidas). Causa: `build.gradle.kts` hacía el cast `null as String` sin `key.properties`. ✅ Arreglado en la rama `fix/ci-firma-release` (commit `b6e8d79`): la CI de la rama ya pasa entera. Falta mergear |
| Dependencias | 132 paquetes con versiones nuevas fuera de las restricciones del `pubspec` |
| Entorno local | No había SDK de Flutter: se reinstaló en `C:\Users\dvd_c\develop\flutter` **sin añadirlo al PATH**. No hay SDK de Android. `git` da *dubious ownership* en `G:` |

---

## 1. Seguridad y privacidad (SEG)

| ID | Problema | Cómo arreglarlo | Tamaño |
|---|---|---|---|
| SEG-1 | Registro abierto y whitelist decorativa: cualquiera con el APK lee eventos (con GPS), chat, fotos y perfiles (`auth_service.dart:73-112`, `firestore.rules:12,42,61`). Es el 2.3 del plan v2, **pospuesto a propósito** | Blocking function `beforeUserCreated` que consulte `authorized_emails` (cubre email y Google). Desactivar `anonymous` en `firebase.json` y en la consola. Añadir App Check. Si se deja abierto, retirar el panel de whitelist | M |
| SEG-2 | Economía controlada por el cliente: el dueño fija su `kcoins`, `poopCount` y `achievements`, y cualquiera escribe `achievements` y `duelsCompleted` de otro (`firestore.rules:24-26`) | Opción mínima: validar deltas en las reglas (`request.resource.data.kcoins - resource.data.kcoins <= N`, solo incrementos). Opción completa: mover recompensas y duelos a Functions | M-L |
| SEG-3 | En `chat`, cualquiera reescribe `metadata` y reacciones ajenas (`firestore.rules:75-76`) | `metadata.diff(...).affectedKeys().hasOnly(['attempts','leaderName','leaderScore'])` y reacciones limitadas al propio uid | S-M |
| SEG-4 | Email, `fcmToken` y GPS exacto son legibles por cualquier usuario autenticado | Subcolección `users/{uid}/private` para email y tokens (las Functions leerían de ahí). Redondear las coordenadas o hacerlas opt-in | M |
| SEG-5 | Las reglas no limitan la longitud de los textos (`content`, `notes`) | `.size() < N` en las reglas | S |
| SEG-6 | Si `Firebase.initializeApp` falla en Android, la app pasa a **modo simulación en producción**: acepta cualquier login y pierde los datos (`main.dart:237-241`) ✔ | Mock solo en Windows o `kDebugMode`. En release, pantalla de error con «Reintentar» | S |
| SEG-7 | El release se firma con la clave de debug sin avisar; no hay minify ni ofuscación (`build.gradle.kts`) | Mantener el fallback para la CI, pero hacer fallar `bundleRelease` si falta `key.properties`. Activar `isMinifyEnabled` y probarlo | S |
| SEG-8 | El receiver del widget está exportado: otra app podría lanzar `kkpenco://express?...` | Aceptar el riesgo o validar el origen | S |
| SEG-9 | La API key de cliente viaja en `google-services.json` (normal en Firebase) | Restringirla por paquete y SHA-1 en Google Cloud | S |

## 2. Bugs funcionales (BUG)

| ID | Problema | Cómo arreglarlo | Tamaño |
|---|---|---|---|
| BUG-1 | **Las notificaciones del widget no salen nunca**: `@mipmap/launcher_icon` no existe, solo `ic_launcher`, y el `catch` se traga el error (`main.dart:185`) ✔ | Usar `@mipmap/ic_launcher` (como `push_notification_service.dart:53`) | S |
| BUG-2 | **Restaurar el backup falla** para usuarios normales: borra antes todos sus eventos y las reglas solo permiten borrar los de menos de 5 min (`database_service.dart:2289-2291` frente a `firestore.rules:55-56`). Además no es atómico ✔ | Callable `restoreBackup` en Functions (Admin SDK) que valide y acote los campos (`difficulty` entre 1 y 5) | M |
| BUG-3 | Las cuentas de Google no pueden borrarse ni cambiar email o contraseña, porque siempre usan `EmailAuthProvider` (`auth_service.dart:427-482`). **Google Play exige poder borrar la cuenta desde la app** | Según `user.providerData`, `reauthenticateWithProvider(GoogleAuthProvider())`; ocultar «cambiar contraseña» | M |
| BUG-4 | Borrar una KK no revierte kcoins, `achStats`, el punto de duelo ni `lastPoop` (`database_service.dart:462-542`): se pueden farmear monedas, logros y duelos | Revertir todo en el mismo batch y recalcular `lastPoop` (ramas Firestore y mock) | M |
| BUG-5 | Duelos: el cierre no usa transacción y puede contarse dos veces (`database_service.dart:1706-1847`); los duelos vencidos o sin aceptar no caducan nunca | `runTransaction` con `status == 'active'` o cerrar en `onDuelUpdated`. Añadir un `onSchedule` diario para la caducidad | M |
| BUG-6 | Las rachas guardadas se quedan viejas en el ranking, el perfil y El Vigía | Al pintar, dar la racha por rota si `lastPoop` es anterior a ayer | S |
| BUG-7 | Al quitar la última reacción queda un chip «👍 0» (`database_service.dart:924`; el mock sí borra la clave) ✔ | `reactionsData.remove(emoji)` si la lista queda vacía | S |
| BUG-8 | Logros inalcanzables (`poop_rainbow`, `perfect_attendance`, `hard_worker`) porque el color y la dificultad están fijos (`tracker_screen.dart:451-453`, `main.dart:124-125`), y la ayuda promete elegirlos | **Decisión**: volver a poner los selectores o retirar los logros y el texto | M |
| BUG-9 | Hay `context` y `setState` usados tras `await` sin comprobar `mounted`. Casos: el diálogo de borrado del chat con un `context` que tapa al del State (`chat_screen.dart:254-275`); `tracker_screen.dart:356,375,1156`; `profile_screen.dart:49-59,1479`; `achievements_screen.dart:43-62`; `stats_panel_screen.dart:86-133`; `heatmap_screen.dart:118` | `if (!mounted) return;` y capturar `ScaffoldMessenger` antes del `pop` | S |
| BUG-10 | `username.substring(0,1)` revienta si el nombre está vacío (`ranking_screen.dart:325`) | Proteger con `isEmpty` o usar `characters.first` | S |
| BUG-11 | `deleteMyAccount` deja huérfanos mensajes de chat, duelos y `typing/{uid}` (`functions/index.js:189-227`) | Borrarlos en la función | S-M |
| BUG-12 | Las push llegan a un solo dispositivo por usuario (`fcmToken` es un string) | Array o subcolección de tokens. **Hacerlo junto con SEG-4** | M |
| BUG-13 | Hay recursos sin liberar: controllers de `profile_screen.dart:40-41,189` y la suscripción `onMessage` (`push_notification_service.dart:64`) | `dispose()` y `cancel()` al cerrar sesión | S |

## 3. Rendimiento (REN)

| ID | Problema | Cómo arreglarlo | Tamaño |
|---|---|---|---|
| REN-1 | El tracker hace `setState` cada segundo sobre un `build()` de unas 630 líneas, y el historial usa `shrinkWrap` dentro de un `SingleChildScrollView` (no es *lazy*) | Cronómetro en un `ValueNotifier` con `ValueListenableBuilder`, subwidgets `const` y `SliverList` | M |
| REN-2 | Cada moneda de un minijuego es una escritura en Firestore, con 4 callbacks copiados (`juanito_mode_screen.dart:678-733`) | Acumular en memoria y hacer un solo `increment` al terminar la partida | S |
| REN-3 | El Heatmap y las estadísticas leen 1500-2000 eventos al abrirse. Nominatim se llama sin pausa ni timeout, y su política es 1 petición por segundo | Agregados (ya existe `achStats`) o caché; pausa de ≥1 s y `.timeout` | M |
| REN-4 | Asignaciones en cada frame dentro del game loop (`Paint`, `Random`, `MaskFilter`) en `flame_flappy_poop.dart` y `flame_poop_invaders.dart`. El *pooling* de láseres y partículas sigue pendiente | `Paint` estáticos, un solo `Random` y posiciones precalculadas. Pooling solo si el perfilado lo justifica | S-M |
| REN-5 | `WidgetDataService.refresh()` lee 50 docs de `users` en cada refresco | Leer el doc propio más una query de posición | S |
| REN-6 | `Opacity` + `Transform.scale` sobre todo el `IndexedStack` en cada cambio de pestaña (fuerza un `saveLayer`); `MediaQuery.of` | `FadeTransition` y `MediaQuery.sizeOf` / `paddingOf` | S |
| REN-7 | `_db.settings` se asigna en cada `DatabaseService()`, con un `catch` vacío | Hacerlo una sola vez en `main()` o quitarlo | S |

## 4. Arquitectura y mantenibilidad (ARQ)

| ID | Problema | Cómo arreglarlo | Tamaño |
|---|---|---|---|
| ARQ-1 | `database_service.dart` tiene 2496 líneas y más de 40 `if (useMockData)`; el mock se filtra a la UI (`achievements_screen.dart:78-88`, `tracker_screen.dart:252,309`, `login_screen.dart:268`); `updateUserTitle` no tiene rama mock | Repositorios por dominio (Event, Chat, Duel, Economy, Admin) con interfaz y dos implementaciones (Firestore y Mock), migrando de uno en uno | L |
| ARQ-2 | El mock tiene ~300 líneas de evaluación de logros que duplican `evaluateUnlockedAchievements`, y `admin_logic_test` prueba esa copia y no la de producción | Que el mock use `AchievementStats` + `evaluateUnlockedAchievements` y borrar la copia | M |
| ARQ-3 | Código muerto: Riverpod con `auth_provider.dart` sin `ProviderScope`, `window_manager`, `getEvents`, `monthly_stats` (se escribe y nadie la lee), `game_challenge`, `updateChallengeAttempts`, `deleteAccount` (solo mock), proveedor `anonymous` | Borrar (o empezar a leer `monthly_stats` en las estadísticas) | S |
| ARQ-4 | Solo se usa `flutter_lints` por defecto | Activar `strict-casts`, `strict-inference` y `strict-raw-types` | S |
| ARQ-5 | Se enseña `$e` crudo al usuario (`chat_screen.dart:131,176`, `tracker_screen.dart:502`, `profile_screen.dart:549`) | Mapear a mensajes en español | S |
| ARQ-6 | No hay *crash reporting* ni `FlutterError.onError` ni `PlatformDispatcher.onError` | Crashlytics y los dos handlers | S-M |
| ARQ-7 | 132 dependencias desactualizadas; `excel` es pesada para un único export | Actualizar por grupos con la CI como red; valorar exportar en CSV | M |
| ARQ-8 | `firebase_options.dart` apunta a la app Android antigua (`com.example.kkpenco`) | `flutterfire configure` | S |

## 5. Calidad, entrega y operación (CAL)

| ID | Problema | Cómo arreglarlo | Tamaño |
|---|---|---|---|
| CAL-1 | La CI nunca había pasado. Además, `checkout` y `setup-java` usan Node 20 (obsoleto) | Mergear `fix/ci-firma-release`. Subir esas actions a versiones mayores con Node 24 | S |
| CAL-2 | Cobertura ≈8 %; `widget_test.dart` es un `expect(true, true)`; no hay tests de reglas, de Functions ni de pantallas | Tests de reglas con el emulador (`@firebase/rules-unit-testing`), tests de widget del tracker, el login y el chat, y `--coverage` en la CI con un umbral que suba poco a poco | M-L |
| CAL-3 | Pruebas manuales pendientes: E2E en Android, checklist de los 5 widgets (4.4), FPS y batería de los juegos, plan B de Google en ROM custom | Hacer la checklist de [[Plan de mejoras v2 (pendiente)]] en un móvil real | M |
| CAL-4 | Documentación desactualizada (`CLAUDE.md` en 4 puntos, `README` de plantilla) | Actualizar ([[Pendientes, riesgos y hallazgos]] §13) | S |
| CAL-5 | Repositorio desordenado: `PLAN_*.md` borrados sin commitear, vault sin commitear, `Skill/` y `recursos/` sin decidir, rama `fase5-deps` ya mergeada | Commitear o ignorar, y borrar la rama | S |
| CAL-6 | Entorno local: Flutter fuera del PATH, sin SDK de Android, *dubious ownership* en `G:` | Añadir `C:\Users\dvd_c\develop\flutter\bin` al PATH; instalar Android Studio o las cmdline-tools; `git config --global --add safe.directory G:/Backup_2026/Escritorio/PROYECTOS/KKpenco` | S |
| CAL-7 | Operación: no hay alerta de presupuesto (~5 €) y no se sabe si producción tiene las reglas de plantilla de septiembre | Crear el presupuesto en Google Cloud y revisar el historial de reglas en la consola | S |

---

## Ya hecho hoy
- **CAL-1 (en parte):** commit `b6e8d79` en la rama `fix/ci-firma-release`. La firma `release` solo se crea si existe `key.properties`. Pendiente: mergear a `main`. **Resultado de la CI en la rama: ✅ verde por primera vez** (run `48601452273`: analyze, tests, build APK y upload; artefacto `app-release` de 43 MB).
- **CAL-6 (en parte):** Flutter 3.44.4 instalado en la ruta que espera `local.properties`.
