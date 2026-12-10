---
tags: [kkpenco, android, release]
aliases: [Firma, SHA, applicationId, Play Store]
---
# Configuración Android y firma

## Identidad
- **`applicationId` / `namespace`:** `com.kkpenco.app`
- `minSdk`, `compileSdk` y `targetSdk` son los valores por defecto de Flutter (`flutter.*`). `versionCode` y `versionName` salen de `pubspec.yaml`.
- Java/Kotlin **17**. Gradle 8.14.
- `MainActivity` con `launchMode="singleTop"`, necesario para los deep links de los widgets mientras la app está abierta.

## Permisos (`AndroidManifest.xml`)
`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `INTERNET`, `USE_BIOMETRIC`, `USE_FINGERPRINT` y `POST_NOTIFICATIONS`.

Receptores registrados: `HomeWidgetBackgroundReceiver` + `HomeWidgetBackgroundService` (para el isolate) y los 5 `*WidgetProvider`. Ver [[Widgets de escritorio]].

## Firma
- `android/key.properties` + `android/app/kkpenco-key.jks`. Los dos los ignora `android/.gitignore` (`key.properties`, `**/*.jks`), así que **solo existen en este disco**. Haz copia de seguridad del keystore.
- `build.gradle.kts`: **si no existe `key.properties`, el build de release se firma con la clave de debug sin avisar**. Es útil para la CI, pero cuidado al publicar.
- **Play App Signing:** Play vuelve a firmar los AAB con la clave de Google. La clave local es la *upload key*.

## Firebase y Google Sign-In
- En el proyecto Firebase hay **dos apps Android**: `com.example.kkpenco` (la antigua) y **`com.kkpenco.app`** (la real).
- **SHA registradas** en `com.kkpenco.app`: SHA-1 y SHA-256 de **debug**, de **release** (`kkpenco-key.jks`) y de **Play App Signing**. Sin la de Play, el login con Google se quedaba cargando en las instalaciones desde Play Store.
- `google-services.json` está actualizado para la app real, con los clientes OAuth.

> [!warning] A revisar: `firebase_options.dart`
> `firebase_options.dart` (y `firebase.json`) siguen apuntando al `appId` **`…:android:a27fdc46…`**, que es la app **antigua** `com.example.kkpenco`, aunque el paquete es `com.kkpenco.app`. Funciona porque comparten proyecto y API key, pero lo coherente sería regenerarlo con `flutterfire configure` para `com.kkpenco.app`. Ver [[Pendientes, riesgos y hallazgos]].

## El problema de Google Sign-In en una ROM custom (2026-07-07/08)
1. Primer fallo: no había **ninguna SHA** registrada → se registraron en la app correcta (`4176a3a`).
2. Segundo fallo: faltaba la SHA de **Play App Signing** → se registró.
3. Tercer fallo: en el móvil de pruebas (ROM tipo Lineage), **Credential Manager no llega a dibujar el selector** (`result code=-92`) y `authenticate()` se queda colgado. En un emulador con GMS de serie funciona.
4. Solución: un **timeout de 12 s** y un **plan B con el flujo web** (`signInWithProvider`, Custom Tab) en `e853015`. Ver [[AuthService]].

> [!todo] Pendiente
> Confirmar en el móvil con ROM custom que, pasados unos 12 s, se abre el navegador y se completa el login.
