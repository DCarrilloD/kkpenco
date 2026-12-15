---
tags: [kkpenco, funcionalidad, admin]
aliases: [Admin, Whitelist, Lista blanca, AdminPanelScreen]
---
# Panel de administración y whitelist

`lib/screens/admin_panel_screen.dart` (424 líneas). Solo aparece en el [[Perfil y gestión de cuenta]] si `isAdminUser(uid)` es `true`.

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

## Lista blanca (`authorized_emails`)
- Stream ordenado por `addedAt` desc, con `email` (el ID del doc), `role` y `registered`.
- **Autorizar**: email + rol (`user`/`admin`). Rechaza duplicados.
- **Revocar**: borra el doc (con confirmación).

> [!success] Ya no es decorativa (Fase 4, `a98d08b`; sin desplegar)
> La función `checkWhitelist` (*blocking function* `beforeUserCreated`) rechaza en el servidor los registros cuyo email no está en `authorized_emails`, y marca `registered: true` en la lista. El resto de esta nota no se ha repasado desde el 2026-12-10.

> [!warning] Así era antes de la Fase 4
> `signUp` **no consulta** la lista blanca: el chequeo se desactivó y nunca se volvió a activar. Cualquiera con el APK puede registrarse (más fácil aún con Google Sign-In) y **leer todo**: KKs, chat, fotos y perfiles. El panel da una sensación de control que no existe.
> Es el ítem **2.3** del plan v2, **pospuesto a propósito**. La solución recomendada es una *blocking function* `beforeUserCreated`. Ver [[Plan de mejoras v2 (pendiente)]].
