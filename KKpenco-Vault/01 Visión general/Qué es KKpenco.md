---
tags: [kkpenco, vision]
aliases: [KKpenco, Concepto]
---
# Qué es KKpenco

**KKpenco** es un "poop tracker" social y en clave de humor para un **grupo cerrado de amigos**. Cada miembro registra sus deposiciones ("KKs") y compite con los demás en rankings, rachas, duelos y logros. La app también tiene un chat de grupo y un modo de minijuegos para "amenizar la sesión".

- **Idioma:** la UI y los comentarios del código están en español. El tono es humorístico ("Kakadólares", "Señor del Trono", "La Mojona", "Filósofo del Trono").
- **Origen:** reescritura en Flutter de una app anterior hecha en **Flet/Python** (el `pubspec.yaml` la describe como *"rewriting the Antigravity Flet app"*). Ver [[Historia del proyecto]].
- **Plataformas:**
  - **Android**: la plataforma de producción, con Firebase real. Se distribuye por Play Store (prueba interna).
  - **Windows**: entorno de desarrollo. No tiene configuración de Firebase, así que arranca en [[Modo simulación (mock)]].
  - **Web**: `firebase_options.dart` tiene configuración web, pero no es un objetivo activo.
- **Escala:** un grupo pequeño. Varias decisiones del diseño dependen de eso, por ejemplo leer toda la colección `users` en las Functions o el modelo de confianza de las reglas. Ver [[Reglas de seguridad]].

## Funcionalidades principales

| Área | Qué hace | Nota |
|---|---|---|
| Tracker | Registrar una KK: consistencia, ubicación, duración (cronómetro o slider), notas y GPS | [[Tracker]] |
| Historial | Lista paginada de tus KKs. Puedes borrar una en los primeros 5 minutos | [[Tracker]] |
| Ranking | Clasificación por número total de KKs, con podio, rachas y títulos | [[Ranking, duelos y empujones]] |
| Duelos 1v1 | Retos de 7 días: gana quien llega antes a 5 | [[Ranking, duelos y empujones]] |
| Chat COS | Mensajes, fotos, KKs compartidas, reacciones e indicador "escribiendo…" | [[Chat COS]] |
| Logros | 64 logros en 7 categorías, con títulos equipables | [[Logros]] |
| Economía | Kakadólares que se ganan registrando y jugando, y se gastan en skins y power-ups | [[Kakadólares y tienda]] |
| Modo Juanito | Sesión Zen con música y 4 minijuegos hechos con Flame | [[Modo Juanito]] |
| Estadísticas | Panel avanzado con récords, gráficas y exportación a Excel | [[Panel de estadísticas]] |
| Mapa | Mapa de calor, territorios y "conquista mundial" por países | [[Mapa de calor y conquista mundial]] |
| Widgets Android | 5 widgets de escritorio para registrar sin abrir la app | [[Widgets de escritorio]] |
| Push | Avisos de nuevas KKs, duelos y (opcionalmente) chat | [[Notificaciones push]] |
| Cuenta | Perfil, avatar, backup/restore en JSON, biometría, borrado de cuenta | [[Perfil y gestión de cuenta]] |
| Admin | Lista blanca de correos, export CSV global, borrar cualquier KK o mensaje | [[Panel de administración y whitelist]] |

## Roles
- **`user`**: el rol por defecto. Las reglas impiden crear una cuenta con otro rol.
- **`admin`**: se asigna **a mano** en la consola de Firestore, poniendo `role: 'admin'` en `users/{uid}`. Ver [[AuthService]].

> [!note] Discrepancia con `CLAUDE.md`
> `CLAUDE.md` dice que "el primer usuario registrado se convierte en admin". **Ya no es así**: el código siempre crea `role: 'user'` (`auth_service.dart:84-101`). Ver [[Pendientes, riesgos y hallazgos]].
