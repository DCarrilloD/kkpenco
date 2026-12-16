---
tags: [kkpenco, planes, pendiente, plan-desarrollo]
aliases: [Plan de desarrollo, Plan v3]
---
# Plan de desarrollo (propuesto 2026-12-10)

> [!success] Estado: **fases 0-8 hechas; las 1-7, mergeadas en `main` y desplegadas en parte (2026-12-16)**
> Se aprobó el 2026-12-10 y cada fase entró por un PR con la CI en verde. Las decisiones D1-D4 se tomaron todas con la opción **a**. El 2026-12-16 se desplegaron las reglas de Firestore y las Cloud Functions, salvo `checkWhitelist`. Lo que falta: el resto del despliegue en orden (ver [[Comandos, build y despliegue#Despliegue pendiente de las fases 1-7 (en este orden)]]) y probar en un dispositivo real.

## Estado de ejecución

| Fase | PR | Mergeado | Notas |
|---|---|---|---|
| 0 · Desbloqueo | directo a `main` (`b6e8d79`, `6dce205`, `702a562`) | 2026-12-10 | Firma de release, CI en los PR |
| 1 · Arreglos rápidos | #1 | 2026-12-10 | |
| 2 · Red de seguridad | #2 | 2026-12-10 | Tests de reglas y de widget, Crashlytics, cobertura mínima en la CI |
| 3 · Integridad de datos y economía | #3 | 2026-12-10 | Borrar revierte todo (BUG-4), racha mostrada (BUG-6), `restoreBackup`, `closeExpiredDuels` |
| 4 · Seguridad y privacidad | #4 | 2026-12-14 | Reglas de economía (SEG-2), `private/data`, push multidispositivo, GPS a ~1 km, lista blanca en servidor y App Check |
| 5 · Cuentas y funciones | #5 | 2026-12-14 | Reautenticación con Google (BUG-3), selectores de color y dificultad (BUG-8), `firebase_options` de `com.kkpenco.app` |
| 6 · Rendimiento | #6 | 2026-12-14 | |
| 7 · Arquitectura y limpieza | #7-#14 | 2026-12-14 y 2026-12-15 | 7.1 limpieza · 7.2 economía (+ tope diario del chat) · 7.3 chat · 7.4 duelos · 7.5 eventos · 7.6 admin/perfil, UI sin mock y `strict-casts` · 7.7 dependencias · 7.8 documentación |
| 8 · Claude Code Game Studios | Sin PR en la app (taller aparte) | 2026-12-15 | Hecha con la opción **a**: taller en `PROYECTOS/KKpenco-GameStudio`. Ver la sección de la Fase 8 |

La Fase 7 dividió `DatabaseService` en un repositorio por dominio en este orden: Economía → Chat → Duelos → Eventos → Admin/Perfil. Economía fue primero porque el chat y los duelos dependen de ella. Ver [[DatabaseService]].

Los IDs (SEG-1, BUG-2…) remiten a [[Informe de mejoras (2026-12-10)]], que explica el problema y la solución de cada uno.

## Requisitos (reformulados)
1. Que la app sea **fiable**: CI verde, sin bugs que rompan funciones visibles (widget, backup, chat, cuentas de Google).
2. Que los **datos sean coherentes**: borrar una KK, los duelos y las rachas no deben dejar números falsos.
3. Que sea **segura y privada** para el grupo, con el nivel de rigor que decidas (ver «Decisiones»).
4. Tener una **red de seguridad** (tests, crash reporting) antes de refactorizar.
5. Ganar **rendimiento** donde se nota (tracker, juegos, estadísticas) y **mantenibilidad** (dividir el servicio monolítico).

## Decisiones que necesito de ti (bloquean partes del plan)
| # | Decisión | Opciones | Recomendación |
|---|---|---|---|
| D1 | Whitelist (SEG-1) | a) implementarla con una blocking function · b) dejar el registro abierto y retirar el panel | **a**, si el APK puede llegar a gente fuera del grupo |
| D2 | Color y dificultad (BUG-8) | a) volver a poner los selectores en el tracker · b) retirar los 3 logros y el texto de ayuda | **a**, porque la economía (+5 K$) ya cuenta con ello |
| D3 | Economía (SEG-2) | a) validar deltas en las reglas (barato) · b) mover recompensas y duelos a Functions (caro) | **a**, suficiente para un grupo de amigos |
| D4 | Precisión del GPS (SEG-4) | a) redondear a ~1 km para los demás · b) dejarlo exacto | **a** |

