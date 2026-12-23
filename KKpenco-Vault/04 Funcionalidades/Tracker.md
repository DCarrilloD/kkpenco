---
tags: [kkpenco, funcionalidad]
aliases: [TrackerScreen, Registrar KK, Historial]
---
# Tracker

`lib/screens/tracker_screen.dart` (~1520 líneas). Es la pestaña 0 y la pantalla principal.

## Qué se registra
- **Consistencia**: 4 tarjetas grandes (Normal, Jurásica, Espurruteo, Cabra). Ver [[KKEvent y fórmula de peso]].
- **Ubicación**: Casa, Trabajo, Baño Público, Naturaleza o Visita.
- **Duración**: el **cronómetro** (`_stopwatchSeconds`) si se usó; si no, un slider de **1 a 60 minutos**. El [[Modo Juanito]] también devuelve la duración de la sesión.
- **Color**: seis botones de color (Marrón por defecto).
- **Dificultad**: de 1 a 5 (3 por defecto). Desde 4 avisa de que da +5 kcoins.
- **Notas**: texto libre, como mucho 300 caracteres. Más de 20 caracteres dan +5 kcoins.
- **GPS**: `latitude`/`longitude` (+10 kcoins), redondeados a ~1 km al guardar (SEG-4).

El color y la dificultad estuvieron fijos (Marrón y 3) hasta la Fase 5 (BUG-8, `263457a`): los logros `poop_rainbow`, `perfect_attendance` y `hard_worker` eran imposibles. Al guardar, todo vuelve a los valores por defecto. El widget de inicio sigue registrando con los valores por defecto. Recompensa base: 15 kcoins (`KKEvent.kcoinsReward`).

## Guardar (`_saveEvent`)
1. Con la autolocalización activada, pide una **posición fresca** justo en ese momento, no al arrancar (fix v1 2.5).
2. Construye el `KKEvent` (`id: ''`) y llama a `DatabaseService.addEvent`, que devuelve el evento con su **ID real**.
3. Lo inserta en la lista local, da una vibración (`HapticFeedback.mediumImpact`) y refresca los widgets.
4. La escritura es **optimista**: con la persistencia offline no se espera al servidor, así que se puede guardar sin red. Ver [[Arquitectura general]].

## Ubicación
- El GPS pasa por `LocationService` (`lastKnown`, `fresh` y `current`). En el modo simulado devuelve una posición de ejemplo cerca de Madrid Río; la pantalla no sabe si está en mock. Ver [[Modo simulación (mock)]].
- Al arrancar usa la **última ubicación conocida**, que es barata (`_getLastKnownLocation`).
- Si falla el GPS o se deniega el permiso, la KK se queda **sin ubicación** y se muestra el motivo. El plan B por IP (ipwho.is) se quitó el 2026-12-23: situaba a quien había dicho que no, y Google Play no lo permite.
- Desde el historial se puede abrir la ubicación en Google Maps.
- La preferencia de autolocalización se puede cambiar desde el tracker y desde el perfil.

## Cronómetro y El Trono
- El cronómetro usa el **reloj de pared** y se resincroniza con `didChangeAppLifecycleState`, así que no pierde tiempo en segundo plano (fix v1 2.4).
- Los segundos viven en un `ValueNotifier<int>` y solo se reconstruye el botón del cronómetro; antes cada segundo reconstruía la pantalla entera (REN-1, Fase 6).
- `TrackerScreen.tronoStartRequest` (un `ValueNotifier<int?>` estático) recibe el instante de inicio desde el widget **El Trono**. Ver [[Widgets de escritorio]].

## Historial
- Paginado de **15 en 15** con `getEventsPaged` (cursor = `DocumentSnapshot`) y scroll infinito.
- Es un `CustomScrollView`: el formulario va en un `SliverToBoxAdapter` y el historial en un `SliverList.builder`, que solo monta las tarjetas visibles (REN-1, Fase 6).
- Cada KK permite:
  - **Borrarla** en los primeros **5 minutos** (un admin puede siempre). Lo aplican el cliente y las reglas.
  - **Compartirla en el COS** (`share_poop`): +10 kcoins y el logro `socializer`. Ver [[Chat COS]].
  - Ver su ubicación en el mapa.
- Hay un modal informativo (`_showInfoModal`) que explica las consistencias y el sistema.

## Botones destacados
- **Guardar KK**.
- **Modo Juanito**: abre [[Modo Juanito]] y, al volver, recibe la duración (entre 1 y 60 minutos).

Relacionado: [[Rachas]] · [[Logros]] · [[Kakadólares y tienda]].
