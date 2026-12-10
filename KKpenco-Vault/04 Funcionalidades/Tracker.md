---
tags: [kkpenco, funcionalidad]
aliases: [TrackerScreen, Registrar KK, Historial]
---
# Tracker

`lib/screens/tracker_screen.dart` (1430 líneas). Es la pestaña 0 y la pantalla principal.

## Qué se registra
- **Consistencia**: 4 tarjetas grandes (Normal, Jurásica, Espurruteo, Cabra). Ver [[KKEvent y fórmula de peso]].
- **Ubicación**: Casa, Trabajo, Baño Público, Naturaleza o Visita.
- **Duración**: el **cronómetro** (`_stopwatchSeconds`) si se usó; si no, un slider de **1 a 60 minutos**. El [[Modo Juanito]] también devuelve la duración de la sesión.
- **Notas**: texto libre. Más de 20 caracteres dan +5 kcoins.
- **GPS**: `latitude`/`longitude` (+10 kcoins).
- **Fijos en el código**: `color = PoopColor.cafe` (Marrón) y `difficulty = 3`. La UI **no deja elegirlos**. Ver [[Pendientes, riesgos y hallazgos]].

## Guardar (`_saveEvent`)
1. Con la autolocalización activada (y fuera de mock), pide una **posición fresca** justo en ese momento, no al arrancar (fix v1 2.5).
2. Construye el `KKEvent` (`id: ''`) y llama a `DatabaseService.addEvent`, que devuelve el evento con su **ID real**.
3. Lo inserta en la lista local, da una vibración (`HapticFeedback.mediumImpact`) y refresca los widgets.
4. La escritura es **optimista**: con la persistencia offline no se espera al servidor, así que se puede guardar sin red. Ver [[Arquitectura general]].

## Ubicación
- Al arrancar usa la **última ubicación conocida**, que es barata (`_getLastKnownLocation`).
- Si falla el GPS, se aproxima por IP con **ipwho.is**.
- Desde el historial se puede abrir la ubicación en Google Maps.
- La preferencia de autolocalización se puede cambiar desde el tracker y desde el perfil.

## Cronómetro y El Trono
- El cronómetro usa el **reloj de pared** y se resincroniza con `didChangeAppLifecycleState`, así que no pierde tiempo en segundo plano (fix v1 2.4).
- `TrackerScreen.tronoStartRequest` (un `ValueNotifier<int?>` estático) recibe el instante de inicio desde el widget **El Trono**. Ver [[Widgets de escritorio]].

## Historial
- Paginado de **15 en 15** con `getEventsPaged` (cursor = `DocumentSnapshot`) y scroll infinito.
- Cada KK permite:
  - **Borrarla** en los primeros **5 minutos** (un admin puede siempre). Lo aplican el cliente y las reglas.
  - **Compartirla en el COS** (`share_poop`): +10 kcoins y el logro `socializer`. Ver [[Chat COS]].
  - Ver su ubicación en el mapa.
- Hay un modal informativo (`_showInfoModal`) que explica las consistencias y el sistema.

## Botones destacados
- **Guardar KK**.
- **Modo Juanito**: abre [[Modo Juanito]] y, al volver, recibe la duración (entre 1 y 60 minutos).

Relacionado: [[Rachas]] · [[Logros]] · [[Kakadólares y tienda]].
