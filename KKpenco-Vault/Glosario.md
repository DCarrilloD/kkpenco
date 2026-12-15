---
tags: [kkpenco, referencia]
aliases: [Glosario, Vocabulario]
---
# 📖 Glosario

Vocabulario propio del proyecto (en código, en la UI o en los planes).

| Término | Significado | Ver |
|---|---|---|
| **KK** | Un registro de deposición. En código, `KKEvent` (colección `events`). | [[KKEvent y fórmula de peso]] |
| **KKpenco / KKCoS** | Nombre de la app. "KKCoS" aparece en el commit inicial. | [[Historia del proyecto]] |
| **COS / COS Chat** | El chat de grupo (pestaña 3). | [[Chat COS]] |
| **Consistencia** | Tipo de KK: Normal, Jurásica, Espurruteo, Cabra. Determina el peso base. | [[KKEvent y fórmula de peso]] |
| **Racha** | Días naturales consecutivos con al menos una KK (`currentStreak`, `maxStreak`). | [[Rachas]] |
| **Empujón / Nudge** | Mensaje de sistema en el chat para avisar a alguien de que se le acaba la racha. | [[Ranking, duelos y empujones]] |
| **Duelo** | Reto 1v1 de 7 días: gana quien llega antes a 5 KKs (o quien va por delante al terminar el plazo). | [[Ranking, duelos y empujones]] |
| **Kakadólares / KKKoins / K$** | Moneda interna (campo `kcoins`). | [[Kakadólares y tienda]] |
| **Skin / aspecto** | Emoji que sustituye a la caca en los minijuegos (💩, 👑, 🦄…). | [[Kakadólares y tienda]] |
| **Power-up** | Ventaja comprada para los minijuegos. Los hay de un solo uso y permanentes ("pasivos"). | [[Kakadólares y tienda]] |
| **Título** | `rewardTitle` de un logro. Se equipa en el perfil y da un bonus en el Modo Juanito. | [[Logros]], [[Modo Juanito]] |
| **Modo Juanito / Zen** | Pantalla de "sesión en el trono": cronómetro, música, tienda y minijuegos. | [[Modo Juanito]] |
| **Señor del Trono** | Quien domina una zona del mapa (logro `conqueror`). | [[Mapa de calor y conquista mundial]] |
| **Modo simulación / mock** | Capa de datos simulada, sin Firebase (`useMockData = true`): los `Mock*Repository`, en memoria y `SharedPreferences`. Se usa en Windows y en los tests. | [[Modo simulación (mock)]] |
| **achStats** | Mapa de contadores agregados en `users/{uid}` para evaluar logros sin releer los eventos. | [[Logros]], [[DatabaseService]] |
| **Express, La Mojona, El Vigía, El Podio, El Trono** | Los 5 widgets de escritorio de Android. | [[Widgets de escritorio]] |
| **Whitelist / lista blanca** | Colección `authorized_emails`, que gestiona el admin. La aplica en el servidor la función `checkWhitelist` (Fase 4): sin estar en la lista no se puede crear cuenta. | [[Panel de administración y whitelist]] |
| **Isolate de background** | Proceso Dart que lanza un widget al tocarlo, sin abrir la app (`interactiveCallback`). | [[Widgets de escritorio]] |
| **Plan v1 / v2** | Auditorías del 2026-07-03 y del 2026-07-07, con sus fases de mejora. | [[Resumen y estado de los planes]] |
