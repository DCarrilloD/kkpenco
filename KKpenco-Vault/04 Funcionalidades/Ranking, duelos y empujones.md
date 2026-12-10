---
tags: [kkpenco, funcionalidad, social]
aliases: [Ranking, Duelos, Nudge, Empujón]
---
# Ranking, duelos y empujones

`lib/screens/ranking_screen.dart` (638 líneas). Es la pestaña 1. Desde la AppBar se abre el [[Mapa de calor y conquista mundial]].

## Ranking
- Stream `DatabaseService.getRanking()`: `users` ordenado por `poopCount` desc, **límite 100**.
- **Podio** con los 3 primeros y lista del resto, con avatar, nombre, **título equipado**, número de KKs, racha 🔥 y "Última: dd/MM HH:mm".
- En cada usuario ajeno hay un botón para **retar a duelo** y, si su racha está en peligro, un botón de **empujón**.
- Hasta el plan v2 (2.1), la rama Firebase no devolvía `currentStreak`, `maxStreak`, `equippedTitle` ni `photoURL`, así que esas partes solo se veían en mock.

## Duelos 1v1
```mermaid
stateDiagram-v2
  [*] --> pending: sendDuelChallenge (el retador)
  pending --> active: acceptDuelChallenge (el desafiado), endDate = ahora + 7 días
  active --> finished: alguien llega a 5 puntos, o vence endDate
  finished --> [*]: visible 48 h como resultado y luego se oculta
```
- **Punto** = cada KK que registra un participante mientras el duelo está `active`. Se suma en `_updateActiveDuelsCount` después de cada `addEvent`.
- **Fin del duelo** (`duelTargetScore = 5`): gana quien llega antes a 5 o, si vence `endDate`, quien vaya por delante. Puede acabar en empate. La regla es **idéntica en mock y en Firebase** desde el fix v2 2.2.
- **Al terminar:** `status = 'finished'` y `finishedAt`. El ganador recibe el logro `duelist`. Los dos suman `duelsCompleted +1`, y con 5 duelos se desbloquea `duel_master`. Se publica un mensaje de sistema en el chat.
- **Notificaciones:** al crear, aceptar y terminar un duelo. Ver [[Cloud Functions]].
- **Banner** en el ranking: duelos pendientes (con botón Aceptar), activos con el marcador, y terminados durante 48 h (`_finishedDuelVisibleHours`).

> [!warning] Limitaciones
> - Que un duelo venza solo se detecta **cuando un participante registra una KK**. No hay ninguna función programada, así que un duelo puede seguir `active` pasado su `endDate`.
> - Los duelos `pending` no caducan nunca.
> - Borrar una KK **no resta** el punto del duelo.
> Ver [[Pendientes, riesgos y hallazgos]].

## Empujones (nudges)
- `sendNudge(targetUid, name, streak)`: publica un mensaje de sistema, «¡X le ha dado un empujón a Y para que no pierda su racha de N días!».
- Suma `nudgeCount` y con 10 desbloquea `nudge_master`.
- El botón solo aparece si el otro usuario tiene racha (> 0) y han pasado varias horas desde su última KK (`hoursSinceLast`).

Relacionado: [[Rachas]] · [[Chat COS]] · [[Logros]].
