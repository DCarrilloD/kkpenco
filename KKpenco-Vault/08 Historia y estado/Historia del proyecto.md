---
tags: [kkpenco, historia]
aliases: [Historia, Timeline, Changelog]
---
# Historia del proyecto

**74 commits** en `main`: 13 en enero de 2026, 2 en junio y 59 en julio. El remoto `origin` está en GitHub.

```mermaid
timeline
  title KKpenco
  2026-01-02 : Commit inicial "KKCoS (KKpenco)" con Flet/Python : Workflow de GitHub Actions
  2026-03 : Se crea el proyecto Flutter (flutter_app/)
  2026-06 : Minijuegos con Flame (Poop Invaders, b72a289)
  2026-07-03/06 : Plan de mejoras v1, fases 1-5 : Rachas, reglas, Storage, push + Functions, contadores agregados, offline, Flutter 3.44.4
  2026-07-07 : Plan v2, fases 1-4 : Google Sign-In (5.3.0+12) : Catálogo de 5 widgets (5.4.0+13)
  2026-07-08 : Plan B de Google por navegador : Fix "Sin Nombre" : 5.4.4+17
  2026-09-17 : firebase init sin commitear (revertido el 2026-12-10)
  2026-12-10 : Este vault
```

## Fases
1. **Flet/Python (enero de 2026):** primera versión, "KKCoS". Su workflow compilaba un APK desde `mobile_app/` y `requirements.txt`. Esos ficheros ya no existen.
2. **Reescritura en Flutter:** `flutter_app/` con Firebase y modo mock para Windows.
3. **Minijuegos con Flame (junio):** se migran los juegos de CustomPainter + Timer a Flame.
4. **Plan v1 (2026-07-03 → 07-06):** auditoría de conectividad, batería y fallos. Fases 1-5 completas:
   - rachas que nunca subían;
   - reglas desincronizadas;
   - fotos del chat que solo veía quien las enviaba;
   - push sin funcionar → Cloud Functions;
   - descarga de toda la colección `events` en cada registro → `achStats`;
   - spinner infinito al guardar sin red;
   - audio y cronómetro en segundo plano;
   - GPS en cada arranque;
   - banner offline;
   - indicador "escribiendo" que se quedaba pegado;
   - actualización de Flutter (3.41.4 → 3.44.4) y de ~50 dependencias (Firebase 4/6/16/13, flutter_map 8…).
5. **Plan v2 (2026-07-07):** borrado de cuenta en el servidor, ID fantasma al borrar, backup que corrompía datos, ranking sin rachas, duelos que no terminaban, push de la cuenta cerrada, economía con condiciones de carrera y optimización de los minijuegos. Solo queda la **whitelist (2.3)**, pospuesta a propósito.
6. **Google Sign-In (`2b152cf`, 5.3.0+12)** y su saga de SHA y ROM custom. Ver [[Configuración Android y firma]].
7. **Widgets (`01ad7ba`, 5.4.0+13):** de un widget a un catálogo de 5.
8. **2026-07-08:** plan B de Google por navegador (`e853015`), reparación de los registros "Sin Nombre" (`c74925a`) y release **5.4.4+17** (`9c1240b`), el último commit.

## Versiones publicadas (AAB en la raíz)
| Versión | Fecha | Contenido |
|---|---|---|
| 5.2.3+11 | 2026-07-07 | Plan v1 completo |
| 5.3.0+12 | 2026-07-07 | Google Sign-In |
| 5.4.0+13 | 2026-07-07 | Catálogo de widgets |
| 5.4.4+17 | 2026-07-08 | Plan B de Google + fix "Sin Nombre" (solo en `pubspec`; no hay AAB en la raíz) |

## Después del último commit
- **2026-09-17:** se tocaron `.firebaserc`, `firebase.json`, `firestore.rules` y `firestore.indexes.json` y apareció `flutter_app/index.html` (la página de bienvenida de Firebase Hosting). Todo apunta a un `firebase init` que **no se commiteó**. **Se revirtió el 2026-12-10** (`git restore` + borrado de `index.html`). Ver [[Pendientes, riesgos y hallazgos]].
- También hay carpetas sin trackear: `Skill/` (Claude-Code-Game-Studios) y `recursos/` (imágenes de marca).

El detalle de cada plan está en [[Resumen y estado de los planes]]. El texto íntegro de los planes originales sigue en el historial de git.
