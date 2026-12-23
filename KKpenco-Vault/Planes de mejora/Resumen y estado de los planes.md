---
tags: [kkpenco, planes, moc]
aliases: [Planes de mejora, Estado de los planes]
---
# 📋 Planes de mejora: resumen y estado

> [!info] Plan vigente
> Después de traer estos planes se hizo un plan nuevo, [[Plan de desarrollo (propuesto 2026-12-10)]]. Sus fases 0-7 ya están mergeadas en `main` y desplegadas en parte (reglas y Functions el 2026-12-16, salvo `checkWhitelist`), y cubrieron también la whitelist (2.3) y casi todos los hallazgos de [[Pendientes, riesgos y hallazgos]]. La Fase 8 dejó Claude Code Game Studios como un taller de minijuegos aparte, en `PROYECTOS/KKpenco-GameStudio`. Lo que sigue abierto de esta carpeta son las pruebas en un dispositivo real y la alerta de presupuesto.

El **2026-12-10** se trajeron aquí los cuatro planes que había en la raíz del proyecto. Se revisaron **ítem por ítem contra el código**, y **se descartó todo lo que ya está hecho**. En esta carpeta solo queda lo pendiente.

> [!info] Los textos originales completos siguen en git
> ```bash
> git show 9c1240b:PLAN_MEJORAS.md
> git show 9c1240b:PLAN_MEJORAS_2.md
> git show 9c1240b:PLAN_WIDGET.md
> git show 9c1240b:PLAN_FASE5_DEPENDENCIAS.md
> ```

## Estado de cada plan

| Plan original | Fecha | Ítems | Estado | Qué queda aquí |
|---|---|---|---|---|
| `PLAN_MEJORAS.md` (v1) | 2026-07-03 | Fases 1-5 (19 ítems + limpieza) | ✅ **100 % hecho** | **Descartado.** Sus dos pendientes (E2E y presupuesto) ya estaban copiados en el v2 → [[Plan de mejoras v2 (pendiente)]] |
| `PLAN_FASE5_DEPENDENCIAS.md` | 2026-07-06 | Grupos 0-8 + riesgos R1-R6 | ✅ **100 % hecho** (Flutter 3.44.4, CI de Flutter) | **Descartado** entero. Su checklist por grupo era una plantilla, no tareas abiertas |
| `PLAN_MEJORAS_2.md` (v2) | 2026-07-07 | Fases 1-4 (24 ítems) | ✅ 24/24 hechos (la 2.3, en la Fase 4 del plan de desarrollo) | [[Plan de mejoras v2 (pendiente)]]: validación de juegos, E2E y presupuesto |
| `PLAN_WIDGET.md` | 2026-07-07 | Fases 1-4 + diseños D1-D5 | ✅ todo salvo 4.4 | [[Plan del widget Android (pendiente)]]: pruebas manuales |

## Cómo se verificó (evidencia en el código)

### Plan v1
| Ítem | Verificación | ✓ |
|---|---|---|
| 1.1 Rachas que no subían | `addEvent` lee el `lastPoop` previo + `calculateIncrementalStreak` | ✅ |
| 1.2 Reglas | `firestore.rules` sincronizado con el cliente | ✅ |
| 1.3 Fotos del chat | Subida a `chat_images/{uid}/…` + URL en `metadata.imagePath` | ✅ |
| 1.4 Push | `functions/index.js` con 4 triggers + `PushNotificationService` | ✅ |
| 2.1 Descarga de toda la colección `events` | `AchievementStats` + `achStats` en el batch | ✅ |
| 2.2 Guardado offline | `addEvent` optimista (`waitForServerAck: false`) | ✅ |
| 2.3 / 2.4 Audio y cronómetro en segundo plano | `didChangeAppLifecycleState` en `juanito_mode_screen` y en `tracker_screen` | ✅ |
| 2.5 GPS en cada arranque | `_getLastKnownLocation` + posición fresca solo al guardar | ✅ |
| 2.6 Stats sin límite | `getAllEvents(limit: 2000)` | ✅ |
| 3.1 Fallback de ubicación por IP | `ipwho.is` | ✅ (retirado el 2026-12-23 por la política de Google Play) |
| 3.2 Conectividad | `ConnectivityService` + `_OfflineBanner` | ✅ |
| 3.3 "Escribiendo" pegado | Filtro de 8 s + tick de 3 s | ✅ |
| 3.4 Robustez del widget | Timeouts + notificación de resultado | ✅ |
| Fase 4 de limpieza | `_isNearBottom` existe; `isFirstUser` y `scheduleLocalReminder` eliminados | ✅ |
| 5.1 Dependencias | `pubspec` con Firebase 4/6/16/13, flutter_map 8.3; R1 `updateEmail` eliminado; R3 `SharePlus.instance`; R6 `CsvEncoder`; CI con Flutter 3.44.4 y sin Flet | ✅ |

