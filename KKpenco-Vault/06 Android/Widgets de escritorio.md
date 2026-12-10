---
tags: [kkpenco, android, widgets]
aliases: [Widgets, home_widget, interactiveCallback, WidgetDataService]
---
# Widgets de escritorio

Es un **catálogo de 5 widgets** independientes: cada miembro del grupo pone en su escritorio el que prefiera. Usan `home_widget` 0.9.3 y Kotlin en el lado nativo. El plan correspondiente está terminado salvo las pruebas manuales: ver [[Plan del widget Android (pendiente)]].

## Catálogo

| Widget | Provider (Kotlin) | Tamaño | Al tocar |
|---|---|---|---|
| **Express ⚡** | `PoopWidgetProvider` | 4×1 | 4 botones (🐐 Cabra, 💧 Espurruteo, 💩 Normal, 🌋 Jurásica) → `kkpenco://express?consistency=X` (en segundo plano). Abajo, una línea de estado: «Última: 14:32 ✓», «⏳ pendiente de sincronizar» o «🔑 inicia sesión» |
| **La Mojona** | `MojonaWidgetProvider` | 1×1 | `kkpenco://mojona`: el **primer toque arma** el botón (borde ámbar durante 5 s) y el **segundo lo confirma** (registra una Normal). Así se evitan registros por roce |
| **El Vigía** | `VigiaWidgetProvider` | 2×2 | Muestra la racha y los contadores de hoy, del mes y del total. Su botón registra una Normal en segundo plano; tocar el resto abre la app (`open?tab=0`) |
| **El Podio** | `PodioWidgetProvider` | 3×2 | Top 3 del grupo y tu posición. Abre el ranking (`kkpenco://open?tab=1`) |
| **El Trono** | `TronoWidgetProvider` | 2×1 | Abre la app con el **cronómetro ya en marcha** (`kkpenco://open?tab=0&trono=1`) |

> [!warning] No renombrar `PoopWidgetProvider`
> El Express mantiene el nombre de clase original. Si se cambia, **desaparecen los widgets ya colocados** en los escritorios del grupo.

Además: `PoopIconDrawer.kt` dibuja los iconos (bitmaps) que comparten los widgets y `WidgetData.kt` lee los datos. Cada widget tiene su `res/layout/*_widget_layout.xml` y su `res/xml/*_widget_info.xml` (con `previewLayout`, `resizeMode`, `targetCell*` y descripción). Tienen tema claro y oscuro (`values-night/colors.xml`). `updatePeriodMillis` es diario y solo sirve para refrescar el formato de las fechas.

## Registro en segundo plano (isolate)
```mermaid
sequenceDiagram
  participant W as Widget (toque)
  participant R as HomeWidgetBackgroundReceiver
  participant I as interactiveCallback (isolate)
  participant A as FirebaseAuth
  participant D as DatabaseService
  W->>R: kkpenco://express?consistency=normal
  R->>I: arranca el isolate de Dart
  I->>I: Firebase.initializeApp
  I->>I: anti-doble-toque (10 s, lastQuickAddMillis)
  I->>A: currentUser o authStateChanges (timeout 10 s)
  alt sin sesión
    I-->>W: lastStatus = nosession + notificación "Sesión necesaria 🔑"
  else con sesión
    I->>D: addEvent(waitForServerAck: true) con timeout de 12 s
    alt timeout (sin red)
      I-->>W: lastStatus = offline + "Sin conexión 📡" (se sincroniza al abrir la app)
    else OK
      I-->>W: "¡Registro añadido! 💩" + WidgetDataService.refresh()
    end
  end
```
- El código vive en `main.dart`: `interactiveCallback`, `_handleMojonaTap`, `_quickAddFromWidget` y `_showWidgetNotification`. **No puede depender de ningún estado de la app.**
- **Valores fijos** de un registro rápido: Casa, Marrón, dificultad 3, 5 minutos y la nota «Registro rápido desde Escritorio ⚡📱».
- Las funciones puras `shouldIgnoreQuickTap` (ventana de 10 s) y `mojonaTapConfirms` (ventana de 5 s) están testeadas. Ver [[Tests]].

## Canal de datos app → widget: `WidgetDataService`
`refresh()` hace **una sola query** (el top 50 de `users` por `poopCount`, que incluye tu doc) y publica en las SharedPreferences de `home_widget`:

| Clave | Contenido |
|---|---|
| `streak` | `currentStreak` |
| `todayCount`, `monthCount` | Salen de `achStats` (`todayKey`/`todayCount`, `monthCounts`) |
| `totalCount` | `poopCount` |
| `lastPoopMillis` | La última KK |
| `lastStatus` | `ok` / `offline` / `nosession` |
| `rankPosition`, `rankTop` | Tu posición y el top 3 en JSON |
| `mojonaArmedMillis`, `lastQuickAddMillis` | Estado del armado y del anti-doble-toque |

> [!tip] Todo como String
> El canal guarda los `int` de Dart como Integer o Long según el tamaño, y un `getInt`/`getLong` equivocado en Kotlin revienta. Con `getString` no hay ambigüedad.

Se llama al abrir la app, al registrar (tracker e isolate) y al borrar. En mock, web o fuera de Android no hace nada.

> [!bug] Racha desactualizada
> `streak` copia el `currentStreak` guardado, que no se recalcula hasta la siguiente KK. Ver [[Rachas]].
