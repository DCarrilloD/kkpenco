---
tags: [kkpenco, arquitectura]
aliases: [Arquitectura, Capas]
---
# Arquitectura general

## Capas

```mermaid
flowchart TB
  subgraph UI["Pantallas (StatefulWidget)"]
    T[Tracker] & R[Ranking] & C[Chat COS] & P[Perfil] & J[Modo Juanito]
  end
  subgraph S["Servicios (lib/services)"]
    AS[AuthService]
    DS[DatabaseService]
    PS[PushNotificationService]
    CS[ConnectivityService]
    LS[LocationService]
    WS[WidgetDataService]
  end
  subgraph RP["Repositorios (lib/repositories)"]
    RF[Firestore: eventos, economía, chat, duelos, admin, perfil]
    RM[Mock: los mismos dominios]
  end
  subgraph FB["Firebase"]
    AUTH[(Auth)]
    FS[(Firestore + persistencia offline)]
    ST[(Storage)]
    FCM[(Cloud Messaging)]
    CF[[Cloud Functions]]
    AC[(App Check + Crashlytics)]
  end
  MOCK[(Mock: memoria + StreamControllers + SharedPreferences)]
  AW[Widgets Android - Kotlin]

  UI --> S
  DS -->|useMockData = false| RF --> FB
  DS -->|useMockData = true| RM --> MOCK
  AS -->|useMockData = false| FB
  AS -->|useMockData = true| MOCK
  FS -- triggers --> CF -- envía --> FCM -- push --> UI
  WS <-->|home_widget SharedPreferences| AW
  AW -->|isolate de background| DS
```

## Principios del diseño
1. **Un interruptor global de datos**: `useMockData` decide si todo el backend es Firebase o simulado. Es *el* patrón del proyecto, pero las pantallas no lo leen: lo resuelven los servicios y la fachada de datos (Fase 7). Ver [[Modo simulación (mock)]].
2. **Servicios como envoltorios ligeros**: las pantallas hacen `DatabaseService()` y `AuthService()` directamente. No hay librería de estado ni contenedor de dependencias (el Riverpod dormido se quitó en la Fase 7). Los repositorios son instancias `static` de la fachada, así que todas las instancias de `DatabaseService` comparten el mismo estado.
3. **Una fachada y un repositorio por dominio**: [[DatabaseService]] expone la misma API de siempre y delega en los repositorios de `lib/repositories/` (eventos, economía, chat, duelos, admin y perfil), cada uno con su versión de Firestore y su versión simulada. Las dependencias entre ellos entran por el constructor.
4. **Streams + `StreamBuilder`** para lo que cambia en tiempo real (ranking, chat, duelos, typing, whitelist). Los streams se guardan como `late final` para no volver a suscribirse en cada rebuild (fix v2 3.1).
5. **Sin router**: `Navigator.push` con `MaterialPageRoute`, y un shell de 4 pestañas con `IndexedStack`. Ver [[Arranque y navegación]].

## Decisiones clave (y por qué)

| Decisión | Motivo | Dónde |
|---|---|---|
| **Contadores agregados** en `users/{uid}` (`poopCount`, `achStats`, rachas, `kcoins`) | Antes, cada registro descargaba toda la colección `events` para evaluar logros (coste y batería) | `addEvent` · [[Logros]] |
| **Un solo `batch`** por KK: evento + usuario + `monthly_stats` | Que sea atómico y cueste una sola escritura | [[DatabaseService]] |
| **Escritura optimista** (no se espera el ack del servidor) | La persistencia offline deja la KK visible al momento, también sin red | `addEvent(waitForServerAck: false)` |
| **`waitForServerAck: true` en el widget** | El isolate de background muere al acabar; una escritura que solo esté en la cola local no se sincronizaría | [[Widgets de escritorio]] |
| **Push desde Cloud Functions** | Google cerró en 2024 la API legacy para enviar desde el cliente | [[Cloud Functions]] |
| **Borrado de cuenta y restauración de copias en servidor** | Las reglas no dejan al dueño borrar su doc de `users` ni sus KKs de más de 5 minutos | `deleteMyAccount` y `restoreBackup` en [[Cloud Functions]] |
| **Lista blanca en servidor** | Una lista que solo miraba la app no impedía registrarse con otro cliente | `checkWhitelist` en [[Cloud Functions]] |
| **Datos privados en `users/{uid}/private/data`** | El email y los tokens FCM no deben leerlos los demás del grupo | [[Reglas de seguridad]] |
| **Repositorios por dominio** (Fase 7) | El servicio único de ~2500 líneas mezclaba todo y duplicaba la lógica entre Firestore y mock | [[DatabaseService]] |
| **60 Hz forzados** en Android | Ahorro de batería | `main.dart` |
| **`IndexedStack` con pestañas lazy** | Las pantallas montadas no vuelven a leer Firestore al cambiar de pestaña | [[Arranque y navegación]] |
| **Texturas rasterizadas y cacheadas** en los juegos | Dibujar vectores y emojis en cada frame era el mayor coste de CPU | [[Arquitectura de los minijuegos]] |

## Flujo de un registro (resumen)
```mermaid
sequenceDiagram
  participant U as Usuario
  participant T as TrackerScreen
  participant D as DatabaseService
  participant F as Firestore
  participant CF as Cloud Function
  U->>T: Guardar KK
  T->>D: addEvent(event)
  D->>F: get users/{uid} (lastPoop, racha, achStats)
  D->>D: calcular racha, kcoins y logros nuevos
  D->>F: batch(events + users + monthly_stats)
  D-->>T: evento con su ID real (optimista)
  D->>F: sumar el punto de los duelos activos
  F-->>CF: onEventCreated
  CF-->>U: push "💩 ¡Nueva KK!" al resto del grupo
```

Más detalle en [[DatabaseService#addEvent]].