## Patrones a imitar (de este código)
| Categoría | Fuente | Patrón |
|---|---|---|
| Acceso a datos | `database_service.dart:2272-2276` | Rama `if (useMockData) { …; return; }` primero y después la de Firestore. **Siempre las dos** |
| Errores | `main.dart:204-206` | `try/catch` + `debugPrint`; en la UI, `SnackBar` (pasarán a mensajes en español, ARQ-5) |
| Tests | `test/event_lifecycle_test.dart:16-19` | `setUp` con `useMockData = true` y `SharedPreferences.setMockInitialValues({})`; tests de regresión con el ID del plan en el doc-comment |
| Functions | `functions/index.js:103,134,180` | API v2: `onDocumentCreated`, `onDocumentUpdated`, `onCall` |
| Reglas | `firestore.rules:76` | `diff(resource.data).affectedKeys().hasOnly([...])` y el helper `isAdmin()` |
| Convenciones | — | Archivos en snake_case, comentarios y textos de UI en español |

---

## Fase 0 · Desbloqueo (½ día · complejidad BAJA)
| Tarea | IDs | Validación |
|---|---|---|
| Mergear `fix/ci-firma-release` en `main` | CAL-1 | CI verde en `main` |
| Subir `actions/checkout` y `setup-java` a versiones con Node 24 | CAL-1 | CI sin la anotación de Node 20 |
| Añadir Flutter al PATH, `safe.directory` en git e instalar el SDK de Android (cmdline-tools) | CAL-6 | `flutter doctor` sin errores de Android; `flutter build apk` en local |
| Ordenar el repo: commitear los `PLAN_*.md` borrados y el vault, decidir `Skill/` y `recursos/`, borrar `fase5-deps` | CAL-5 | `git status` limpio |
| Revisar las reglas desplegadas en producción y crear la alerta de presupuesto | CAL-7 | Historial de reglas visto; presupuesto creado |

## Fase 1 · Arreglos rápidos con impacto visible (1-2 días · BAJA)
Todos son de tamaño S y se pueden hacer en un solo PR.
| Tarea | IDs |
|---|---|
| Icono de la notificación del widget → `@mipmap/ic_launcher` | BUG-1 |
| Quitar la clave de la reacción vacía | BUG-7 |
| Sin modo simulación en release + pantalla de reintento | SEG-6 |
| Comprobar `mounted` y arreglar el `context` del diálogo del chat | BUG-9 |
| `substring` del username vacío | BUG-10 |
| `dispose()` y `cancel()` de controllers y de la suscripción push | BUG-13 |
| Monedas de los juegos: un solo `increment` por partida | REN-2 |
| `_db.settings` una sola vez | REN-7 |
| Mensajes de error en español | ARQ-5 |

**Validación:** `flutter analyze` + `flutter test` + CI verde + prueba manual en Android de la notificación del widget, una reacción y el borrado de un mensaje.

## Fase 2 · Red de seguridad (2-4 días · MEDIA)
Va **antes** que cualquier cambio de reglas o refactor.
| Tarea | IDs | Validación |
|---|---|---|
| Crashlytics + `FlutterError.onError` + `PlatformDispatcher.onError` | ARQ-6 | Crash forzado en debug visible en la consola |
| Que el mock use `evaluateUnlockedAchievements` y borrar la copia | ARQ-2 | `admin_logic_test` pasa contra la lógica de producción |
| Tests de reglas con el emulador (`functions/` ya tiene Node): users, events, chat, duels | CAL-2 | `npm test` en el emulador, añadido a la CI |
| Sustituir `widget_test.dart` por tests reales del login y el tracker en mock | CAL-2 | `flutter test` |
| `--coverage` en la CI con umbral inicial del 10 % y subirlo cada fase | CAL-2 | La CI falla si baja |
| Lints estrictos (arreglando lo que salga) | ARQ-4 | `flutter analyze` limpio |

## Fase 3 · Integridad de datos y economía (3-5 días · MEDIA)
Cada tarea en las dos ramas (mock y Firestore) y con un test de regresión.
| Tarea | IDs |
|---|---|
| `deleteEvent` revierte kcoins, `achStats`, duelo y `lastPoop` | BUG-4 |
| Cierre de duelos en transacción + `onSchedule` diario para caducarlos | BUG-5 |
| Racha mostrada = rota si `lastPoop` es anterior a ayer | BUG-6 |
| Callable `restoreBackup` (Admin SDK, con campos validados) | BUG-2 |
| `deleteMyAccount` borra chat, duelos y `typing` | BUG-11 |

**Validación:** tests nuevos de cada caso (registrar → borrar → contadores iguales que al principio; duelo cerrado por los dos a la vez → un solo punto) y tests de Functions en el emulador.

## Fase 4 · Seguridad y privacidad (3-5 días · ALTA)
Depende de D1, D3 y D4, y de los tests de reglas de la fase 2.
| Tarea | IDs |
|---|---|
| Whitelist con `beforeUserCreated` (o retirar el panel) + desactivar el proveedor anónimo + App Check | SEG-1 |
| Reglas: deltas de la economía, `metadata` y reacciones del chat, longitud de los textos | SEG-2, SEG-3, SEG-5 |
| Datos privados en `users/{uid}/private` + **tokens multi-dispositivo** (misma migración) | SEG-4, BUG-12 |
| Restringir la API key por paquete y SHA-1; decidir sobre el receiver exportado | SEG-9, SEG-8 |

