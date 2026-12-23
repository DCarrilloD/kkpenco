---
tags: [kkpenco, revision, riesgos]
aliases: [Hallazgos, Riesgos, Revisión 2026-12-10]
---
# Pendientes, riesgos y hallazgos

Resultado de revisar el código el **2026-12-10** (HEAD `9c1240b` + working tree). Cada punto indica dónde estaba la evidencia; los números de línea son los de entonces y ya no coinciden tras el refactor de la Fase 7. En aquella revisión no se cambió código salvo el punto 1 (configuración de Firebase); lo demás se arregló después, en el plan de desarrollo (ver el aviso de abajo).

Leyenda: 🔴 crítico · 🟠 importante · 🟡 a tener en cuenta · 🟢 menor o limpieza · ✅ resuelto

> [!info] Estado al cerrar la Fase 7 (PR 7.8)
> Casi todos los puntos se resolvieron en el [[Plan de desarrollo (propuesto 2026-12-10)]]. Cada uno indica la fase y, salvo el 1 (que se arregló restaurando los ficheros, sin commit), el commit. «Sin desplegar» quiere decir que el arreglo depende de las reglas o de las Functions, que aún no están en producción: ver [[Comandos, build y despliegue#Despliegue pendiente de las fases 1-7 (en este orden)]]. Debajo de cada aviso se conserva el diagnóstico original.

---

## ✅ 1. Configuración de Firebase sobrescrita en el working tree (resuelto)
> [!success] Resuelto el 2026-12-10
> Se restauraron `firebase.json`, `firestore.rules` y `firestore.indexes.json` a la versión de HEAD con `git restore` y se borró `flutter_app/index.html`. Todo era contenido de plantilla de `firebase init`, sin nada propio. **Hosting nunca se llegó a desplegar**: no existía la caché `flutter_app/.firebase/`.
> **Comprobado el 2026-12-10:** las reglas de producción son las buenas, no la plantilla.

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

## ✅ 2. Las cuentas de Google no podían borrarse ni cambiar el email (resuelto)
> [!success] Resuelto en la Fase 5 (BUG-3, `f5de5a3`)
> `reauthenticate` confirma con Google las cuentas sin contraseña (`reauthenticateWithProvider`), y el perfil oculta «cambiar contraseña» cuando `usesPassword` es `false`. Ver [[AuthService]].
- `AuthService.reauthenticate`, `changePassword`, `changeEmail` y `deleteMyAccountRemote` usan `EmailAuthProvider.credential(password)` (`auth_service.dart:330-482`).
- El diálogo de borrado del perfil pide la contraseña (`profile_screen.dart:1434+`).
- Una cuenta creada **solo con Google** no tiene contraseña: no puede autodestruirse (lo que además choca con el derecho de supresión) ni cambiar el email.
- **Arreglo:** detectar el proveedor (`user.providerData`) y reautenticar con `reauthenticateWithProvider(GoogleAuthProvider())`. En esas cuentas, ocultar "cambiar contraseña".

## ✅ 3. Registro abierto y whitelist decorativa (resuelto, sin desplegar)
> [!success] Resuelto en la Fase 4 (SEG-1, `a98d08b`)
> La función `checkWhitelist` (`beforeUserCreated`) rechaza en el servidor los registros que no están en `authorized_emails`. Llegó junto con App Check. Para desplegarla hace falta pasar antes el proyecto a Identity Platform.
Cualquiera con el APK puede registrarse (más fácil aún con Google) y leer todos los eventos, el chat, las fotos y los perfiles. Está pospuesto a propósito. Ver [[Plan de mejoras v2 (pendiente)]] y [[Panel de administración y whitelist]].

## ✅ 4. Borrar una KK no deshacía sus efectos secundarios (resuelto)
> [!success] Resuelto en la Fase 3 (BUG-4, `813b9e9`)
> `deleteEvent` recalcula con el historial y, en una transacción, devuelve los K$, reescribe `achStats` y las rachas, retira los logros que ya no se cumplen y quita el punto de duelo. Ver [[DatabaseService#deleteEvent]].
`deleteEvent` (`database_service.dart:462-542`) solo resta `poopCount` y `monthly_stats`. **No revierte:**
- los **Kakadólares** ganados (15-35 por KK);
- `achStats` (total, peso, horas…), que alimentan los logros;
- el **punto de duelo** que sumó `_updateActiveDuelsCount`.

Así que *registrar y borrar en menos de 5 minutos* sirve para farmear monedas, logros y duelos. Entre amigos es un "exploit" divertido, pero también desvirtúa el ranking de duelos.

## ✅ 5. Las rachas guardadas se quedaban viejas (resuelto)
> [!success] Resuelto en la Fase 3 (BUG-6, `813b9e9`)
> `KKEvent.displayStreak` da la racha por rota al pintarla si el último registro es de antes de ayer.
`currentStreak` solo se recalcula al registrar o borrar (`addEvent` y `_updateUserStreaks`). El ranking, el perfil (`getUserStreaks`) y el widget El Vigía muestran el valor guardado aunque hayan pasado días sin registrar. **Arreglo:** al pintar, considerar la racha rota si `lastPoop` es anterior a ayer. Ver [[Rachas]].

## ✅ 6. Duelos que no caducaban solos (resuelto, desplegado el 2026-12-16)
> [!success] Resuelto en la Fase 3 (`4827681`)
> La función programada `closeExpiredDuels` cierra cada día a las 04:00 los duelos vencidos.
Que un duelo venza solo se comprueba cuando un participante registra una KK. Los duelos `active` pasados de fecha y los `pending` sin aceptar se quedan así para siempre. **Arreglo:** una función programada (`onSchedule`) diaria, o comprobarlo al leer. Ver [[Ranking, duelos y empujones]].

## ✅ 7. Logros imposibles desde la UI (resuelto)
> [!success] Resuelto en la Fase 5 (BUG-8, `263457a`)
> El tracker tiene otra vez selectores de color y dificultad, así que esos logros y el bonus por dificultad vuelven a ser alcanzables.
El tracker (`tracker_screen.dart:451-457`) y el widget (`main.dart:123-125`) fijan **color Marrón** y **dificultad 3**. Por eso `poop_rainbow`, `perfect_attendance` y `hard_worker` son inalcanzables, y el bonus de +5 K$ por dificultad ≥ 4 no se da nunca. **Opciones:** añadir los selectores al tracker o retirar esos logros. Ver [[Logros]].

## 🟡 8. Modelo de confianza de las reglas (mitigado, desplegado el 2026-12-16)
> [!note] Mitigado en la Fase 4 (SEG-2, `8696480`)
> Las reglas limitan ahora cada escritura: el dueño solo mueve `poopCount` de uno en uno, `duelsCompleted` sube de uno en uno, los K$ suben como mucho 5000 por escritura y las skins solo se desbloquean pagando. Un rival solo puede sumar 1 a `duelsCompleted` y dar el logro `duelist`. Sigue siendo un modelo de confianza dentro de esos límites, y el tope diario del chat lo aplica el cliente, no las reglas.
El dueño puede escribir cualquier campo de su doc salvo `role` (`kcoins`, `poopCount`, `achievements`, rachas), y cualquiera puede tocar `duelsCompleted` y `achievements` de otro. Es aceptable para un grupo de amigos, pero conviene saberlo. Ver [[Reglas de seguridad]].

## ✅ 9. Push a un solo dispositivo por usuario (resuelto; Functions desplegadas el 2026-12-16, falta el APK nuevo)
> [!success] Resuelto en la Fase 4 (`fe0ea4f`)
> Los tokens van en un array `fcmTokens` dentro de `users/{uid}/private/data`, y las Functions envían a todos. Ver [[Notificaciones push]] (la nota es anterior al cambio).
`users.fcmToken` es un string (`database_service.dart:1144`): si alguien usa dos móviles, solo recibe avisos el último. **Arreglo:** un array o una subcolección de tokens. Ver [[Notificaciones push]].

## ✅ 10. `firebase_options.dart` apuntaba a la app Android antigua (resuelto)
> [!success] Resuelto el 2026-12-14 (Fase 5, ARQ-8, `b151e09`)
> `firebase_options.dart` y `firebase.json` usan ya el `appId` `…:android:b9bffe52…` de `com.kkpenco.app`, el mismo de `google-services.json`. Solo cambiaba el `appId`: clave, proyecto y bucket ya coincidían. Ver [[Configuración Android y firma]].

## ✅ 11. La firma de release caía a debug sin avisar (resuelto)
> [!success] Resuelto el 2026-12-14 (Fase 5, SEG-7, `d2d7b56`)
> Sin `key.properties`, `bundleRelease` (el AAB para Play) falla antes de compilar. El APK de release sí se sigue firmando con la clave de debug, para la CI. R8 (minify y shrink de recursos) ya lo activaba el plugin de Flutter en release.

## ✅ 12. Código muerto o dormido (resuelto)
> [!success] Resuelto en la Fase 4 y en la Fase 7
> `game_challenge`, `updateChallengeAttempts` y los providers de Riverpod se borraron en el PR 7.1 (`9d43e88`), y `AuthService.deleteAccount`, en el PR 7.6. `anonymous: false` está en `firebase.json` desde la Fase 4, pero solo se aplica con `firebase deploy --only auth`.
- `ChatMessage.type == 'game_challenge'` y `DatabaseService.updateChallengeAttempts` no tienen ningún llamador.
- `lib/providers/auth_provider.dart` (Riverpod) no tiene `ProviderScope`.
- `AuthService.deleteAccount` solo se usa en mock.
- `firebase.json` → `auth.providers.anonymous: true`, aunque la app no usa el login anónimo.

## ✅ 13. Documentación desactualizada (resuelto)
> [!success] Resuelto en el PR 7.8 (CAL-4)
> `CLAUDE.md` y el `README` están al día, y los comentarios que citaban los planes borrados apuntan ahora a las notas del vault.
| Dónde | Dice | Realidad |
|---|---|---|
| `CLAUDE.md` | "el primer usuario es admin" | Siempre `role: 'user'`; el admin se asigna a mano |
| `CLAUDE.md` | transición con `AnimatedSwitcher` | `IndexedStack` + `AnimatedBuilder` |
| `CLAUDE.md` | Flutter ↔ Flame por `GameWidget.overlays` | Callbacks + `FlameGameHost` |
| `CLAUDE.md` | `database_service.dart` ~2100 líneas | 2496 |
| `flutter_app/README.md` | Plantilla por defecto de Flutter | Sin documentación real (este vault la sustituye) |
| comentarios del código | "mejora 2.1 de PLAN_MEJORAS.md" | Los planes se han movido a [[Resumen y estado de los planes]] |

## 🟢 14. Orden del repositorio
- ✅ `Skill/` y `recursos/` están en `.gitignore` (`702a562`).
- ✅ La rama `fase5-deps` se borró. Quedan otras ramas viejas ya mergeadas: ver [[Comandos, build y despliegue#Git]].
- `git` da *dubious ownership* en `G:`: ver [[Comandos, build y despliegue#Git]].

---

## Pendientes de esta revisión
- [x] **Comprobar si en septiembre se desplegaron las reglas de plantilla** (punto 1). Comprobado el 2026-12-10: no se desplegaron. El fichero local ya está bien, pero no se sabe qué reglas hay en producción, porque ni el CLI ni el MCP de Firebase tenían sesión. Cómo comprobarlo:
  - si la app ha funcionado con normalidad desde el 2026-09-17, no se desplegaron;
  - consola de Firebase → Firestore → Reglas → historial de versiones;
  - o con `firebase login` y pedirle a Claude que lea las reglas desplegadas.

  Si producción tuviera la plantilla, desde `flutter_app/`: `firebase deploy --only firestore:rules,firestore:indexes`.

## Pendientes para publicar en Google Play
- [x] Denunciar mensajes y usuarios, y bloquear (2026-12-23)
- [x] Desplegar las reglas y las Functions (2026-12-23)
- [x] Aceptar los términos antes de entrar (2026-12-23)
- [x] Política de privacidad y términos dentro de la app (2026-12-23). Falta que el responsable los revise
- [x] No usar la ubicación por IP (2026-12-23)
- [ ] **URL pública** de la política de privacidad: Play Console la exige
- [ ] **URL pública** para pedir el borrado de la cuenta
- [ ] Asignar un admin: sin él nadie puede leer las denuncias
- [ ] Versión nueva del AAB: la 5.4.4+20 no lleva nada de esto
- [ ] Comprobar la región del bucket de Storage: la política dice que los servidores están en Estados Unidos (Firestore y las Functions sí, en `us-central1`)

## Pendientes heredados de los planes
Ver [[Resumen y estado de los planes]]:
- [ ] Prueba E2E manual en un Android real
- [ ] Checklist manual de los 5 widgets (4.4)
- [ ] Validar FPS y batería de los minijuegos en Android real
- [ ] Alerta de presupuesto de ~5 € en Google Cloud
- [x] Whitelist (2.3): hecha en la Fase 4, sin desplegar
- [ ] Comprobar el plan B de Google en el móvil con ROM custom
