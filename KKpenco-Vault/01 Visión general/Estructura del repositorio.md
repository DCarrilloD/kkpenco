---
tags: [kkpenco, estructura]
aliases: [Carpetas, Árbol del repo]
---
# Estructura del repositorio

El proyecto Flutter está en **`flutter_app/`**. Todos los comandos se ejecutan desde ahí (ver [[Comandos, build y despliegue]]).

```text
KKpenco/
├── CLAUDE.md                     # guía para agentes (parte está desactualizada, ver hallazgos)
├── KKpenco-Vault/                # ← este vault de Obsidian
├── .github/workflows/build.yml   # CI: analyze → test → build apk
├── .agents/skills/               # skills para agentes (Firebase auth/firestore, auditor de reglas…)
├── kkpenco-5.x.x+N.aab           # bundles de release para Play (ignorados por git)
├── recursos/                     # imágenes de marca, icono de Play (sin trackear)
├── Skill/                        # Claude-Code-Game-Studios (sin trackear, ajeno a la app)
└── flutter_app/
    ├── pubspec.yaml              # versión 5.4.4+17
    ├── lib/
    │   ├── main.dart             # arranque, AuthWrapper, navegación, callback de widgets
    │   ├── firebase_options.dart # config FlutterFire (android + web)
    │   ├── models/               # event, achievement, achievement_stats, app_user, chat_message
    │   ├── services/             # auth, database, push, connectivity, widget_data
    │   ├── providers/            # auth_provider.dart (Riverpod, sin usar)
    │   ├── screens/              # 13 pantallas + juanito_mode/
    │   │   └── juanito_mode/     # wrappers de juegos, host, overlay, componentes compartidos
    │   │       └── flame_games/  # los 4 FlameGame + sprite_rasterizer
    │   ├── theme/app_theme.dart
    │   └── widgets/              # responsive_layout, shimmer_loading
    ├── test/                     # 6 ficheros, 47 tests
    ├── functions/                # Cloud Functions (index.js)
    ├── android/                  # Kotlin (widgets), layouts XML, firma
    ├── windows/ · web/
    ├── assets/                   # images/, games/, audio/ (2 mp3 + 5 wav)
    ├── firestore.rules · firestore.indexes.json · storage.rules
    └── firebase.json · .firebaserc
```

## Ficheros más grandes (líneas)

| Fichero | Líneas | Nota |
|---|---|---|
| `lib/services/database_service.dart` | 2496 | [[DatabaseService]] |
| `lib/screens/profile_screen.dart` | 1566 | [[Perfil y gestión de cuenta]] |
| `lib/screens/stats_panel_screen.dart` | 1474 | [[Panel de estadísticas]] |
| `lib/screens/juanito_mode_screen.dart` | 1454 | [[Modo Juanito]] |
| `lib/screens/tracker_screen.dart` | 1430 | [[Tracker]] |
| `lib/screens/juanito_mode/flame_games/flame_poop_invaders.dart` | 1090 | [[Poop Invaders]] |
| `lib/screens/heatmap_screen.dart` | 987 | [[Mapa de calor y conquista mundial]] |
| `lib/screens/chat_screen.dart` | 736 | [[Chat COS]] |
| `lib/screens/juanito_mode/shared_game_components.dart` | 702 | [[Arquitectura de los minijuegos]] |
| `lib/screens/achievements_screen.dart` | 676 | [[Logros]] |
| `lib/models/achievement.dart` | 642 | [[Logros]] |
| `lib/main.dart` | 630 | [[Arranque y navegación]] |

## Pantallas (`lib/screens/`)
| Pantalla | Cómo se llega |
|---|---|
| `login_screen.dart` | Sin sesión (desde `AuthWrapper`) |
| `tracker_screen.dart` | Pestaña 0 |
| `ranking_screen.dart` | Pestaña 1 |
| `chat_screen.dart` | Pestaña 2 |
| `profile_screen.dart` | Pestaña 3 |
| `juanito_mode_screen.dart` | Botón "Modo Juanito" del tracker |
| `heatmap_screen.dart` | Desde el ranking |
| `achievements_screen.dart`, `notification_settings_screen.dart`, `admin_panel_screen.dart`, `stats_panel_screen.dart` | Desde el perfil |
| `biometric_simulation_dialog.dart` | Diálogo que simula la biometría en mock |

## Nativo Android (`android/app/src/main/`)
- `kotlin/com/kkpenco/app/`: `MainActivity`, 5 `*WidgetProvider.kt`, `PoopIconDrawer.kt` y `WidgetData.kt`
- `res/layout/*_widget_layout.xml` y `res/xml/*_widget_info.xml`: uno por widget
- `res/values-night/`: tema oscuro de los widgets

Más detalle en [[Widgets de escritorio]] y [[Configuración Android y firma]].
