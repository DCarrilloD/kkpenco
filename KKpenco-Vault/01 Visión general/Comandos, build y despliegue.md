---
tags: [kkpenco, devops]
aliases: [Comandos, Build, Despliegue, CI]
---
# Comandos, build y despliegue

## Desarrollo (desde `flutter_app/`)
```bash
flutter pub get                          # instalar dependencias
flutter run -d windows                   # Windows → modo mock automático, sin Firebase
flutter run                              # Android (dispositivo/emulador) → Firebase real
flutter analyze                          # lint (flutter_lints 6 + strict-casts/inference/raw-types)
flutter test                             # 223 tests, todos en modo mock
flutter test test/admin_logic_test.dart  # un solo fichero
```
Los tests de reglas y de Cloud Functions van aparte, con los emuladores: ver [[Tests]].

## Release Android
```bash
flutter build apk --release --dart-define-from-file=dart_defines.json        # APK
flutter build appbundle --release --dart-define-from-file=dart_defines.json  # AAB para Play Console
```
- **Key del mapa:** `flutter_app/dart_defines.json` (en `.gitignore`, solo en local, porque el repo es público) contiene `{"CARTO_API_KEY": "…"}`. Sin ella la app compila igual, pero el fondo del [[Mapa de calor y conquista mundial]] sale con el aviso «API KEY REQUIRED».
- **El APK de la CI no sirve para repartir:** va firmado con la clave debug del runner, que no está registrada en Firebase (falla el login con Google), y no lleva la key del mapa.
- La versión sale de `pubspec.yaml` (`version: X.Y.Z+N`). Cada release lleva su propio commit, `chore(release): version …`.
- En la raíz quedan los `.aab` subidos: `5.2.3+11`, `5.3.0+12` y `5.4.0+13`. Están ignorados por git.
- **Firma:** `android/key.properties` + `android/app/kkpenco-key.jks`. Los dos están en `.gitignore` y solo existen en local. Ver [[Configuración Android y firma]].
- **Compilar en local (Windows):** con el Java 17 del PATH; el `jbr` de Android Studio ya es JDK 25 y Gradle 8.14 no lo admite. Con el proyecto en `G:` y la caché de pub en `C:`, la compilación incremental de Kotlin falla («different roots»): usar `flutter build apk --release --android-project-arg=kotlin.incremental=false`. En la CI no pasa.
- `flutter build windows` necesita el **Modo de desarrollador** de Windows (enlaces simbólicos de los plugins).
- **Distribución:** Play Console, prueba interna. Play App Signing vuelve a firmar con la clave de Google, así que su SHA también tiene que estar registrada en Firebase para que funcione Google Sign-In.

## Web para iPhone (sin publicar)
Los usuarios de iPhone entrarán por una web instalable (Safari → Compartir → «Añadir a pantalla de inicio») en Firebase Hosting. El código está adaptado y `firebase.json` tiene la sección `hosting`, pero **no se ha desplegado**.
```bash
flutter build web --release --dart-define-from-file=dart_defines.json   # genera build/web
```
- **Plataforma:** en web, `defaultTargetPlatform` devuelve el sistema del visitante (iOS en un iPhone). Para lo que solo existe en la app nativa hay que comprobar también `!kIsWeb`; si no, la app se queda en blanco al arrancar.
- **Archivos:** en web no hay `dart:io`. Las fotos van como bytes, y las exportaciones pasan por `lib/utils/share_file.dart`.
- **Google:** en web se entra con `signInWithPopup`.
- **No hay en web:** huella, widgets de escritorio, Crashlytics ni notificaciones push (estas quedan para una segunda fase: *service worker* y clave VAPID).
- **App Check:** la web no lo activa. Antes de exigirlo hay que registrar un proveedor web (reCAPTCHA), o la web dejará de funcionar.
- **Key del mapa:** en la web queda a la vista de cualquiera. Antes de publicar, usar otra key de CARTO limitada al dominio.
- **Antes de publicar:** cerrar el registro con `checkWhitelist`, porque la web la puede abrir cualquiera.

## Firebase (desde `flutter_app/`)
```bash
firebase deploy --only firestore:rules      # reglas de Firestore
firebase deploy --only firestore:indexes    # índices compuestos
firebase deploy --only storage              # reglas de Storage
cd functions && npm ci && cd ..
firebase deploy --only functions            # Cloud Functions (Node 22, us-central1)
```
**Nunca** `firebase deploy` sin `--only`.

