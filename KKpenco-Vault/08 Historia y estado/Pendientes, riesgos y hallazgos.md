---
tags: [kkpenco, revision, riesgos]
aliases: [Hallazgos, Riesgos, Revisión 2026-12-10]
---
# Pendientes, riesgos y hallazgos

Resultado de revisar el código el **2026-12-10** (HEAD `9c1240b` + working tree). Cada punto indica dónde está la evidencia. **No se ha cambiado código**: esto es un diagnóstico. La única corrección aplicada es la del punto 1 (configuración de Firebase).

Leyenda: 🔴 crítico · 🟠 importante · 🟡 a tener en cuenta · 🟢 menor o limpieza · ✅ resuelto

---

## ✅ 1. Configuración de Firebase sobrescrita en el working tree (resuelto)
> [!success] Resuelto el 2026-12-10
> Se restauraron `firebase.json`, `firestore.rules` y `firestore.indexes.json` a la versión de HEAD con `git restore` y se borró `flutter_app/index.html`. Todo era contenido de plantilla de `firebase init`, sin nada propio. **Hosting nunca se llegó a desplegar**: no existía la caché `flutter_app/.firebase/`.
> **Queda por confirmar** si en septiembre se desplegaron las reglas de plantilla. Si la app ha funcionado con normalidad desde entonces, no se desplegaron. Para salir de dudas: consola de Firebase → Firestore → Reglas → historial. Si las de producción fueran la plantilla, hay que volver a desplegar con `firebase deploy --only firestore:rules,firestore:indexes`.

**Evidencia** (cambios sin commitear del 2026-09-17, `git status`):
- `flutter_app/firestore.rules` → una sola línea de plantilla: `match /groups/{groupId}/members/{memberEmail} { allow read, write: if true; }`. Se pierden **las 119 líneas de reglas reales**.
- `flutter_app/firestore.indexes.json` → `"indexes": []`. Se pierden los índices de `events` y `duels`.
- `flutter_app/firebase.json` → añade `hosting` con **`"public": "."`** (todo `flutter_app/`) y cambia `location` a `eur3`.
- Aparece `flutter_app/index.html` sin trackear: la página "Welcome to Firebase Hosting".

**Qué pasaría si se despliega** (`firebase deploy` sin `--only`):
- Firestore denegaría **todo** salvo una colección `groups` que no existe → la app deja de funcionar. Y al revés de lo que parece, esa colección `groups` quedaría **abierta a cualquiera**.
- Hosting publicaría la carpeta `flutter_app/` entera (código, `google-services.json`, la config de `functions/`…).
- Las queries con índice compuesto fallarían.

**Qué se hizo:** `git restore flutter_app/firebase.json flutter_app/firestore.rules flutter_app/firestore.indexes.json` y borrar `flutter_app/index.html`. Si algún día se quiere probar Hosting, mejor hacerlo en otra carpeta o en otro proyecto.

## 🟠 2. Las cuentas de Google no pueden borrarse ni cambiar email o contraseña
- `AuthService.reauthenticate`, `changePassword`, `changeEmail` y `deleteMyAccountRemote` usan `EmailAuthProvider.credential(password)` (`auth_service.dart:330-482`).
- El diálogo de borrado del perfil pide la contraseña (`profile_screen.dart:1434+`).
- Una cuenta creada **solo con Google** no tiene contraseña: no puede autodestruirse (lo que además choca con el derecho de supresión) ni cambiar el email.
- **Arreglo:** detectar el proveedor (`user.providerData`) y reautenticar con `reauthenticateWithProvider(GoogleAuthProvider())`. En esas cuentas, ocultar "cambiar contraseña".

## 🟠 3. Registro abierto y whitelist decorativa (ítem 2.3 del plan v2)
Cualquiera con el APK puede registrarse (más fácil aún con Google) y leer todos los eventos, el chat, las fotos y los perfiles. Está pospuesto a propósito. Ver [[Plan de mejoras v2 (pendiente)]] y [[Panel de administración y whitelist]].

## 🟡 4. Borrar una KK no deshace sus efectos secundarios
`deleteEvent` (`database_service.dart:462-542`) solo resta `poopCount` y `monthly_stats`. **No revierte:**
- los **Kakadólares** ganados (15-35 por KK);
- `achStats` (total, peso, horas…), que alimentan los logros;
- el **punto de duelo** que sumó `_updateActiveDuelsCount`.

Así que *registrar y borrar en menos de 5 minutos* sirve para farmear monedas, logros y duelos. Entre amigos es un "exploit" divertido, pero también desvirtúa el ranking de duelos.

## 🟡 5. Las rachas guardadas se quedan viejas
`currentStreak` solo se recalcula al registrar o borrar (`addEvent` y `_updateUserStreaks`). El ranking, el perfil (`getUserStreaks`) y el widget El Vigía muestran el valor guardado aunque hayan pasado días sin registrar. **Arreglo:** al pintar, considerar la racha rota si `lastPoop` es anterior a ayer. Ver [[Rachas]].

