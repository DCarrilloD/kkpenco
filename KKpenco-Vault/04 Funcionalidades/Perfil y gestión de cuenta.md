---
tags: [kkpenco, funcionalidad, cuenta]
aliases: [Perfil, profile_screen.dart, Backup, Borrar cuenta]
---
# Perfil y gestión de cuenta

`lib/screens/profile_screen.dart` (1566 líneas). Es la pestaña 3.

## Secciones
| Sección | Qué hace |
|---|---|
| **Tarjeta de usuario** | Avatar, nombre, racha actual y máxima, título equipado |
| **Editar perfil** | Cambiar el nombre y el avatar (el avatar se sube a `avatars/{uid}.jpg`). Al confirmar el nombre, lanza en segundo plano `backfillMissingDisplayNames`, que repara tus KKs guardadas como "Sin Nombre" |
| **Logros** | Abre `AchievementsScreen`. Ver [[Logros]] |
| **Notificaciones** | `NotificationSettingsScreen`: interruptores de eventos, duelos y chat. Ver [[Notificaciones push]] |
| **Panel de estadísticas** | Si la biometría está activada, la pide (`local_auth`; en mock, `BiometricSimulationDialog`). Si no, entra directo. Ver [[Panel de estadísticas]] |
| **Panel de administración** 👑 | Solo admin. Ver [[Panel de administración y whitelist]] |
| **Descargar todos los logs (CSV)** | Solo admin: `getAllEvents()` del grupo entero → CSV → compartir |
| **Backup JSON** | Exporta **solo tus** KKs (`getUserEvents`) |
| **Restaurar JSON** | Importa un backup: descarta (con aviso) los eventos de otros usuarios, **reemplaza** tu historial con IDs nuevos y recalcula los contadores. Ver [[DatabaseService]] |
| **Ajustes** | Biometría y autolocalización GPS |
| **Cambiar email** | Reautenticación + enlace de verificación al email nuevo |
| **Cambiar contraseña** | Reautenticación + `updatePassword` |
| **Cerrar sesión** | `unregisterDeviceForUser` + `signOut` |
| **Zona de peligro** | "Autodestrucción de cuenta": pide la contraseña y llama a la Cloud Function `deleteMyAccount`. Ver [[Cloud Functions]] |

## Historia de fixes relevantes (plan v2)
- **1.1**: el borrado de cuenta fallaba siempre porque el batch del cliente chocaba con las reglas. Ahora se hace en el servidor.
- **1.3**: el backup exportaba los eventos de **todo el grupo** y al restaurar los reasignaba: corrompía datos. Ahora es solo personal y siempre con IDs nuevos.
- **3.4**: el acceso de admin ya no se decide por nombre o email "hardcodeado", sino por el rol en Firestore.
- **3.6**: se quitó una contraseña fija (`kkpenco2026`) que protegía el panel de stats y estaba dentro del APK.

> [!bug] Cuentas que solo usan Google
> Borrar la cuenta, cambiar el email y cambiar la contraseña piden una **contraseña** (`EmailAuthProvider`). Quien entró solo con Google no tiene, así que no puede hacer nada de eso. Ver [[AuthService]] y [[Pendientes, riesgos y hallazgos]].
