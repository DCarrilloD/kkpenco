---
tags: [kkpenco, modelo]
aliases: [KKEvent, event.dart, Peso estimado, Consistency]
---
# KKEvent y fórmula de peso

`lib/models/event.dart` (~260 líneas).

## Enums (se guardan por `displayName`)
`fromString` acepta tanto el `displayName` como el `name`, sin distinguir mayúsculas. Si el valor es desconocido, cae al primero.

| `Consistency` | displayName | Peso base |
|---|---|---|
| `normal` | Normal | 300 g |
| `jurasica` | Jurásica | 750 g |
| `espurruteo` | Espurruteo | 150 g |
| `cabra` | Cabra | 50 g |

| `PoopColor` | `cafe` Marrón · `amarillo` Amarillo · `verde` Verde · `negro` Negro · `rojo` Rojo · `arcilla` Arcilla/Blanco |
|---|---|

| `LocationTag` | `casa` Casa · `trabajo` Trabajo · `publico` Baño Público · `naturaleza` Naturaleza · `visita` Visita |
|---|---|

## Campos de `KKEvent`
`id`, `userId`, `displayName` (se guarda como `username`), `timestamp`, `duration` (s), `consistency`, `color`, `location`, `difficulty` (1-5), `estimatedWeight` (g), `notes`, `latitude` y `longitude`.

`roundCoordinate` redondea las coordenadas a 2 decimales (~1 km) antes de guardarlas, igual que `round2` en las [[Cloud Functions]] (SEG-4, Fase 4).

`kcoinsReward`: 15 kcoins por KK, +10 con GPS, +5 con dificultad 4 o 5 y +5 con notas de más de 20 caracteres. Al borrar una KK de menos de 5 minutos se devuelven (`refundFor`).
Serialización: `fromFirestore` / `toFirestore`. Los campos nulos no se escriben. Si falta `estimatedWeight`, se recalcula al leer.

## Fórmula de peso: `calculateWeight`
```text
peso = baseWeight(consistencia) × (1 + (dificultad − 1) × 0.05)
peso = clamp(peso, 50, 1000), redondeado a 1 decimal
```
- La **duración no influye**. El parámetro se mantiene solo por compatibilidad.
- La dificultad mueve el factor de **×1.00 a ×1.20**.
- Con la dificultad por defecto (3, ×1.10), que es la que usa siempre el widget de inicio, salen **Normal 330 g, Jurásica 825 g, Espurruteo 165 g y Cabra 55 g**. Desde la Fase 5 el tracker deja elegir la dificultad, así que el peso va de ×1.00 a ×1.20 de la base.

Con estos valores, `colossus` (> 500 g) sale con una Jurásica y `feather` (< 80 g) con una Cabra. Ver [[Logros]].

## Rachas
El modelo también tiene la lógica pura de rachas: `calculateStreak`, `calculateIncrementalStreak`, `calculateMaxStreak` y `displayStreak`. Ver [[Rachas]].
