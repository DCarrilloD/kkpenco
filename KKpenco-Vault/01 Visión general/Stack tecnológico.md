---
tags: [kkpenco, stack]
aliases: [Dependencias, Tecnologías]
---
# Stack tecnológico

## Núcleo
- **Flutter 3.44.4** (fijado en la CI) · **Dart** `^3.12.0` (el `pubspec` exige Flutter `>=3.44.0`)
- **Firebase** (proyecto `kkpenco-app-2026`, plan **Blaze**): Auth, Firestore, Storage, Cloud Messaging, Cloud Functions, App Check y Crashlytics
- **Flame 1.38** para los minijuegos. Ver [[Arquitectura de los minijuegos]]
- **Kotlin** para los widgets nativos de Android (plugin de Kotlin 2.3.20, AGP 8.11, Gradle 8.14, Java 17). Ver [[Widgets de escritorio]]
- **Node 22** + `firebase-functions` 7.2.5 + `firebase-admin` para las [[Cloud Functions]]

## Dependencias de Flutter (`pubspec.yaml`)

| Grupo | Paquetes | Uso |
|---|---|---|
| Firebase | `firebase_core` 5.3, `firebase_auth` 7.2, `cloud_firestore` 7.3, `cloud_functions` 7.2, `firebase_messaging` 17.2, `firebase_storage` 14.2, `firebase_app_check` 0.5, `firebase_crashlytics` 6.2 | Backend completo (BoM 35 de Android, PR 7.7) |
| Autenticación | `google_sign_in` 7.2, `local_auth` 3 | Login con Google; biometría para el panel de stats |
| Juegos y audio | `flame` 1.38, `flame_audio` 2.12, `audioplayers` 6.8 | Minijuegos, música Zen y efectos de sonido |
| Mapas y ubicación | `flutter_map` 8.4, `latlong2` 0.10, `geolocator` 14 | Mapa de calor y GPS de cada KK |
| Android nativo | `home_widget` 0.9.4, `flutter_local_notifications` 22, `flutter_displaymode` 0.7 | Widgets, notificaciones locales y forzar 60 Hz |
| Ficheros | `csv` 8, `excel` 4, `file_picker` 11, `share_plus` 12, `path_provider`, `image_picker` | Exportar/importar y fotos del chat |
| UI | `google_fonts` 8 (fuente **Outfit**), `cached_network_image` | Tema oscuro, avatares y fotos |
| Utilidades | `shared_preferences` 2.5, `connectivity_plus` 7, `url_launcher`, `http` 1.7, `intl` 0.20 | Preferencias, banner offline, enlaces y fechas |
| Desarrollo | `flutter_lints` 6, `flutter_launcher_icons` 0.14 | Lint y generación de iconos |

No hay librería de estado: `flutter_riverpod` (declarado pero dormido) y `window_manager` se quitaron en la Fase 7 (PR 7.1).

> [!tip] Lo que no se subió en el PR 7.7 (y por qué)
> - `flutter_local_notifications` 23: exige AGP 9.1 y `compileSdk` 37.
> - `home_widget` 0.11: cambia cómo llega el lanzamiento desde el widget (`initiallyLaunchedFromHomeWidget`, `widgetClicked`).
> - `file_picker` 13 y `share_plus` 13: van **acoplados por `win32`** (5 frente a 6) y cambian de API (`pickFiles` devuelve una lista). Hay que subirlos juntos.
> - `cached_network_image` 4 y `google_fonts` 9: no resuelven con el resto de restricciones.
> - En `firebase_messaging` 17, `getToken`, `onTokenRefresh` y `deleteToken` están obsoletos. Pasar a la API nueva da el FID en vez del token FCM y obliga a cambiar también `functions/index.js`. Es deuda anotada.

## Servicios externos (fuera de Firebase)
| Servicio | Dónde | Para qué |
|---|---|---|
| **Nominatim** (OpenStreetMap) | `heatmap_screen.dart` | Geocodificación inversa de coordenadas a país (con caché en SharedPreferences y User-Agent propio) |
| **ipwho.is** | `tracker_screen.dart` | Ubicación aproximada por IP cuando falla el GPS |
| **Google Maps** (URL) | `tracker_screen.dart` | Abrir la ubicación de una KK |
| **CARTO** (teselas Dark Matter) | `heatmap_screen.dart` | Capa base del mapa; necesita API key (`CARTO_API_KEY`) |

## Tema visual
`lib/theme/app_theme.dart`: tema **oscuro** con fondo negro `#000000`, tarjetas `#181818`, color primario marrón y acento `amberAccent`. Fuente Outfit. Ver [[Arranque y navegación]].