**Validación:** la suite de reglas en verde *antes* de desplegar. Despliegue por pasos: primero Functions que lean de los dos sitios, luego la migración de datos y por último las reglas (`firebase deploy --only firestore:rules`). Probar las push con dos móviles.

## Fase 5 · Cuentas y funciones (2-4 días · MEDIA)
| Tarea | IDs |
|---|---|
| Reautenticación con Google para borrar la cuenta y cambiar el email (requisito de Play) | BUG-3 |
| Selectores de color y dificultad (o retirar los logros), según D2 | BUG-8 |
| Que `bundleRelease` falle sin `key.properties` + minify probado | SEG-7 |
| `flutterfire configure` para `com.kkpenco.app` | ARQ-8 |

## Fase 6 · Rendimiento (2-4 días · MEDIA)
| Tarea | IDs |
|---|---|
| Tracker: cronómetro con `ValueListenableBuilder`, `SliverList` y subwidgets `const` | REN-1 |
| Heatmap y estadísticas: agregados o caché, Nominatim con pausa ≥1 s y timeout | REN-3 |
| Juegos: `Paint` y `Random` fuera del loop; pooling solo si el perfil lo pide | REN-4 |
| `WidgetDataService` con lectura mínima; `FadeTransition` en las pestañas | REN-5, REN-6 |

**Validación:** perfil con DevTools en un Android real (antes y después) y la checklist de FPS y batería de CAL-3.

## Fase 7 · Arquitectura y limpieza (1-2 semanas · ALTA, incremental)
| Tarea | IDs |
|---|---|
| Dividir `DatabaseService` en repositorios con interfaz e implementaciones Firestore/Mock, **un dominio por PR**: Chat → Duel → Economy → Event → Admin. Quitar el mock de la UI | ARQ-1 |
| Borrar el código muerto (Riverpod, `window_manager`, `getEvents`, `game_challenge`…) o empezar a usar `monthly_stats` | ARQ-3 |
| Actualizar dependencias por grupos (Firebase, Flame, UI, herramientas) | ARQ-7 |
| Actualizar `CLAUDE.md` y `README` | CAL-4 |

**Validación:** en cada PR, la CI verde, la cobertura sin bajar y una prueba manual rápida.

## Fase 8 · Incorporar Claude Code Game Studios (al terminar las fases 0-7)
Petición del usuario (2026-12-10): incorporar el framework de `Skill/Claude-Code-Game-Studios` (v1.3.0, repo `Donchitos/Claude-Code-Game-Studios`, MIT) **cuando termine este plan**. Se deja para el final a propósito: activarlo antes interferiría con las fases en curso.

**Qué es:** no es una skill suelta, sino un framework entero pensado para ser la raíz de un proyecto de juego:
- 49 agentes (dirección creativa, diseño de economía, QA, especialistas de Godot, Unity y Unreal…) y 78 skills (`/prototype`, `/balance-check`, `/playtest-report`, `/sprint-plan`…).
- 11 hooks: validan cada commit, push, lectura y escritura, y en cada inicio de sesión consultan la API de GitHub para buscar versiones nuevas.
- Su propio `CLAUDE.md` con el protocolo «preguntar antes de escribir».
- Una statusline y reglas de permisos.

**Encaje con KKpenco:** solo da soporte a los motores Web (TypeScript/Vite), Godot, Unity y Unreal; **no a Flutter ni a Flame**. Lo que sí aporta a los minijuegos del Modo Juanito: diseño (GDD), balance de la economía de K$, prototipos jugables en el navegador, playtests y checklists de calidad.

**Opciones (decidir al llegar):**
- **a) Taller aparte (recomendada).** Usarlo como proyecto propio de Claude Code en una carpeta hermana para diseñar y prototipar minijuegos en web, y portar a Flame lo que guste. No toca la app, su CI ni las reglas de este repo.
- **b) Dentro de este repo.** Fusionar su `.claude/` (agentes, skills, hooks, `settings.json`) y su `CLAUDE.md` con los del proyecto. Exige resolver conflictos: hooks frente a los de ECC (GateGuard), el modo «preguntar» frente al trabajo autónomo, y su estructura `design/`/`production/`/`src/` frente a `flutter_app/`. Además, `Skill/` está en `.gitignore`.
- **c) Solo lo útil.** Copiar algunos agentes o skills (p. ej. `economy-designer`, `game-designer`, `/balance-check`, `/playtest-report`) a `.claude/` sin hooks ni `settings.json`.

