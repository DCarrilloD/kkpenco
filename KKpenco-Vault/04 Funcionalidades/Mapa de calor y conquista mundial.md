---
tags: [kkpenco, funcionalidad, mapa]
aliases: [HeatmapScreen, Mapa, Conquista mundial]
---
# Mapa de calor y conquista mundial

`lib/screens/heatmap_screen.dart` (987 líneas). Se abre desde el [[Ranking, duelos y empujones]].

## Datos
- `getAllEvents(limit: 1500)` del grupo, filtrando las KKs que tienen coordenadas.
- Mapa con `flutter_map` 8 y teselas de OpenStreetMap.

## Pestaña 1: mapa de calor local y territorios
- Muestra la densidad de KKs del grupo.
- **Territorios (`TerritoryZone`)**: las KKs se agrupan por zona y, en cada una, quien más tiene es el **"Señor del Trono"**. Dominar al menos una zona desbloquea `conqueror` ("Mi Propio Imperio").

## Pestaña 2: conquista mundial
- **Geocodificación inversa con Nominatim** (`nominatim.openstreetmap.org/reverse`) para saber el país de cada coordenada:
  - con **caché** en `SharedPreferences` (`país|código`) para no repetir peticiones;
  - con la cabecera `User-Agent: kkpenco_app_v1`, como exige la política de uso de Nominatim.
- **`CountryConquest`**: el ranking de cada país y quién es el "conquistador nacional".
- Logros:
  - `conquistador_internacional`: KKs en 2 países o más;
  - `poop_colonizer`: en 3 países o más;
  - `world_leader`: ser el líder de algún país.

> [!tip] Nominatim
> Su política permite como máximo **1 petición por segundo** y prohíbe el uso intensivo. La caché local reduce mucho el volumen, pero con muchas coordenadas nuevas a la vez conviene mantener las peticiones en serie.

Relacionado: [[Logros]] · [[Tracker]] (de dónde salen las coordenadas).
