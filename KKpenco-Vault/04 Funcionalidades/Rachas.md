---
tags: [kkpenco, funcionalidad]
aliases: [Racha, Streak, currentStreak]
---
# Rachas

Una **racha** es el número de **días naturales consecutivos** con al menos una KK. Se guarda en `users/{uid}` como `currentStreak` y `maxStreak`.

## Las funciones (en `KKEvent`, lógica pura y testeada)

### `calculateIncrementalStreak(currentStreak, previousLastPoop, newEventDate)`
Se usa en `addEvent` (Firebase real) dentro del batch:

| Caso | Resultado |
|---|---|
| Primera KK (`previousLastPoop == null`) | 1 |
| El mismo día que la anterior | Se mantiene (si era 0 por datos antiguos, pasa a 1) |
| El día siguiente | +1 |
| Un hueco de más de un día, o una fecha anterior | Se reinicia a 1 |

> [!important] La racha se compara con el `lastPoop` **previo**
> `addEvent` lee el documento **antes** de que el batch sobrescriba `lastPoop`. Este fue el bug 1.1 del plan v1: las rachas no subían nunca con Firebase real.

### `calculateStreak(events)`
Recalcula desde una lista de eventos: fechas únicas ordenadas, contando desde hoy o ayer hacia atrás. Se usa:
- al **borrar** una KK: `deleteEvent` recalcula la racha desde el historial sin esa KK, dentro de la misma transacción que la borra (BUG-4, Fase 3);
- en mock;
- al **restaurar** una copia.

### `calculateMaxStreak(events)`
La racha más larga de un historial. Al restaurar una copia se recalcula entera. Al borrar una KK, `maxStreakAfterDelete` solo la baja si la explicaba esa KK: si el valor guardado es mayor que lo que da el historial (datos que ya no están), se conserva.

### `displayStreak(storedStreak, lastPoop)`
La racha que se **muestra** (BUG-6, Fase 3, `813b9e9`). Si la última KK es de antes de ayer, la racha ya está rota y devuelve 0, aunque el documento guarde otro valor. La usan el ranking, el perfil (`getUserStreaks`) y los widgets de Android.

## Dónde se ve
- [[Ranking, duelos y empujones]]: la racha de cada usuario, con un botón de **empujón** si alguien está a punto de perderla.
- [[Perfil y gestión de cuenta]]: la racha actual y la máxima.
- Widget **El Vigía**: ver [[Widgets de escritorio]].
- Logros `streak_3`, `streak_7`, `streak_15`, `streak_30` y `streak_50`: ver [[Logros]].

> [!success] Racha "fantasma" (resuelta en la Fase 3)
> `currentStreak` **solo se recalcula al registrar o borrar**: si alguien pasaba varios días sin registrar, el ranking, el perfil y el widget seguían mostrando la racha antigua. Ahora lo que se muestra pasa por `displayStreak`. El valor guardado sigue siendo el antiguo hasta la próxima KK, que lo reinicia a 1.

Tests: `test/streak_logic_test.dart` (7 casos) y `test/data_integrity_test.dart` (racha al borrar y `displayStreak`). Ver [[Tests]].