**Antes de activarlo:** revisar los 18 hooks y los 54 scripts, porque ejecutan bash en cada operación. Desactivar el chequeo de versiones (`updates.check=false`) si no se quiere que contacte con GitHub.

> [!success] Hecha el 2026-12-15 con la opción a (taller aparte)
> - **Dónde:** `G:\Backup_2026\Escritorio\PROYECTOS\KKpenco-GameStudio`, un clon de `Skill/Claude-Code-Game-Studios` (v1.3.0). Después, a petición del usuario, se borró la carpeta `Skill/`: el taller tiene todo su historial y la entrada de `.gitignore` se quitó. El remoto se llama `upstream` (no `origin`), para que un `git push` sin destino no apunte al repositorio del autor.
> - **Revisión de seguridad:**
>   - Los 15 hooks registrados (18 ficheros con los auxiliares) validan, avisan y escriben registros dentro del propio proyecto; `notify.sh` muestra una notificación de Windows.
>   - Solo bloquean tres cosas: leer entero un documento de diseño de más de 40 KB, un commit con datos JSON inválidos y algunos fallos de assets.
>   - Salen a internet solo `update-check.sh` (API de GitHub, ya desactivado) y `vendor-three.sh` (descarga three.js de un CDN, y solo si una skill lo pide para un prototipo 3D).
>   - Los `rm` solo borran ficheros temporales propios.
> - **Ajustes:** `updates.check: false` en `project.local.yaml`, local y fuera de git. `CLAUDE.local.md`, también local, pide respuestas en español y prohíbe el `git push`.
> - **Contexto:** `references/kkpenco/README.md`, en el git local del taller (`27bb610`). Recoge los cuatro minijuegos, la economía de K$ (unos 20-40 K$ por minuto como referencia), los bonus por título y lo que un prototipo tiene que respetar para portarse a Flame. El framework excluye `references/` de sus análisis, así que sigue viendo el taller como un proyecto nuevo.
> - **Comprobado en este Windows:**
>   - Los 14 hooks registrados, todos menos el de notificaciones, terminan con código 0 cuando se les pasa una entrada de ejemplo.
>   - Los hooks de ECC (GateGuard) son de usuario, así que también actúan en el taller, junto a los del framework.
>   - No se creó la caché de versiones, así que no hubo petición a GitHub.
>   - Requisitos: Python 3 y Git Bash están; `jq` no, y es opcional (los hooks usan `grep` en su lugar).
> - **Para empezar:** abrir Claude Code en esa carpeta y escribir `/start`, que guía el arranque. Para probar una idea en el navegador ofrece `/prototype --path html`, y `/setup-engine web` configura un proyecto web completo. Lo que guste se porta a mano a `flutter_app/lib/screens/juanito_mode/` con su propio PR en este repo.

## Transversal · Validación en un dispositivo real
Después de las fases 1, 3 y 5: la checklist E2E, los 5 widgets (4.4), los juegos y el plan B de Google (CAL-3).

---

## Riesgos
| Riesgo | Probabilidad | Mitigación |
|---|---|---|
| Unas reglas nuevas dejan la app sin acceso | Media | Suite de reglas en el emulador (fase 2) antes de cada despliegue; tener a mano las reglas actuales para volver atrás |
| La migración de datos privados y tokens rompe las push | Media | Functions que lean los dos formatos durante la transición; probar con dos móviles |
| El refactor de la fase 7 introduce regresiones | Media | Hacerlo después de la red de la fase 2; un dominio por PR |
| Se olvida la rama mock o la de Firestore | Alta (histórico) | Las interfaces de la fase 7 obligan a implementar las dos; hasta entonces, revisarlo en cada PR |
| Coste de Functions (scheduler, blocking, callable) | Baja | Alerta de presupuesto (fase 0) antes de la fase 3 |
| Cambio de firma o minify que rompe el release | Baja | Probar `flutter build apk --release` en local con R8 antes de publicar |

## Complejidad y esfuerzo estimado
| Fase | Complejidad | Días |
|---|---|---|
| 0 Desbloqueo | Baja | 0,5 |
| 1 Arreglos rápidos | Baja | 1-2 |
| 2 Red de seguridad | Media | 2-4 |
| 3 Integridad de datos | Media | 3-5 |
| 4 Seguridad y privacidad | Alta | 3-5 |
| 5 Cuentas y funciones | Media | 2-4 |
| 6 Rendimiento | Media | 2-4 |
| 7 Arquitectura | Alta | 5-10 |
| **Total** | | **≈ 19-35 días de trabajo** |

Las fases 0-2 son las de más retorno por esfuerzo. Las 4 y 7 son las más caras y conviene no empezarlas sin la fase 2 hecha.

**ESPERANDO CONFIRMACIÓN:** ¿sigo con este plan? (sí / no / modifica)
