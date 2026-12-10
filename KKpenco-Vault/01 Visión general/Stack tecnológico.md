---
tags: [kkpenco, stack]
aliases: [Dependencias, Tecnologías]
---
# Stack tecnológico

## Núcleo
- **Flutter 3.44.4** (fijado en la CI) · **Dart** `>=3.0.0 <4.0.0`
- **Firebase** (proyecto `kkpenco-app-2026`, plan **Blaze**): Auth, Firestore, Storage, Cloud Messaging y Cloud Functions
- **Flame 1.37** para los minijuegos. Ver [[Arquitectura de los minijuegos]]
- **Kotlin** para los widgets nativos de Android. Ver [[Widgets de escritorio]]
- **Node 22** + `firebase-functions` 7.2.5 + `firebase-admin` para las [[Cloud Functions]]

## Dependencias de Flutter (`pubspec.yaml`)

| Grupo | Paquetes | Uso |
|---|---|---|
| Firebase | `firebase_core` 4, `firebase_auth` 6, `cloud_firestore` 6, `cloud_functions` 6, `firebase_messaging` 16, `firebase_storage` 13 | Backend completo |
| Autenticación | `google_sign_in` 7.2, `local_auth` 3 | Login con Google; biometría para el panel de stats |
| Juegos y audio | `flame` 1.37, `flame_audio` 2.12, `audioplayers` 6.7 | Minijuegos, música Zen y efectos de sonido |
| Mapas y ubicación | `flutter_map` 8.3, `latlong2` 0.10, `geolocator` 14 | Mapa de calor y GPS de cada KK |
| Android nativo | `home_widget` 0.9.3, `flutter_local_notifications` 22, `flutter_displaymode` 0.7 | Widgets, notificaciones locales y forzar 60 Hz |
| Ficheros | `csv` 8, `excel` 4, `file_picker` 11, `share_plus` 12, `path_provider`, `image_picker` | Exportar/importar y fotos del chat |
| UI | `google_fonts` 8 (fuente **Outfit**), `cached_network_image` | Tema oscuro, avatares y fotos |
| Utilidades | `shared_preferences`, `connectivity_plus` 7, `url_launcher`, `http`, `intl` 0.20, `window_manager` | Preferencias, banner offline, enlaces y fechas |
| Estado | `flutter_riverpod` 3.3 | ⚠️ **Declarado pero dormido**: no hay `ProviderScope`. Ver [[Arranque y navegación]] |
| Desarrollo | `flutter_lints` 6, `flutter_launcher_icons` 0.14 | Lint y generación de iconos |

> [!tip] Acoplamiento conocido
> `share_plus` 12 y `file_picker` 11 van **acoplados por `win32`**: `share_plus` 13 exigiría `file_picker` 12-beta. No subirlos por separado.

## Servicios externos (fuera de Firebase)
| Servicio | Dónde | Para qué |
|---|---|---|
| **Nominatim** (OpenStreetMap) | `heatmap_screen.dart` | Geocodificación inversa de coordenadas a país (con caché en SharedPreferences y User-Agent propio) |
| **ipwho.is** | `tracker_screen.dart` | Ubicación aproximada por IP cuando falla el GPS |
| **Google Maps** (URL) | `tracker_screen.dart` | Abrir la ubicación de una KK |
| Teselas de OSM | `heatmap_screen.dart` | Capa base del mapa |

## Tema visual
`lib/theme/app_theme.dart`: tema **oscuro** con fondo negro `#000000`, tarjetas `#181818`, color primario marrón y acento `amberAccent`. Fuente Outfit. Ver [[Arranque y navegación]].
