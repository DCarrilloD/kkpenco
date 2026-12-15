---
tags: [kkpenco, funcionalidad, logros]
aliases: [Achievements, Logros, achStats, AchievementStats]
---
# Logros

- Definición: `lib/models/achievement.dart` (~650 líneas): **64 logros** en **7 categorías**.
- Evaluación agregada: `lib/models/achievement_stats.dart` (~380 líneas).
- Pantalla: `lib/screens/achievements_screen.dart` (~650 líneas), con insignias dibujadas a mano (`AchievementBadgePainter`).

Cada logro tiene `id`, `title`, `description`, `rewardTitle` (un **título equipable**), un icono, un color y una categoría.

## Cómo se desbloquean
1. **En el batch de `addEvent`** (Firebase real): `AchievementStats.fold(event)` actualiza los contadores agregados (`achStats` en `users/{uid}`), y `evaluateUnlockedAchievements(...)` devuelve los IDs nuevos, que se guardan con `arrayUnion` en la **misma escritura**. Cuesta cero lecturas extra. Es la mejora 2.1 del plan v1: antes se descargaba **toda** la colección `events` en cada registro.
2. **Con `unlockAchievement(...)`** desde otras partes: chat, reacciones, duelos, empujones, kcoins, tienda, minijuegos y mapa.
3. **En mock**: `_checkAndUnlockAchievements` recalcula los contadores desde los eventos simulados y usa la **misma** `evaluateUnlockedAchievements` que Firestore. Antes era una copia de ~300 líneas que se desincronizaba (ARQ-2, Fase 2).

No hay popup al desbloquear: el logro aparece en la pantalla de logros. La Fase 7 quitó `onAchievementUnlocked` y `shareAchievementToChat`, porque nadie los usaba (ARQ-3).

## Cómo se pierden
Al **borrar** una KK, `achievementsLostOnDelete` evalúa los logros con y sin ella, y `deleteEvent` quita con `arrayRemove` los que solo se cumplían con esa KK (BUG-4, Fase 3). Rachas, duelos y K$ se pasan iguales a las dos evaluaciones, así que solo pueden caer los que dependen de los eventos.

> [!info] "Contar desde ahora"
> `achStats` empezó a contar en cero cuando se introdujo (sin recalcular el histórico). Los logros que ya estaban desbloqueados se conservan en `achievements`. Al **borrar** una KK y al **restaurar** una copia, `achStats` se reconstruye desde el historial.

### Qué guarda `AchievementStats`
Contadores (`totalCount`, `speedCount`, `longCount`, `natureCount`, `officeCount`, `earlyCount`, `nightCount`, `festiveCount`, `weekendCount`, `outOfHomeCount`), pesos (`weightTotal`, `maxSingleWeight`, `minSingleWeight`), `durationTotal`, rachas de dificultad (`easyRun*`, `hardRun*`), conjuntos (`colors`, `consistencies`, `coords` con un máximo de 30), mapas (`hourCounts`, `monthCounts`, `workMonthCounts`) y el ámbito anual y diario (`statsYear`, `yearCount`, `activeDaysThisYear`, `todayKey`, `todayCount`, `maxPoopsInADay`). Los widgets de Android también los usan. Ver [[Widgets de escritorio]].