## 🟡 6. Duelos que no caducan solos
Que un duelo venza solo se comprueba cuando un participante registra una KK. Los duelos `active` pasados de fecha y los `pending` sin aceptar se quedan así para siempre. **Arreglo:** una función programada (`onSchedule`) diaria, o comprobarlo al leer. Ver [[Ranking, duelos y empujones]].

## 🟡 7. Logros imposibles desde la UI
El tracker (`tracker_screen.dart:451-457`) y el widget (`main.dart:123-125`) fijan **color Marrón** y **dificultad 3**. Por eso `poop_rainbow`, `perfect_attendance` y `hard_worker` son inalcanzables, y el bonus de +5 K$ por dificultad ≥ 4 no se da nunca. **Opciones:** añadir los selectores al tracker o retirar esos logros. Ver [[Logros]].

## 🟡 8. Modelo de confianza de las reglas
El dueño puede escribir cualquier campo de su doc salvo `role` (`kcoins`, `poopCount`, `achievements`, rachas), y cualquiera puede tocar `duelsCompleted` y `achievements` de otro. Es aceptable para un grupo de amigos, pero conviene saberlo. Ver [[Reglas de seguridad]].

## 🟡 9. Push a un solo dispositivo por usuario
`users.fcmToken` es un string (`database_service.dart:1144`): si alguien usa dos móviles, solo recibe avisos el último. **Arreglo:** un array o una subcolección de tokens. Ver [[Notificaciones push]].

## ✅ 10. `firebase_options.dart` apuntaba a la app Android antigua (resuelto)
> [!success] Resuelto el 2026-12-14 (Fase 5, ARQ-8)
> `firebase_options.dart` y `firebase.json` usan ya el `appId` `…:android:b9bffe52…` de `com.kkpenco.app`, el mismo de `google-services.json`. Solo cambiaba el `appId`: clave, proyecto y bucket ya coincidían. Ver [[Configuración Android y firma]].

## ✅ 11. La firma de release caía a debug sin avisar (resuelto)
> [!success] Resuelto el 2026-12-14 (Fase 5, SEG-7)
> Sin `key.properties`, `bundleRelease` (el AAB para Play) falla antes de compilar. El APK de release sí se sigue firmando con la clave de debug, para la CI. R8 (minify y shrink de recursos) ya lo activaba el plugin de Flutter en release.

## 🟢 12. Código muerto o dormido (no se ha borrado, solo se señala)
- `ChatMessage.type == 'game_challenge'` y `DatabaseService.updateChallengeAttempts` no tienen ningún llamador.
- `lib/providers/auth_provider.dart` (Riverpod) no tiene `ProviderScope`.
- `AuthService.deleteAccount` solo se usa en mock.
- `firebase.json` → `auth.providers.anonymous: true`, aunque la app no usa el login anónimo.

## 🟢 13. Documentación desactualizada
| Dónde | Dice | Realidad |
|---|---|---|
| `CLAUDE.md` | "el primer usuario es admin" | Siempre `role: 'user'`; el admin se asigna a mano |
| `CLAUDE.md` | transición con `AnimatedSwitcher` | `IndexedStack` + `AnimatedBuilder` |
| `CLAUDE.md` | Flutter ↔ Flame por `GameWidget.overlays` | Callbacks + `FlameGameHost` |
| `CLAUDE.md` | `database_service.dart` ~2100 líneas | 2496 |
| `flutter_app/README.md` | Plantilla por defecto de Flutter | Sin documentación real (este vault la sustituye) |
| comentarios del código | "mejora 2.1 de PLAN_MEJORAS.md" | Los planes se han movido a [[Resumen y estado de los planes]] |

## 🟢 14. Orden del repositorio
- Carpetas sin trackear: `Skill/` (ajena a la app) y `recursos/` (¿commitear o ignorar?).
- La rama `fase5-deps` (local y remota) ya está mergeada: se puede borrar.
- `git` da *dubious ownership* en `G:`: ver [[Comandos, build y despliegue#Git]].

---

## Pendientes de esta revisión
- [ ] **Comprobar si en septiembre se desplegaron las reglas de plantilla** (punto 1). El fichero local ya está bien, pero no se sabe qué reglas hay en producción, porque ni el CLI ni el MCP de Firebase tenían sesión. Cómo comprobarlo:
  - si la app ha funcionado con normalidad desde el 2026-09-17, no se desplegaron;
  - consola de Firebase → Firestore → Reglas → historial de versiones;
  - o con `firebase login` y pedirle a Claude que lea las reglas desplegadas.

  Si producción tuviera la plantilla, desde `flutter_app/`: `firebase deploy --only firestore:rules,firestore:indexes`.

## Pendientes heredados de los planes
Ver [[Resumen y estado de los planes]]:
- [ ] Prueba E2E manual en un Android real
- [ ] Checklist manual de los 5 widgets (4.4)
- [ ] Validar FPS y batería de los minijuegos en Android real
- [ ] Alerta de presupuesto de ~5 € en Google Cloud
- [ ] Whitelist (2.3), pospuesta a propósito
- [ ] Comprobar el plan B de Google en el móvil con ROM custom
