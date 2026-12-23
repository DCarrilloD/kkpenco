---
tags: [kkpenco, firebase, auth]
aliases: [Autenticación, auth_service.dart, Google Sign-In]
---
# AuthService

`lib/services/auth_service.dart` (572 líneas). Envuelve **Firebase Auth**, el documento `users/{uid}` y el privado `users/{uid}/private/data` (email y tokens FCM, que solo lee el dueño). También declara la bandera global `useMockData` (ver [[Modo simulación (mock)]]).

## API

| Método | Qué hace |
|---|---|
| `userChanges` | Stream de `AppUser?` (`authStateChanges` mapeado). En mock, un `StreamController` |
| `currentUser` | Usuario actual (`displayName`, si falta, pasa a "Sin Nombre") |
| `getUserProfile(uid)` | Lee `users/{uid}` |
| `signUp(username, email, password)` | Crea el usuario en Auth (la función `checkWhitelist` lo rechaza si el email no está en la lista blanca), `updateDisplayName` y, en un batch, el doc `users` con `role: 'user'` y el email en `private/data`. Traduce los errores al español |
| `signIn(email, password)` | Login con email y contraseña |
| `signInWithGoogle()` | Login con Google, con plan B por navegador (ver abajo) |
| `updateProfile(displayName?, avatarImage?)` | Sube el avatar a `avatars/{uid}.jpg` (`image/jpeg`) y actualiza Auth y Firestore |
| `signOut()` | Vacía la caché de eventos del grupo y cierra la sesión de Google (si se usó) y la de Firebase |
| `changeEmail(currentPassword?, newEmail)` | Reautentica → `verifyBeforeUpdateEmail`. **No** escribe en Firestore. `currentPassword` es `null` en las cuentas de Google |
| `changePassword(currentPassword, newPassword)` | Reautentica → `updatePassword`. Solo para cuentas con contraseña |
| `reauthenticate(password?)` | Con contraseña, `EmailAuthProvider.credential`; en las cuentas de Google, `reauthenticateWithProvider` con la cuenta de la sesión como `login_hint` |
| `deleteMyAccountRemote()` | Callable `deleteMyAccount` → `signOut`. Quien llama ya ha pasado por `reauthenticate`. En mock borra los datos simulados con `deleteAllUserData`. Ver [[Cloud Functions]] |
| `usesPassword` | Si la cuenta entra con contraseña (proveedor `password`) |
| `supportsGoogleSignIn` / `simulatesBiometrics` | Capacidades que la UI consulta en vez de leer `useMockData` (`false`/`true` en mock) |
| `syncEmailWithFirestore()` | Al arrancar: copia el email de Auth (la fuente de verdad) a `private/data` |
| `syncDisplayNameFromFirestore()` | Al arrancar: si `displayName` de Auth está vacío, lo recupera de `username` en Firestore (la fuente de verdad). Si lo que falta es el `username` de un perfil que ya existe, lo completa con el de Auth |
| `isBiometricEnabled` / `setBiometricEnabled` | Preferencia local `biometrics_enabled` |

## Fuentes de verdad
- **Email** → Firebase Auth. `users/{uid}/private/data` guarda una copia que se reconcilia al arrancar, porque un cambio de email se confirma con un enlace y la app puede estar cerrada.
- **Nombre** → `users.username` en Firestore. Se reconcilia porque `updateDisplayName()` a veces no llegaba a guardarse en la caché local, y las KKs nuevas se grababan como **"Sin Nombre"**. Ese bug se arregló en el commit `c74925a`, junto con `backfillMissingDisplayNames`, que repara los registros antiguos al editar el perfil.

## Google Sign-In
```mermaid
flowchart TD
  A[Botón Continuar con Google] --> B[GoogleSignIn.instance.initialize una vez]
  B --> C{authenticate con timeout de 12 s}
  C -->|OK| D[signInWithCredential idToken]
  C -->|timeout| W[Plan B: signInWithProvider GoogleAuthProvider en Custom Tab]
  C -->|GoogleSignInException no cancelada| W
  C -->|canceled / interrupted| X[return false]
  D --> E[_ensureUserDocument: crear users/uid si no existe]
  W --> E
```
- El **plan B** existe porque en un móvil con **ROM custom**, Credential Manager nunca llega a dibujar el selector de cuentas y `authenticate()` se queda colgado. En un emulador con GMS de serie funciona bien.
- Hace falta registrar en Firebase las **SHA-1/256** de *debug*, de *release* y de **Play App Signing**. Ver [[Configuración Android y firma]].
- El botón no aparece en mock (`supportsGoogleSignIn` es `false`) porque Windows no soporta `google_sign_in`.

## Roles y admin
- El registro **siempre** crea `role: 'user'`. Antes se intentaba poner `admin` al primer usuario, pero las reglas lo rechazaban y fallaba su propio registro.
- **Para hacer admin a alguien:** en la consola de Firestore, `users/{uid}.role = 'admin'`.
- La comprobación en cliente es `DatabaseService.isAdminUser(uid)` (en `AdminRepository`), que lee el rol. En el servidor, la función `isAdmin()` de las [[Reglas de seguridad]].
- Quién puede registrarse lo decide la lista blanca (`authorized_emails`), que gestiona el admin y aplica en el servidor la función `checkWhitelist`. Ver [[Panel de administración y whitelist]].

> [!success] Cuentas que solo usan Google (BUG-3, resuelto en la Fase 5)
> Antes todo pasaba por `EmailAuthProvider`, así que una cuenta creada **solo con Google** no podía borrarse ni cambiar el email. Ahora `reauthenticate` las confirma con Google, y la UI oculta «cambiar contraseña» cuando `usesPassword` es `false`.
