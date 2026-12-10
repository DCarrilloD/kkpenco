---
tags: [kkpenco, funcionalidad]
aliases: [StatsPanelScreen, Estadísticas]
---
# Panel de estadísticas

`lib/screens/stats_panel_screen.dart` (1474 líneas). Se abre desde el [[Perfil y gestión de cuenta]], con biometría si está activada.

## Datos
- `DatabaseService.getAllEvents(limit: 2000)`: las 2000 KKs más recientes de **todo el grupo**. Antes no había límite (fix v1 2.6).
- Los cálculos derivados se hacen en memoria (`_calculateDerivedStats`) y hay un **selector de año** (`_onYearChanged`).

## Bloques de la pantalla
| Bloque | Contenido |
|---|---|
| Estadísticas generales | Totales del grupo (KKs, peso, tiempo…) |
| Récords | Tarjetas de récords (por ejemplo, la KK más pesada o la más larga) |
| Gráfico de consistencias | Reparto por tipo, con leyenda y porcentajes |
| Ranking de usuarios | Clasificación dentro del panel |
| Detalle por usuario | Un desplegable para ver las métricas de un miembro |
| **Exportar a Excel** | Genera un `.xlsx` (paquete `excel`) y lo comparte con `share_plus` |

> [!note]
> Los datos del panel los puede leer **cualquier usuario autenticado** (las reglas permiten leer `events`). La biometría es una comodidad, no una barrera de seguridad. Por eso se quitó la antigua contraseña fija.

Relacionado: [[Mapa de calor y conquista mundial]] · [[Modelo de datos Firestore]].
