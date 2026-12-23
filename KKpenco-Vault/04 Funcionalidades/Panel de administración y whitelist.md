---
tags: [kkpenco, funcionalidad, admin]
aliases: [Admin, Whitelist, Lista blanca, AdminPanelScreen]
---
# Panel de administración y whitelist

`lib/screens/admin_panel_screen.dart` (~470 líneas). Los datos van por `AdminRepository` (Fase 7.6). Solo aparece en el [[Perfil y gestión de cuenta]] si `isAdminUser(uid)` es `true`.

## Cómo ser admin
En la consola de Firestore, poner `users/{uid}.role = 'admin'`. Ni el registro ni el usuario pueden ponérselo: las [[Reglas de seguridad]] lo impiden.

## Qué puede hacer un admin
| Poder | Dónde se aplica |
|---|---|
| Borrar **cualquier** KK, sin el límite de 5 minutos | `deleteEvent` + reglas de `events` |
| Borrar **cualquier** mensaje del chat | `deleteChatMessage` + reglas de `chat` |
| Leer los duelos de cualquiera | reglas de `duels` |
| Borrar docs de `users` | reglas |
| Exportar el CSV con **todas** las KKs del grupo | Perfil |
| Gestionar la lista blanca | Este panel |
| Borrar la cuenta de otra persona | Este panel: icono rojo de la barra superior → Function `deleteUserAccount` |
| Revisar las denuncias | Este panel: botón «Denuncias (N)» |
| Lanzar la migración de privacidad (`migratePrivacy`) | Este panel: botón «Migrar datos privados (una vez)» |

## Lista blanca (`authorized_emails`)
- Stream ordenado por `addedAt` desc, con `email` (el ID del doc), `role` y `registered`.
- **Autorizar**: email + rol (`user`/`admin`). Rechaza duplicados.
- **Revocar**: borra el doc (con confirmación). No borra la cuenta si ya existe: solo impide registrarse a quien aún no lo hizo.
- La columna `registered` la marca la Function `checkWhitelist` cuando ese email crea su cuenta.

## Denuncias (`reports`)
`ReportsScreen` (`reports_screen.dart`) lista las denuncias con el motivo, la copia del texto o la foto y el UID denunciado. **Borrar mensaje** lo quita del chat y retira la denuncia; **Descartar** solo la retira.
- El admin **no recibe un aviso push**: tiene que mirar el panel.
- Para **expulsar** a alguien, borra su cuenta (ver abajo). El correo se busca con el UID en la consola → Authentication.

## Borrar la cuenta de otra persona
El icono rojo de la barra superior pide el **correo de la cuenta** y la borra entera, como la «Autodestrucción» del perfil, y saca el correo de la lista blanca. Es para quien pide el borrado por correo porque ya no tiene la app, como exige Google Play. Antes hay que comprobar que escribe desde el mismo correo con el que entra. Ver [[Cloud Functions]].

## Migración de privacidad (Fase 4)
El botón **«Migrar datos privados (una vez)»** llama a la Cloud Function `migratePrivacy`. Se lanza una vez después de desplegar: mueve el email y el token FCM de cada perfil a `private/data` y redondea las coordenadas antiguas a ~1 km. Muestra cuántos perfiles, KKs y mensajes migró; si hubo fallos, pide repetirla. Ver [[Cloud Functions]].

> [!success] La lista blanca se aplica en el servidor (SEG-1, Fase 4, `a98d08b`)
> La Function `checkWhitelist` (*blocking function* `beforeUserCreated`) rechaza los registros, por email o con Google, cuyo email no está en `authorized_emails`. La app muestra «Tu correo no está en la lista de invitados de KKpenco. Pide al administrador que te añada.». Las cuentas que ya existían no pasan por ahí.
>
> **Sin desplegar** (el resto de Functions y las reglas se desplegaron el 2026-12-16): hasta entonces, cualquiera con el APK puede registrarse y leer KKs, chat, fotos y perfiles. Para desplegarla hay que pasar antes el proyecto a **Identity Platform**. Ver [[Comandos, build y despliegue#Despliegue pendiente de las fases 1-7 (en este orden)]].
>
> Antes de la Fase 4, `signUp` no consultaba la lista (el chequeo se desactivó y nunca volvió) y el panel daba una sensación de control que no existía. Era el ítem **2.3** del [[Plan de mejoras v2 (pendiente)]].
