# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

KKpenco is a humorous social "poop tracker" Flutter app (Spanish-language UI) backed by Firebase (Auth, Firestore, Storage, Messaging, Cloud Functions, App Check, Crashlytics). It is a rewrite of an older Flet/Python app. The actual Flutter project lives in `flutter_app/`: run all commands from that directory. Full documentation, in Spanish, lives in the Obsidian vault `KKpenco-Vault/` (entry point: `00 Inicio.md`).

**Deployment status:** on 2026-12-16 the Firestore rules of phases 1-7 and eight Cloud Functions were deployed (`deleteMyAccount`, `onChatCreated`, `onDuelCreated`, `onDuelUpdated`, `onEventCreated`, `restoreBackup`, `closeExpiredDuels`, `migratePrivacy`). On 2026-12-23 the rules (`reports` collection) and the five push/account functions were redeployed for the Google Play requirements, and `deleteUserAccount` was added. Still NOT deployed: Hosting (the iPhone web app), `checkWhitelist` (the project is not on Identity Platform yet, so registration is not restricted to the whitelist), App Check enforcement, `anonymous: false` and the API key restriction. The new APK has to be distributed, and then the admin runs «Migrar datos privados». The remaining steps, in order, are in `01 Visión general/Comandos, build y despliegue.md`.

CI: `.github/workflows/build.yml` has two jobs, pinned to Flutter 3.44.4:
- `build` (Java 17): `flutter pub get` → `analyze --no-fatal-infos` → `test --coverage` (with a minimum line coverage of `lib/`, `MIN_COVERAGE`) → `build apk --release`, and uploads the APK.
- `rules` (Java 21, Node 22): Firestore rules and Cloud Functions tests against the Firebase emulators (`rules_tests/`).

## Commands

All from `flutter_app/`:

```bash
flutter pub get                        # install dependencies
flutter run -d windows                 # run on Windows (auto-enables mock mode, no Firebase needed)
flutter run                            # run on Android device/emulator (real Firebase)
flutter analyze                        # lint (flutter_lints + strict-casts/inference/raw-types)
flutter test                           # run all tests
flutter test test/admin_logic_test.dart   # run a single test file
flutter build apk                      # release Android build

# Rules and Cloud Functions tests (need Java 21+ for the emulators)
npm ci --prefix rules_tests && npm ci --prefix functions
npx --yes firebase-tools@15 emulators:exec --only firestore --project demo-kkpenco "npm --prefix rules_tests test"
npx --yes firebase-tools@15 emulators:exec --only auth,firestore,functions,storage --project demo-kkpenco "npm --prefix rules_tests run test:functions"
```

Deploying is a manual, ordered process (see the vault note `01 Visión general/Comandos, build y despliegue.md`). Always use `firebase deploy --only <target>`, never a bare `firebase deploy`.

## Architecture

### Mock mode (the central pattern)

A global flag `useMockData` (declared in `lib/services/auth_service.dart`) switches the data layer between real Firebase and simulated data. It is auto-enabled in `main.dart` on Windows, and in debug builds when Firebase initialization fails (a release build shows an error screen instead). Tests set it to `true` in `setUp`, together with `SharedPreferences.setMockInitialValues({})`.

Screens never read `useMockData`: the choice lives in the services and repositories (only `main.dart` reads it, for startup and `AuthWrapper`). Every data operation has a Firestore implementation and a mock one, so when adding or changing one, implement both, or Windows development and tests will break. Hardware is simulated in the services too: `LocationService` returns a fixed location in mock, and `AuthService` exposes capabilities such as `supportsGoogleSignIn` and `simulatesBiometrics`.

### Data layer