### Despliegue pendiente de las fases 1-7 (en este orden)
Al cerrar la Fase 7 nada del plan estaba desplegado. El **2026-12-16** se hicieron los pasos 2 y 3, salvo `checkWhitelist`, porque el proyecto seguía en Firebase Auth sin Identity Platform. En producción están ahora las reglas de las fases y ocho funciones: `deleteMyAccount`, `onChatCreated`, `onDuelCreated`, `onDuelUpdated`, `onEventCreated`, `restoreBackup`, `closeExpiredDuels` y `migratePrivacy`. Mientras falte `checkWhitelist`, los registros no se filtran por la lista blanca: la app nueva no la comprueba y las reglas ya no dejan leerla a los clientes.
1. ⏳ Consola → Authentication → Settings: pasar a **Identity Platform**. Sin esto, falla el deploy de `checkWhitelist` (es una *blocking function*). Después, `firebase deploy --only functions:checkWhitelist`.
2. ✅ (2026-12-16, salvo `checkWhitelist`) `firebase deploy --only functions`: crea `restoreBackup`, `closeExpiredDuels`, `migratePrivacy` y `checkWhitelist`, y actualiza las demás. El primer deploy activó la API de Cloud Scheduler, que necesita `closeExpiredDuels`.
3. ✅ (2026-12-16) `firebase deploy --only firestore:rules`. Tiene que ir antes del APK nuevo: con las reglas viejas no se puede escribir `users/{uid}/private`, así que el registro fallaría y dejaría una cuenta de Auth sin documento.
4. Publicar el APK nuevo. Va después de las Functions porque restaurar una copia llama a `restoreBackup`.
5. Panel de admin → «Migrar datos privados». Volver a lanzarlo cuando todos hayan actualizado la app.
6. **App Check**: registrar Play Integrity (con la SHA-256) en la app `com.kkpenco.app` y **no** exigirlo hasta que las métricas muestren tokens verificados desde el APK real: con un APK instalado a mano, Play Integrity puede fallar.
7. `anonymous: false` de `firebase.json` solo se aplica con `firebase deploy --only auth`, o desactivándolo a mano en la consola.
8. Restringir la API key por paquete y SHA-1 en Google Cloud (SEG-9, manual).

### Requisitos de Google Play (2026-12-23)
Tenía que ir **antes** de repartir la app nueva: con las reglas anteriores denunciar fallaba, y con las Functions anteriores seguían llegando los avisos de los bloqueados.
1. ✅ (2026-12-23) `firebase deploy --only firestore:rules` (colección `reports`).
2. ✅ (2026-12-23) `firebase deploy --only functions:deleteMyAccount,functions:onEventCreated,functions:onChatCreated,functions:onDuelCreated,functions:onDuelUpdated`.
3. ✅ (2026-12-23) `firebase deploy --only functions:deleteMyAccount,functions:deleteUserAccount` (borrar cuentas desde el panel, y sacar el correo de la lista blanca al borrar).
4. ⏳ Asignar un admin: sin él nadie puede leer las denuncias ni borrar cuentas ajenas.

Lo que falta para publicar está en [[Pendientes, riesgos y hallazgos#Pendientes para publicar en Google Play]].

> [!tip] Antes de desplegar, `git status`
> Un `firebase init` sin commitear (2026-09-17) llegó a sobrescribir las reglas, los índices y `firebase.json`, y se restauró el 2026-12-10. Antes de un deploy, comprueba que esos ficheros no tienen cambios inesperados. Ver [[Pendientes, riesgos y hallazgos#✅ 1. Configuración de Firebase sobrescrita en el working tree (resuelto)]].

## CI: GitHub Actions (`.github/workflows/build.yml`)
- Se lanza con `push` a `main`, con cada PR a `main` y con `workflow_dispatch`.
- Trabajo **`build`**: `ubuntu-latest`, Java 17 (Temurin), Flutter **3.44.4** stable con caché. Pasos: `flutter pub get` → `flutter analyze --no-fatal-infos` → `flutter test --coverage` → cobertura mínima de `lib/` (`MIN_COVERAGE`) → `flutter build apk --release` → sube `app-release.apk` como artefacto.
- Trabajo **«Tests de reglas y Cloud Functions (emulador)»**: Java 21 y Node 22. Ejecuta `rules_tests/` contra los emuladores de Firestore, Auth, Functions y Storage (proyecto `demo-kkpenco`).
- Sin `key.properties`, la CI firma el APK con la clave *debug* (ver `build.gradle.kts`). Sirve para validar, no para publicar.

## Git
- Remoto: `origin` en GitHub (`kkpenco`). Rama principal: `main`.
- Cada fase del plan entra por un PR desde su rama (`faseN/...`), con la CI en verde, y la rama se borra al mergear. Las ramas viejas ya mergeadas se borraron el 2026-12-15: solo queda `main`, en local y en `origin`.
- `git` avisa de *dubious ownership* porque el disco `G:` viene de otro usuario de Windows. Para leer sin tocar la config global: `git -c safe.directory=<ruta> …`. Para dejarlo arreglado: `git config --global --add safe.directory G:/Backup_2026/Escritorio/PROYECTOS/KKpenco`.
