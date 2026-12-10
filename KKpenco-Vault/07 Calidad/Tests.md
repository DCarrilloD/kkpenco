---
tags: [kkpenco, calidad, tests]
aliases: [Tests, flutter test]
---
# Tests

`flutter_app/test/`: **6 ficheros, 47 tests**. Todos van en [[Modo simulación (mock)]] (`useMockData = true` en `setUp`), sin Firebase. La CI los ejecuta en cada push a `main`.

| Fichero | Tests | Qué cubre |
|---|---|---|
| `achievement_stats_test.dart` | 17 | `AchievementStats.fold` (peso, horas nocturnas, coordenadas distintas con un máximo de 30, rachas de dificultad, KKs por día, días activos, cambio de año, meses y estaciones, `worker_of_the_month`), `evaluateUnlockedAchievements` (no repite logros, umbrales, valores externos) y `toMap`/`fromMap` |
| `admin_logic_test.dart` | 10 | Rol admin en mock, whitelist, permisos de borrado de KKs (dueño, 5 minutos, admin), borrado de mensajes por un admin, perfil mock, logros anuales y de larga duración, Poop Invaders y fórmula de peso |
| `event_lifecycle_test.dart` | 3 | `addEvent` devuelve un ID real; guardar y luego borrar deja el contador como estaba (v2 1.2); el duelo termina a los 5 puntos (v2 2.2) |
| `streak_logic_test.dart` | 7 | `calculateIncrementalStreak`: primera KK, mismo día, dato antiguo con 0, día siguiente, hueco, fecha anterior y días consecutivos |
| `widget_quick_tap_test.dart` | 9 | `shouldIgnoreQuickTap` y `mojonaTapConfirms` (ventanas y reloj que retrocede) |
| `widget_test.dart` | 1 | Smoke test de la app |

## Qué NO está cubierto
- La **rama Firestore** de los servicios: no hay emulador de Firebase en los tests.
- Las **reglas de seguridad**: no hay tests con `@firebase/rules-unit-testing`.
- Las **Cloud Functions**.
- Las **pantallas**, más allá del smoke test.
- Los **minijuegos** (Flame).
- Los **widgets Android** (RemoteViews): solo se pueden probar a mano. Ver [[Plan del widget Android (pendiente)]].

## Cómo ejecutar
```bash
cd flutter_app
flutter test
flutter test test/streak_logic_test.dart
flutter analyze   # la CI usa --no-fatal-infos
```

> [!tip] Patrón
> La lógica crítica se extrae a **funciones puras** (rachas, `AchievementStats`, el anti-doble-toque) para poder testearla sin Firebase. Conviene seguir haciéndolo.
