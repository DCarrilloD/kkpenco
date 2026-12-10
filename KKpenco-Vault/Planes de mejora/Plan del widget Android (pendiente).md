---
tags: [kkpenco, planes, pendiente, android]
aliases: [Plan widget, PLAN_WIDGET]
---
# Plan del widget Android: lo que queda pendiente

> Origen: `PLAN_WIDGET.md` (auditoría del 2026-07-07 sobre v5.3.0+12, cerrada el mismo día en el commit `01ad7ba`). **Todo está hecho salvo la 4.4**, y se ha verificado en el código: 5 providers, `previewLayout` y `resizeMode` en los 5 XML, `values-night` y `WidgetDataService`. Resumen en [[Resumen y estado de los planes]]. Cómo funcionan los widgets: [[Widgets de escritorio]].

---

## [ ] 4.4 Pruebas manuales en un Android real
No hay forma razonable de testear RemoteViews automáticamente. Checklist **por diseño**:

| Prueba | Express (4×1) | La Mojona (1×1) | El Vigía (2×2) | El Podio (3×2) | El Trono (2×1) |
|---|---|---|---|---|---|
| Se coloca desde el selector y la vista previa es correcta | [ ] | [ ] | [ ] | [ ] | [ ] |
| Toque **con red**: registra, avisa y refresca | [ ] | [ ] | [ ] | n/a | n/a |
| Toque **sin red**: muestra "⏳ pendiente" y sincroniza al abrir la app | [ ] | [ ] | [ ] | n/a | n/a |
| **Doble toque** rápido: un solo registro | [ ] | [ ] (armado en dos toques) | [ ] | n/a | n/a |
| **Sesión cerrada**: aviso "🔑 inicia sesión" | [ ] | [ ] | [ ] | n/a | n/a |
| El deep link abre la pestaña correcta | n/a | n/a | [ ] (Tracker) | [ ] (Ranking) | [ ] (cronómetro en marcha) |
| Los datos se ven bien (racha, contadores, top 3, posición) | [ ] línea de estado | n/a | [ ] | [ ] | n/a |
| **Resize** sin recortes | [ ] | [ ] | [ ] | [ ] | [ ] |
| Tema **claro** y **oscuro** | [ ] | [ ] | [ ] | [ ] | [ ] |
| **Reinicio del launcher**: los bitmaps se regeneran en `onUpdate` | [ ] | [ ] | [ ] | [ ] | [ ] |

> [!bug] Probar también
> La **racha del Vigía** después de varios días sin registrar: hoy muestra el valor viejo (ver [[Rachas]]).

---

## [ ] Opcional (no comprometido en el plan)
- **Material You real** (colores dinámicos en Android 12+ con `@android:color/system_*`). El plan lo dejaba como "solo si apetece".

---

## Notas que siguen vigentes
- **Mock/Windows:** todo el código de los widgets va detrás de `TargetPlatform.android` o está en Kotlin. `WidgetDataService` no hace nada en mock, así que Windows y los tests no se enteran.
- **Batería:** nada de `updatePeriodMillis` agresivo. Los providers solo se repintan cuando la app escribe datos, y los bitmaps se dibujan solo en `onUpdate`.
- **No renombrar `PoopWidgetProvider`** (el Express): eliminaría los widgets ya colocados en los escritorios del grupo.
