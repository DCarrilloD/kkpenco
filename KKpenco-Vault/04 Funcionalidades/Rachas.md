---
tags: [kkpenco, funcionalidad]
aliases: [Racha, Streak, currentStreak]
---
# Rachas

Una **racha** es el número de **días naturales consecutivos** con al menos una KK. Se guarda en `users/{uid}` como `currentStreak` y `maxStreak`.

## Las dos funciones (en `KKEvent`, lógica pura y testeada)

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
- al **borrar** una KK (`_updateUserStreaks` lee como mucho `currentStreak + 2` eventos);
- en mock;
- al **importar** un backup.

## Dónde se ve
- [[Ranking, duelos y empujones]]: la racha de cada usuario, con un botón de **empujón** si alguien está a punto de perderla.
- [[Perfil y gestión de cuenta]]: la racha actual y la máxima.
- Widget **El Vigía**: ver [[Widgets de escritorio]].
- Logros `streak_3`, `streak_7`, `streak_15`, `streak_30` y `streak_50`: ver [[Logros]].

> [!bug] Racha "fantasma"
> `currentStreak` **solo se recalcula al registrar o borrar**. Si alguien pasa varios días sin registrar, el valor guardado (y el que muestran el ranking, el perfil y el widget) sigue siendo el antiguo hasta su próxima KK, que lo reinicia a 1. Ver [[Pendientes, riesgos y hallazgos]].

Tests: `test/streak_logic_test.dart` (7 casos). Ver [[Tests]].
