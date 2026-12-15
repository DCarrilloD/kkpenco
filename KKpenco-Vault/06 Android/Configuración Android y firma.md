---
tags: [kkpenco, android, release]
aliases: [Firma, SHA, applicationId, Play Store]
---
# Configuración Android y firma

## Identidad
- **`applicationId` / `namespace`:** `com.kkpenco.app`
- `minSdk`, `compileSdk` y `targetSdk` son los valores por defecto de Flutter (`flutter.*`). `versionCode` y `versionName` salen de `pubspec.yaml`.
- Java/Kotlin **17**. Gradle 8.14, Android Gradle Plugin 8.11.1 y Kotlin 2.3.20.
- Kotlin 2.3 ya no admite `kotlinOptions.jvmTarget`: `app/build.gradle.kts` usa el bloque `kotlin { compilerOptions { jvmTarget = JVM_17 } }`, como la plantilla de Flutter 3.44 (Fase 7.7). Kotlin subió de 2.2 porque el BoM 35 de Firebase trae metadatos de Kotlin 2.4.
- Plugins de Gradle: `google-services` 4.6.0 y `firebase-crashlytics` 3.0.8 (Crashlytics, Fase 2).
- Build local en Windows: hace falta el JDK 17 (el `jbr` de Android Studio es JDK 25 y Gradle 8.14 no lo admite) y `flutter build apk --release --android-project-arg=kotlin.incremental=false`, porque el proyecto (disco G:) y la caché de pub (disco C:) están en raíces distintas. Ver [[Comandos, build y despliegue]].
- `MainActivity` con `launchMode="singleTop"`, necesario para los deep links de los widgets mientras la app está abierta.

## Permisos (`AndroidManifest.xml`)
`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `INTERNET`, `USE_BIOMETRIC`, `USE_FINGERPRINT` y `POST_NOTIFICATIONS`.

Receptores registrados: `HomeWidgetBackgroundReceiver` + `HomeWidgetBackgroundService` (para el isolate) y los 5 `*WidgetProvider`. Ver [[Widgets de escritorio]].

## Firma
- `android/key.properties` + `android/app/kkpenco-key.jks`. Los dos los ignora `android/.gitignore` (`key.properties`, `**/*.jks`), así que **solo existen en este disco**. Haz copia de seguridad del keystore.
- `build.gradle.kts`: si no existe `key.properties`, el **APK** de release se firma con la clave de debug (útil para la CI), pero el **AAB** (`bundleRelease`) falla antes de compilar (SEG-7, Fase 5).
- **Play App Signing:** Play vuelve a firmar los AAB con la clave de Google. La clave local es la *upload key*.

## Firebase y Google Sign-In
- En el proyecto Firebase hay **dos apps Android**: `com.example.kkpenco` (la antigua) y **`com.kkpenco.app`** (la real).
- **SHA registradas** en `com.kkpenco.app`: SHA-1 y SHA-256 de **debug**, de **release** (`kkpenco-key.jks`) y de **Play App Signing**. Sin la de Play, el login con Google se quedaba cargando en las instalaciones desde Play Store.
- `google-services.json` está actualizado para la app real, con los clientes OAuth.

> [!success] `firebase_options.dart` corregido (2026-12-14, Fase 5)
> `firebase_options.dart` y `firebase.json` apuntaban al `appId` `…:android:a27fdc46…`, la app **antigua** `com.example.kkpenco`. Ahora usan `…:android:b9bffe52…`, la de `com.kkpenco.app`, como `google-services.json`. Sin `key.properties`, el AAB de release falla en vez de firmarse con debug. Ver [[Pendientes, riesgos y hallazgos]].

## El problema de Google Sign-In en una ROM custom (2026-07-07/08)
1. Primer fallo: no había **ninguna SHA** registrada → se registraron en la app correcta (`4176a3a`).
2. Segundo fallo: faltaba la SHA de **Play App Signing** → se registró.
3. Tercer fallo: en el móvil de pruebas (ROM tipo Lineage), **Credential Manager no llega a dibujar el selector** (`result code=-92`) y `authenticate()` se queda colgado. En un emulador con GMS de serie funciona.
4. Solución: un **timeout de 12 s** y un **plan B con el flujo web** (`signInWithProvider`, Custom Tab) en `e853015`. Ver [[AuthService]].

> [!todo] Pendiente
> Confirmar en el móvil con ROM custom que, pasados unos 12 s, se abre el navegador y se completa el login.