- `lib/services/database_service.dart` (~340 lines) is a facade. Each domain lives in `lib/repositories/`: an abstract `X_repository.dart` (interface plus shared pure helpers), a `firestore_X_repository.dart` and a `mock_X_repository.dart`. Domains: events (ranking, streaks, monthly stats, backups), economy (Kakadólares, chat rewards with a daily cap, skins), chat (reactions, typing presence), duels, admin (roles, email whitelist), profile (titles, notification prefs, FCM tokens, accepted terms), moderation (blocked users, reports).
- The facade holds one static instance of each implementation and picks one on every call (`useMockData ? _mockX : _firestoreX`), because tests flip the flag at runtime. Repositories get their dependencies through constructor callbacks. Tests instantiate the mock repositories directly.
- Mock repositories keep their state in memory with broadcast `StreamController`s, and persist events, rankings and chat in `SharedPreferences` (`mock_events`, `mock_rankings`, `mock_chat`).
- Firestore collections: `events`, `chat`, `typing`, `duels`, `reports` (user reports, admin-only read), `authorized_emails`, and `users` (with the `monthly_stats` subcollection, and `private/data` for what only the owner can read: email, FCM tokens, blocked users and accepted terms version).
- `lib/services/auth_service.dart` handles auth and user profiles. New users are always created with `role: 'user'`; the first admin is promoted by hand in the Firebase console. Registration is restricted to the email whitelist by the `checkWhitelist` blocking function, server-side. Roles are enforced client-side (`isAdminUser`) and in `flutter_app/firestore.rules` (e.g., users cannot change their own role; event owners can delete events only within 5 minutes).
- Cloud Functions (`functions/index.js`, Node 22): push notifications (`onEventCreated`, `onChatCreated`, `onDuelCreated`, `onDuelUpdated`), callables (`deleteMyAccount`, `restoreBackup`, and the admin-only `deleteUserAccount` and `migratePrivacy`), the daily `closeExpiredDuels` and `checkWhitelist`.
- Domain model: `KKEvent` in `lib/models/event.dart` with Spanish-named enums (`Consistency`, `PoopColor`, `LocationTag`) that serialize by `displayName`. Event weight is computed via `KKEvent.calculateWeight`.

### State management and navigation

Plain `StatefulWidget`s with services instantiated directly (`DatabaseService()`, `AuthService()`: they are cheap wrappers over static state). There is no state-management library (the dormant Riverpod setup was removed in Phase 7).

There is no router. `main.dart` contains `AuthWrapper` (login vs. main; the main shell is wrapped in `TermsGate`, which blocks it until the user accepts the current `termsVersion`) and `MainNavigationScreen`, a 4-tab shell (Tracker, Ranking, COS Chat, Perfil). Tabs are mounted lazily and kept alive in an `IndexedStack`; switching tabs plays a `FadeTransition` + `ScaleTransition`.

### Juanito Mode minigames (Flame Engine)

`lib/screens/juanito_mode/` holds four minigames (Caca Catch, Flappy Poop, Toilet Jump, Poop Invaders). Each top-level `*_game.dart` is a thin Flutter wrapper; the game logic lives in `flame_games/flame_*.dart` as `FlameGame` subclasses using the Flame Component System (separate `PositionComponent` classes per entity with collision callbacks). The wrappers host the game in `FlameGameHost` (`flame_game_host.dart`: header, HUD, pause and game-over overlays), and the game talks back to Flutter through callbacks. Global mute state is a static on `JuanitoModeScreen`, persisted in `SharedPreferences` (`games_muted`). Achievements grant passive bonuses inside the minigames.

### Android home widgets

`interactiveCallback` in `main.dart` is a `@pragma('vm:entry-point')` background-isolate entry point invoked by the Android home widgets. It initializes Firebase and App Check on its own and handles two URIs: `kkpenco://express?consistency=X` (quick KK from the widget buttons) and `kkpenco://mojona` (the 1x1 button, armed by a first tap and fired by a second one). Code in this callback cannot rely on any app state.

### Conventions

- Legal texts live in `lib/utils/legal_texts.dart`. If a change affects what data is collected or who sees it, update them, and bump `termsVersion` (`profile_repository.dart`) when users must accept again.
- UI strings and code comments are in Spanish; keep new user-facing text in Spanish.
- The analyzer runs with `strict-casts`, `strict-inference` and `strict-raw-types`: cast values read from `Map<String, dynamic>` explicitly.
- Firebase project: `kkpenco-app-2026` (Android + web configured; Windows intentionally has no Firebase config, which is what triggers mock mode).
