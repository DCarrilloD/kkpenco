---
tags: [kkpenco, funcionalidad, social]
aliases: [Ranking, Duelos, Nudge, Empujón]
---
# Ranking, duelos y empujones

`lib/screens/ranking_screen.dart` (~645 líneas). Es la pestaña 1. Desde la AppBar se abre el [[Mapa de calor y conquista mundial]].

## Ranking
- Stream `DatabaseService.getRanking()`: `users` ordenado por `poopCount` desc, **límite 100**.
- **Podio** con los 3 primeros y lista del resto, con avatar, nombre, **título equipado**, número de KKs, racha 🔥 y "Última: dd/MM HH:mm". La racha pasa por `KKEvent.displayStreak`: si la última KK es de antes de ayer, sale 0 (BUG-6, Fase 3). Ver [[Rachas]].
- En cada usuario ajeno hay un botón para **retar a duelo** y, si su racha está en peligro, un botón de **empujón**.
- Al tocar el nombre de otra persona se la puede **denunciar o bloquear**. Un bloqueado sale como «Usuario bloqueado», sin botones de reto ni empujón, y sus retos pendientes se ocultan.
- Hasta el plan v2 (2.1), la rama Firebase no devolvía `currentStreak`, `maxStreak`, `equippedTitle` ni `photoURL`, así que esas partes solo se veían en mock.

## Duelos 1v1
```mermaid
stateDiagram-v2
  [*] --> pending: sendDuelChallenge (el retador)
  pending --> active: acceptDuelChallenge (el desafiado), endDate = ahora + 7 días
  active --> finished: alguien llega a 5 puntos, o vence endDate
  pending --> [*]: closeExpiredDuels lo borra a los 7 días
  finished --> [*]: visible 48 h como resultado y luego se oculta
```
- **Punto** = cada KK que registra un participante mientras el duelo está `active`. Se suma en `scoreNewEvent` después de cada `addEvent`.
- **Transacción por duelo** (BUG-5, Fase 3): cada duelo se puntúa y se cierra en una transacción que vuelve a leer el estado. Si los dos participantes registran a la vez, solo uno lo cierra y cada uno cuenta un único duelo completado. Sin conexión, el punto se encola con un incremento y el duelo lo cierra el siguiente registro o la Function diaria.
- Todo vive en `DuelRepository` (Fase 7.4). Ver [[DatabaseService]].
- **Fin del duelo** (`duelTargetScore = 5`): gana quien llega antes a 5 o, si vence `endDate`, quien vaya por delante. Puede acabar en empate. La regla es **idéntica en mock y en Firebase** desde el fix v2 2.2.
- **Al terminar:** `status = 'finished'` y `finishedAt`. El ganador recibe el logro `duelist`. Los dos suman `duelsCompleted +1`, y con 5 duelos se desbloquea `duel_master`. Se publica un mensaje de sistema en el chat.
- **Notificaciones:** al crear, aceptar y terminar un duelo. Ver [[Cloud Functions]].
- **Banner** en el ranking: duelos pendientes (con botón Aceptar), activos con el marcador, y terminados durante 48 h (`finishedDuelVisibleHours`).

> [!success] Limitaciones resueltas en la Fase 3 (`813b9e9` y `4827681`)
> - Un duelo vencido ya no se queda `active` hasta que alguien registre: lo cierra la Function diaria `closeExpiredDuels` (04:00), que también publica el resultado y da `duelist` al ganador.
> - Los duelos `pending` caducan: la misma Function los borra a los 7 días.
> - Borrar una KK **resta** su punto en los duelos activos (`revertEventPoint`).
>
> La Function está desplegada desde el 2026-12-16. Ver [[Cloud Functions]].

## Empujones (nudges)
- `sendNudge(targetUid, name, streak)`: publica un mensaje de sistema, «¡X le ha dado un empujón a Y para que no pierda su racha de N días!».
- Suma `nudgeCount` y con 10 desbloquea `nudge_master`.
- El botón solo aparece si el otro usuario tiene racha (> 0) y han pasado **18 horas o más** desde su última KK (`hoursSinceLast`).

Relacionado: [[Rachas]] · [[Chat COS]] · [[Logros]].
