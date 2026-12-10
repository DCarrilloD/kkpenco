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
flutter analyze                          # lint (flutter_lints 6)
flutter test                             # 47 tests, todos en modo mock
flutter test test/admin_logic_test.dart  # un solo fichero
```

## Release Android
```bash
flutter build apk --release              # APK (lo que genera la CI)
flutter build appbundle --release        # AAB para Play Console
```
- La versión sale de `pubspec.yaml` (`version: X.Y.Z+N`). Cada release lleva su propio commit, `chore(release): version …`.
- En la raíz quedan los `.aab` subidos: `5.2.3+11`, `5.3.0+12` y `5.4.0+13`. Están ignorados por git.
- **Firma:** `android/key.properties` + `android/app/kkpenco-key.jks`. Los dos están en `.gitignore` y solo existen en local. Ver [[Configuración Android y firma]].
- **Distribución:** Play Console, prueba interna. Play App Signing vuelve a firmar con la clave de Google, así que su SHA también tiene que estar registrada en Firebase para que funcione Google Sign-In.

## Firebase (desde `flutter_app/`)
```bash
firebase deploy --only firestore:rules      # reglas de Firestore
firebase deploy --only firestore:indexes    # índices compuestos
firebase deploy --only storage              # reglas de Storage
cd functions && npm install && cd ..
firebase deploy --only functions            # Cloud Functions (Node 22, us-central1)
```

> [!tip] Antes de desplegar, `git status`
> Un `firebase init` sin commitear (2026-09-17) llegó a sobrescribir las reglas, los índices y `firebase.json`, y se restauró el 2026-12-10. Antes de un deploy, comprueba que esos ficheros no tienen cambios inesperados. Ver [[Pendientes, riesgos y hallazgos#✅ 1. Configuración de Firebase sobrescrita en el working tree (resuelto)]].

## CI: GitHub Actions (`.github/workflows/build.yml`)
- Se lanza con `push` a `main` y con `workflow_dispatch`.
- `ubuntu-latest`, Java 17 (Temurin), Flutter **3.44.4** stable con caché.
- Pasos: `flutter pub get` → `flutter analyze --no-fatal-infos` → `flutter test` → `flutter build apk --release` → sube `app-release.apk` como artefacto.
- Sin `key.properties`, la CI firma el APK con la clave *debug* (ver `build.gradle.kts`). Sirve para validar, no para publicar.

## Git
- Remoto: `origin` en GitHub (`kkpenco`). Rama principal: `main`.
- Queda la rama `fase5-deps` (local y remota), ya mergeada: se puede borrar.
- `git` avisa de *dubious ownership* porque el disco `G:` viene de otro usuario de Windows. Para leer sin tocar la config global: `git -c safe.directory=<ruta> …`. Para dejarlo arreglado: `git config --global --add safe.directory G:/Backup_2026/Escritorio/PROYECTOS/KKpenco`.
