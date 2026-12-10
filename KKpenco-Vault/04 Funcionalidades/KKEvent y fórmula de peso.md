---
tags: [kkpenco, modelo]
aliases: [KKEvent, event.dart, Peso estimado, Consistency]
---
# KKEvent y fórmula de peso

`lib/models/event.dart` (215 líneas).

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
Serialización: `fromFirestore` / `toFirestore`. Los campos nulos no se escriben. Si falta `estimatedWeight`, se recalcula al leer.

## Fórmula de peso: `calculateWeight`
```text
peso = baseWeight(consistencia) × (1 + (dificultad − 1) × 0.05)
peso = clamp(peso, 50, 1000), redondeado a 1 decimal
```
- La **duración no influye**. El parámetro se mantiene solo por compatibilidad.
- La dificultad mueve el factor de **×1.00 a ×1.20**.
- Como el tracker y el widget usan siempre `difficulty = 3` (×1.10), en la práctica salen **Normal 330 g, Jurásica 825 g, Espurruteo 165 g y Cabra 55 g**.

Con estos valores, `colossus` (> 500 g) sale con una Jurásica y `feather` (< 80 g) con una Cabra. Ver [[Logros]].

## Rachas
El modelo también tiene la lógica pura de rachas (`calculateStreak` y `calculateIncrementalStreak`). Ver [[Rachas]].
