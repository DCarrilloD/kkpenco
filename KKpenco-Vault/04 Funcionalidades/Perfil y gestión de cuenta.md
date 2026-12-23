---
tags: [kkpenco, funcionalidad, cuenta]
aliases: [Perfil, profile_screen.dart, Backup, Borrar cuenta]
---
# Perfil y gestión de cuenta

`lib/screens/profile_screen.dart` (~1600 líneas). Es la pestaña 3.

## Secciones
| Sección | Qué hace |
|---|---|
| **Tarjeta de usuario** | Avatar, nombre, racha actual y máxima, título equipado |
| **Editar perfil** | Cambiar el nombre y el avatar (el avatar se sube a `avatars/{uid}.jpg`). Al confirmar el nombre, lanza en segundo plano `backfillMissingDisplayNames`, que repara tus KKs guardadas como "Sin Nombre" |
| **Logros** | Abre `AchievementsScreen`. Ver [[Logros]] |
| **Notificaciones** | `NotificationSettingsScreen`: interruptores de eventos, duelos y chat. Ver [[Notificaciones push]] |
| **Privacidad y normas** | `PrivacyScreen`: términos de uso, política de privacidad y usuarios bloqueados, con «Desbloquear» |
| **Panel de estadísticas** | Si la biometría está activada, la pide (`local_auth`; si `AuthService.simulatesBiometrics` es `true`, `BiometricSimulationDialog`). Si no, entra directo. Ver [[Panel de estadísticas]] |
| **Panel de administración** 👑 | Solo admin. Ver [[Panel de administración y whitelist]] |
| **Descargar todos los logs (CSV)** | Solo admin: `getAllEvents()` del grupo entero → CSV → compartir |
| **Backup JSON** | Exporta **solo tus** KKs (`getUserEvents`) |
| **Restaurar JSON** | Importa un backup: descarta (con aviso) los eventos de otros usuarios y llama a la Cloud Function `restoreBackup`, que **reemplaza** tu historial con IDs nuevos (BUG-2, Fase 3). Después la app recalcula rachas, `achStats` y `monthly_stats`. Ver [[DatabaseService]] y [[Cloud Functions]] |
| **Ajustes** | Biometría y autolocalización GPS |
| **Cambiar email** | Reautenticación + enlace de verificación al email nuevo |
| **Cambiar contraseña** | Reautenticación + `updatePassword`. Solo aparece si la cuenta tiene contraseña (`usesPassword`) |
| **Cerrar sesión** | `unregisterDeviceForUser` + `signOut` |
| **Zona de peligro** | "Autodestrucción de cuenta": reautentica, quita el token push de este móvil y llama a la Cloud Function `deleteMyAccount`. Si falla, vuelve a registrar el móvil para push. Ver [[Cloud Functions]] |

## Historia de fixes relevantes (plan v2)
- **1.1**: el borrado de cuenta fallaba siempre porque el batch del cliente chocaba con las reglas. Ahora se hace en el servidor.
- **1.3**: el backup exportaba los eventos de **todo el grupo** y al restaurar los reasignaba: corrompía datos. Ahora es solo personal y siempre con IDs nuevos.
- **3.4**: el acceso de admin ya no se decide por nombre o email "hardcodeado", sino por el rol en Firestore.
- **3.6**: se quitó una contraseña fija (`kkpenco2026`) que protegía el panel de stats y estaba dentro del APK.

## Reautenticación (BUG-3, resuelto en la Fase 5, `f5de5a3`)
Borrar la cuenta y cambiar el email exigen reautenticar (`AuthService.reauthenticate`):
- con **contraseña**, si la cuenta la tiene (`usesPassword`);
- con **Google**, si no: se vuelve a elegir la cuenta, con `login_hint` para proponer la de la sesión.

Antes todo pedía contraseña (`EmailAuthProvider`), y quien entraba solo con Google no podía borrar su cuenta ni cambiar el email. Cambiar la contraseña sigue sin tener sentido para esas cuentas, y por eso no se muestra. Ver [[AuthService]].