## Títulos y bonus
Equipar el `rewardTitle` de un logro da un **bonus en el Modo Juanito** según su categoría. Ver [[Modo Juanito#Bonus por título equipado]].

## Catálogo completo (64)

### 🐣 Primeros pasos (2)
| id | Logro | Condición | Título |
|---|---|---|---|
| `first_poop` | El Bautismo de Fuego | Primera KK | Recluta del Trono |
| `zen_player` | Iniciación Zen | Jugar por primera vez a un minijuego | Monje del Trono |

### 🔥 Rachas (9)
| id | Logro | Condición | Título |
|---|---|---|---|
| `streak_3` | Hábito Saludable | Racha de 3 días | Constante |
| `streak_7` | Semana de Acero | Racha de 7 días | Señor del Hábito |
| `streak_15` | Inmortalidad Intestinal | Racha de 15 días | Esfínter de Titanio |
| `streak_30` | El Mes de Oro | Racha de 30 días | Defecador Imparable |
| `streak_50` | Mitad de Siglo | Racha de 50 días | Leyenda Viviente |
| `perfect_attendance` | Paz Interior | 5 KKs seguidas con dificultad 1 | Esfínter Zen |
| `hard_worker` | El Gran Esfuerzo | 5 KKs seguidas con dificultad 5 | Hércules del Retrete |
| `year_active_days_100` | Constancia del Hábito | 100 días distintos en un año | Inquebrantable |
| `regularity_expert_100` | El Reloj de Cuco | 100 KKs en tu hora favorita | Relojero Suizo |

### 📅 Calendario (16)
| id | Logro | Condición | Título |
|---|---|---|---|
| `early_bird` | Caca de Oro Madrugadora | Entre las 05:00 y las 08:00 | El Madrugador |
| `night_owl` | El Fantasma del Trono | Entre las 00:00 y las 04:00 | El Noctámbulo |
| `night_stalker` | Vigilante Nocturno | 10 KKs nocturnas | Fantasma del Váter |
| `festive` | Caca Festiva | El 25 de diciembre o el 1 de enero | Defecador Festivo |
| `weekend_warrior` | Guerrero del Fin de Semana | 15 KKs en fin de semana | Dominguero |
| `double_drop` | Doble Impacto | 2 KKs en un día | Duplicador |
| `triple_drop` | Trilogía del Trono | 3 KKs en un día | Señor del Tríptico |
| `office_overtime` | Horas Extra en el Trono | En el Trabajo entre las 18:00 y las 08:00 | Explotado del Retrete |
| `year_poop_100` | Centurión del Trono | 100 KKs en un año | Centurión |
| `year_poop_200` | Gladiador Anual | 200 en un año | Gladiador del Año |
| `year_poop_300` | Espartano del Váter | 300 en un año | Espartano de Porcelana |
| `year_poop_400` | Emperador de la Porcelana | 400 en un año | César Defecador |
| `all_day_active` | El Reloj del Trono | 12 franjas horarias distintas | Reloj Biológico |
| `monthly_poop_50` | La Regularidad del Mes | 50 KKs en un mes | Defecador de Metrónomo |
| `monthly_consistency_12` | Calendario Completo | Los 12 meses de un año | Cronometrador |
| `four_seasons` | Las Cuatro Estaciones | Las 4 estaciones de un año | Avatar del Ciclo Natural |

### 📊 Estadísticas (12)
| id | Logro | Condición | Título |
|---|---|---|---|
| `speedrunner` | El Rayo del Váter | Menos de 1 minuto | Speedrunner del Váter |
| `speed_demon` | Fórmula 1 del Váter | 5 KKs de menos de 1 minuto | Piloto de Inodoro |
| `meditator` | Filósofo del Trono | Más de 25 minutos | Pensador de Rodas |
| `marathoner` | Maratonista de Porcelana | 10 KKs de más de 25 minutos | Pensador de Rodas |
| `time_marathoner_10h` | El Pensador Eterno | 10 h acumuladas | Filósofo Inmortal |
| `colossus` | La Jurásica Suprema | Más de 500 g | El Coloso |
| `feather` | Ligero como una Pluma | Menos de 80 g | El Pluma |
| `weight_champion` | Peso Pesado | 5 kg acumulados | El Coloso Industrial |
| `heavy_weight_20kg` | El Titán de Porcelana | 20 kg acumulados | Excavador Industrial |
| `weight_titan_100kg` | Excavador Continental | 100 kg acumulados | El Titán de Inodoro |
| `poop_rainbow` | Arcoíris del Inodoro | 5 colores distintos | Pintor de Porcelana |
| `poop_variety` | Sumiller de Consistencias | Las 4 consistencias | Maestro de Texturas |

### 📍 Ubicaciones (12)
| id | Logro | Condición | Título |
|---|---|---|---|
| `forest` | Llamada Salvaje | Una KK en Naturaleza | Tarzán del Trono |
| `green_peace` | Guardabosques | 5 en Naturaleza | Ecológico |
| `office` | Productividad Corporativa | Una KK en el Trabajo | Defecador Asalariado |
| `worker_of_the_month` | Trabajador del Mes | 20 en el Trabajo en un mes | Empleado de Oro |
| `out_of_home_50` | Defecador Errante | 50 fuera de casa | Cagón Nómada |
| `explorer` | Cartógrafo del Trono | 3 coordenadas GPS distintas | Trotamundos |
| `gps_mapper` | Explorador del Mundo | 10 coordenadas | Marco Polo del Inodoro |
| `gps_nomad_30` | El GeoCagador Profesional | 30 coordenadas | Cartógrafo Supremo |
| `conqueror` | Mi Propio Imperio | Ser Señor del Trono de una zona | Señor del Trono |
| `conquistador_internacional` | Trotamundos del Trono | 2 países | Cagón Transfronterizo |
| `poop_colonizer` | Colonos de la Tierra | 3 países | Colono Planetario |
| `world_leader` | Presidente Global | Líder de un país | Conquistador del Mundo |

### 🤝 Social (6)
| id | Logro | Condición | Título |
|---|---|---|---|
| `socializer` | Orgullo Compartido | Compartir una KK en el COS | Influencer del Trono |
| `critic` | Crítico de Retrete | 10 reacciones | Juez del Trono |
| `toilet_photo` | Fotógrafo de Retrete | 5 fotos en el chat | Paparazzi del Trono |
| `nudge_master` | El Pesado de las Rachas | 10 empujones | Despertador de Esfínteres |
| `duelist` | Honor en el Retrete | Ganar un duelo | Gladiador |
| `duel_master` | Veterano de Guerra | Participar en 5 duelos | Gladiador Experimentado |

### 🎮 Juegos (7)
| id | Logro | Condición | Título |
|---|---|---|---|
| `high_scorer` | Leyenda del Papel Higiénico | Más de 50 puntos en [[Caca Catch]] | Dios del Arcade |
| `flappy_expert` | Piloto de Cañerías | 25 puntos en [[Flappy Poop]] | As del Drenaje |
| `jump_master` | Caca de Altura | 1000 m en [[Toilet Jump]] | Saltador de Estructuras |
| `invaders_expert` | Defensor de la Porcelana | Más de 100 puntos en [[Poop Invaders]] | Piloto del Espacio |
| `invaders_champion` | Héroe Galáctico | Vencer al Virus Supremo | Salvador |
| `caca_capitalist` | Magnate del Estiércol | 500 Kakadólares | Magnate del Trono |
| `fashion_poop` | Caca de Alta Costura | 3 skins desbloqueadas | Estilista de Porcelana |

> [!success] Logros que eran inalcanzables (resuelto en la Fase 5)
> Hasta la Fase 5 el tracker guardaba siempre **color Marrón** y **dificultad 3**, así que `poop_rainbow`, `perfect_attendance` y `hard_worker` eran imposibles. El tracker vuelve a dejar elegir color y dificultad (BUG-8, `263457a`). El widget de inicio sigue con los valores por defecto. Ver [[Tracker]].

Tests: `test/achievement_stats_test.dart` (17), `test/mock_achievements_test.dart`, los logros retirados al borrar en `test/data_integrity_test.dart` y parte de `admin_logic_test.dart`. Ver [[Tests]].
