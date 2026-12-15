# KKpenco

App social y humorística para registrar cacas (KKs) entre amigos: tracker, ranking, duelos, chat COS, logros, Kakadólares, minijuegos (Modo Juanito) y widgets de escritorio para Android. Flutter con Firebase (Auth, Firestore, Storage, Messaging, Cloud Functions, App Check y Crashlytics).

La documentación completa está en el vault de Obsidian [`../KKpenco-Vault/`](../KKpenco-Vault/00%20Inicio.md). La guía técnica para trabajar en el código es [`../CLAUDE.md`](../CLAUDE.md).

## Requisitos

- Flutter 3.44 (Dart 3.12), el mismo que fija la CI.
- Java 17 para compilar Android.
- Para los tests de reglas y de Cloud Functions: Node 22 y Java 21 (emuladores de Firebase).

## Uso rápido

Desde esta carpeta (`flutter_app/`):

```bash
flutter pub get
flutter run -d windows   # modo simulación: no necesita Firebase
flutter run              # Android con Firebase real
flutter analyze
flutter test
flutter build apk --release
```

En Windows la app arranca siempre en **modo simulación** (`useMockData`): los datos son locales y se guardan en `SharedPreferences`.

## Estructura

- `lib/models/`: modelos (`KKEvent`, `AppUser`, `ChatMessage`…).
- `lib/repositories/`: un repositorio por dominio (eventos, economía, chat, duelos, admin y perfil), cada uno con su versión de Firestore y su versión simulada.
- `lib/services/`: `DatabaseService` (la fachada sobre los repositorios), `AuthService`, notificaciones, ubicación, conectividad y widgets.
- `lib/screens/`: pantallas; los minijuegos están en `screens/juanito_mode/`.
- `functions/`: Cloud Functions (Node 22).
- `rules_tests/`: tests de las reglas de Firestore y de las Cloud Functions contra los emuladores.
- `firestore.rules`, `storage.rules` y `firestore.indexes.json`: reglas e índices.

## Despliegue

El despliegue es manual y tiene un orden: ver la nota del vault «Comandos, build y despliegue». Usa siempre `firebase deploy --only <destino>`.