### Plan v2
| Ítem | Verificación | ✓ |
|---|---|---|
| 1.1 Autodestrucción | Callable `deleteMyAccount` + `deleteMyAccountRemote` | ✅ |
| 1.2 ID fantasma | `addEvent` devuelve `persistedEvent` (y hay test) | ✅ |
| 1.3 Backup que corrompía | `getUserEvents` + IDs nuevos + recálculo | ✅ |
| 2.1 Ranking | `getRanking` mapea rachas, título y foto | ✅ |
| 2.2 Duelos | `duelTargetScore = 5`, `finishedAt`, 48 h (y hay test) | ✅ |
| 2.3 Whitelist | En la revisión: `signUp` no consultaba `authorized_emails`. Hecho en la Fase 4 del plan de desarrollo: la función `checkWhitelist` la aplica en el servidor | ✅ (sin desplegar) |
| 2.4 Push tras cerrar sesión | `unregisterDeviceForUser` se llama 2 veces en el perfil | ✅ |
| 3.1 Streams en `build` | 5 `late final Stream` | ✅ |
| 3.2 `changeEmail` | Solo `verifyBeforeUpdateEmail` + `syncEmailWithFirestore` | ✅ |
| 3.3 Economía | Transacciones en `buySkin` y `buyPowerupTransaction` | ✅ |
| 3.4 Admin por nombre | Ningún email ni nombre "hardcodeado" en el perfil | ✅ |
| 3.5 Divergencias mock | Filtros por usuario y `limit` en mock | ✅ |
| 3.6 Contraseña fija | `kkpenco2026` ya no aparece en `lib/` | ✅ |
| 4.1-4.9 Minijuegos | `EmojiSprites`, `SpriteCache`, `AudioPool`, `ui.Picture` en fondos, música local, sin mojibake | ✅ (falta validar en un dispositivo) |

### Plan del widget
| Ítem | Verificación | ✓ |
|---|---|---|
| 1.1-1.3 Robustez | Notificaciones de éxito/offline/sin sesión, `shouldIgnoreQuickTap`, `id: ''` | ✅ |
| 2.1-2.2 Datos | `WidgetDataService` + `lastStatus` | ✅ |
| D1-D5 | 5 providers en Kotlin + manifest | ✅ |
| 4.1 Selector | `previewLayout` en 5/5 `*_widget_info.xml` | ✅ |
| 4.2 Tema claro/oscuro | `values-night/colors.xml` | ✅ |
| 4.3 Resize | `resizeMode` en 5/5 | ✅ |
| 4.4 Pruebas manuales | — | ❌ **pendiente** |

## Pendientes que no estaban en los planes
Salen de la memoria de sesiones anteriores y de la revisión de hoy:
- [ ] Comprobar en el móvil con **ROM custom** que el plan B de Google (navegador a los ~12 s) completa el login. Ver [[Configuración Android y firma]].
- [x] Borrar la rama `fase5-deps` (local y `origin`).
- [ ] *(Opcional)* Regenerar los iconos de launcher (no se hizo en la Fase 5).
- Los **hallazgos nuevos** de la revisión (cuentas de Google sin borrado, racha vieja, etc.) están en [[Pendientes, riesgos y hallazgos]]; casi todos se resolvieron en las fases 3-7.

## Lo que no hay que tocar (sacado de los planes v1 y v2)
- 60 Hz forzados en Android y persistencia offline de Firestore.
- Historial paginado (`getEventsPaged`) e `IndexedStack` con pestañas lazy.
- `addEvent`: escritura optimista + logros por contadores agregados en un solo batch.
- Reglas de Firestore y Storage *(la versión de HEAD)*: roles, firma de los mensajes de sistema, validación de duelos y límites de tamaño y tipo.
- Functions de push con limpieza de tokens y valores por defecto iguales a los del cliente.
- Cronómetro con reloj de pared, ciclo de vida del audio de Juanito, banner offline y "escribiendo" con tick de frescura.
- En los juegos: el patrón `SpriteRasterizer`, `drawPoop` solo al rasterizar, callbacks cuantizados (`onTimeChanged` por segundo, `onFeverChanged` en pasos del 5 %) y SFX precargados.
- El ranking limitado a 100 docs y la precarga de audios de Flame.

## Recordatorios transversales (siguen vigentes)
- Todo cambio en la capa de datos necesita **las dos implementaciones** (el repositorio de Firestore y el mock). Ver [[Modo simulación (mock)]].
- Las reglas se despliegan aparte: `firebase deploy --only firestore:rules`, en el orden de [[Comandos, build y despliegue]].
