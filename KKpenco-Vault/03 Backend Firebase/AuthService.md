---
tags: [kkpenco, firebase, auth]
aliases: [Autenticación, auth_service.dart, Google Sign-In]
---
# AuthService

`lib/services/auth_service.dart` (502 líneas). Envuelve **Firebase Auth** y el documento `users/{uid}`. También declara la bandera global `useMockData` (ver [[Modo simulación (mock)]]).

## API

| Método | Qué hace |
|---|---|
| `userChanges` | Stream de `AppUser?` (`authStateChanges` mapeado). En mock, un `StreamController` |
| `currentUser` | Usuario actual (`displayName`, si falta, pasa a "Sin Nombre") |
| `getUserProfile(uid)` | Lee `users/{uid}` |
| `signUp(username, email, password)` | Crea el usuario en Auth, `updateDisplayName` y el doc `users` con `role: 'user'`. Traduce los errores al español |
| `signIn(email, password)` | Login con email y contraseña |
| `signInWithGoogle()` | Login con Google, con plan B por navegador (ver abajo) |
| `updateProfile(displayName?, avatarImage?)` | Sube el avatar a `avatars/{uid}.jpg` (`image/jpeg`) y actualiza Auth y Firestore |
| `signOut()` | Cierra la sesión de Google (si se usó) y la de Firebase |
| `changeEmail(currentPassword, newEmail)` | Reautentica → `verifyBeforeUpdateEmail`. **No** escribe en Firestore |
| `changePassword(current, new)` | Reautentica → `updatePassword` |
| `reauthenticate(password)` | `EmailAuthProvider.credential` |
| `deleteMyAccountRemote(password)` | Reautentica → callable `deleteMyAccount` → `signOut`. Ver [[Cloud Functions]] |
| `deleteAccount(password)` | Solo se usa en mock |
| `syncEmailWithFirestore()` | Al arrancar: copia el email de Auth (la fuente de verdad) a Firestore |
| `syncDisplayNameFromFirestore()` | Al arrancar: si `displayName` de Auth está vacío, lo recupera de `username` en Firestore (la fuente de verdad) |
| `isBiometricEnabled` / `setBiometricEnabled` | Preferencia local `biometrics_enabled` |

## Fuentes de verdad
- **Email** → Firebase Auth. Firestore guarda una copia que se reconcilia al arrancar, porque un cambio de email se confirma con un enlace y la app puede estar cerrada.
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
- El botón no aparece en mock porque Windows no soporta `google_sign_in`.

## Roles y admin
- El registro **siempre** crea `role: 'user'`. Antes se intentaba poner `admin` al primer usuario, pero las reglas lo rechazaban y fallaba su propio registro.
- **Para hacer admin a alguien:** en la consola de Firestore, `users/{uid}.role = 'admin'`.
- La comprobación en cliente es `DatabaseService.isAdminUser(uid)`, que lee el rol. En el servidor, la función `isAdmin()` de las [[Reglas de seguridad]].

> [!bug] Cuentas que solo usan Google
> `reauthenticate`, `changePassword`, `changeEmail` y `deleteMyAccountRemote` usan `EmailAuthProvider` con contraseña. Una cuenta creada **solo con Google** no tiene contraseña, así que **no puede borrar la cuenta ni cambiar el email o la contraseña** desde la app. Ver [[Pendientes, riesgos y hallazgos]].
