---
tags: [kkpenco, funcionalidad]
aliases: [StatsPanelScreen, Estadísticas]
---
# Panel de estadísticas

`lib/screens/stats_panel_screen.dart` (~1530 líneas). Se abre desde el [[Perfil y gestión de cuenta]], con biometría si está activada.

## Datos
- `DatabaseService.getRecentGroupEvents()`: las 2000 KKs más recientes de **todo el grupo**. Antes no había límite (fix v1 2.6). Desde la Fase 6 salen de una caché en memoria de 10 minutos compartida con el [[Mapa de calor y conquista mundial]] (REN-3).
- `DatabaseService.getMonthlyStats(uid)`: la evolución mensual de un usuario, leída de `users/{uid}/monthly_stats` (Fase 7, `7e51c9d`). Es una lectura por usuario y cubre **todo** su historial, sin el límite de 2000 de la caché.
- Los cálculos derivados se hacen en memoria (`_calculateDerivedStats`) y hay un **selector de año** (`_onYearChanged`).

## Bloques de la pantalla
| Bloque | Contenido |
|---|---|
| Estadísticas generales | Totales del grupo (KKs, peso, tiempo…) |
| Récords | Tarjetas de récords (por ejemplo, la KK más pesada o la más larga) |
| Gráfico de consistencias | Reparto por tipo, con leyenda y porcentajes |
| Ranking de usuarios | Clasificación dentro del panel |
| Detalle por usuario | Un desplegable para ver las métricas de un miembro, con su **evolución mensual**: 12 barras (el año elegido o los últimos 12 meses), etiqueta en el mes más alto y tooltip al tocar (`lib/widgets/monthly_evolution_chart.dart`) |
| **Exportar a Excel** | Genera un `.xlsx` (paquete `excel`) y lo comparte con `share_plus` |

> [!note]
> Los datos del panel los puede leer **cualquier usuario autenticado** (las reglas permiten leer `events`). La biometría es una comodidad, no una barrera de seguridad. Por eso se quitó la antigua contraseña fija.

Relacionado: [[Mapa de calor y conquista mundial]] · [[Modelo de datos Firestore]].
