---
tags: [kkpenco, funcionalidad, mapa]
aliases: [HeatmapScreen, Mapa, Conquista mundial]
---
# Mapa de calor y conquista mundial

`lib/screens/heatmap_screen.dart` (~1015 líneas). Se abre desde el [[Ranking, duelos y empujones]].

## Datos
- `getRecentGroupEvents()`: las 2000 KKs más recientes del grupo, filtrando las que tienen coordenadas. Viene de una **caché en memoria de 10 minutos** compartida con el [[Panel de estadísticas]] (REN-3, Fase 6): antes cada apertura leía 1500-2000 docs. Registrar o borrar una KK la invalida, y el botón de refrescar del mapa la salta.
- Las coordenadas están redondeadas a ~1 km (SEG-4, Fase 4), así que el mapa ya no delata casas ni trabajos.
- Mapa con `flutter_map` 8 y teselas de **CARTO** (estilo Dark Matter, con datos de OpenStreetMap). Desde el 2026-09-25 CARTO exige una API key: se pasa al compilar, ver [[Comandos, build y despliegue]]. Es gratis para uso no comercial hasta 5 millones de teselas al mes, y obliga a mostrar el crédito «© OpenStreetMap contributors, © CARTO», que va arriba a la derecha en los dos mapas.

## Pestaña 1: mapa de calor local y territorios
- Muestra la densidad de KKs del grupo.
- **Territorios (`TerritoryZone`)**: las KKs se agrupan por zona y, en cada una, quien más tiene es el **"Señor del Trono"**. Dominar al menos una zona desbloquea `conqueror` ("Mi Propio Imperio").

## Pestaña 2: conquista mundial
- **Geocodificación inversa con Nominatim** (`nominatim.openstreetmap.org/reverse`) para saber el país de cada coordenada:
  - con **caché** en `SharedPreferences` (`país|código`) para no repetir peticiones;
  - con la cabecera `User-Agent: kkpenco_app_v1`, como exige la política de uso de Nominatim;
  - **espaciado**: un `RateLimiter` (`lib/utils`) da un turno cada 1,1 s, también con cargas simultáneas, y cada petición tiene un timeout de 8 s. Si se cierra la pantalla mientras espera turno, la petición no se lanza (REN-3, Fase 6).
- **`CountryConquest`**: el ranking de cada país y quién es el "conquistador nacional".
- Logros:
  - `conquistador_internacional`: KKs en 2 países o más;
  - `poop_colonizer`: en 3 países o más;
  - `world_leader`: ser el líder de algún país.

> [!tip] Nominatim
> Su política permite como máximo **1 petición por segundo** y prohíbe el uso intensivo. La caché local y el `RateLimiter` la cumplen.

Relacionado: [[Logros]] · [[Tracker]] (de dónde salen las coordenadas).
