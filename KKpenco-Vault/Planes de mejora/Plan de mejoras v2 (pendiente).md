---
tags: [kkpenco, planes, pendiente]
aliases: [Plan v2, PLAN_MEJORAS_2]
---
# Plan de mejoras v2: lo que queda pendiente

> Origen: `PLAN_MEJORAS_2.md` (auditoría del 2026-07-07 sobre v5.2.3+11). Se han **descartado todos los ítems hechos** (23 de 24 en aquella revisión; la 2.3 se hizo después, en la Fase 4 del plan de desarrollo), después de verificarlos en el código. También se incluyen aquí los pendientes que el v2 heredó del plan v1, que estaba hecho al 100 %. Resumen y evidencias en [[Resumen y estado de los planes]].

---

## [x] 2.3 Registro abierto a cualquiera; la whitelist es decorativa 🟠 (privacidad)
> [!success] Hecho en la Fase 4 del [[Plan de desarrollo (propuesto 2026-12-10)]] (SEG-1, sin desplegar)
> La función `checkWhitelist` (*blocking function* `beforeUserCreated`) rechaza en el servidor cualquier registro cuyo email no esté en `authorized_emails`. Lo de abajo es el análisis original.

- **Estado:** **pospuesto a propósito** al elegir qué implementar el 2026-07-07.
- **Dónde:**
  - `auth_service.dart`, en `signUp`: el chequeo de la whitelist está desactivado (lo explica el comentario de las líneas 84-89);
  - `_ensureUserDocument`: el primer acceso con Google tampoco la consulta;
  - `admin_panel_screen.dart`: un panel que gestiona una lista sin efecto;
  - reglas con `allow read: if request.auth != null` en todo.
- **Problema:** cualquiera con el APK (la configuración de Firebase va dentro) puede crear una cuenta y **leer todos los eventos, el chat, las fotos y los perfiles del grupo**. El panel de administración da una sensación de control que no existe. **Desde que existe Google Sign-In (5.3.0), registrarse es aún más fácil.**
- **Arreglo recomendado:** una **blocking function** de Firebase Auth (`beforeUserCreated`) que rechace los registros cuyo email no esté en `authorized_emails`. Ya hay plan Blaze y carpeta `functions/`, y así quedan cubiertos tanto el email/contraseña como Google. Al usarse, marcar `registered: true`.
- **Alternativa sin Functions:** una regla en `users` create que exija `exists(/databases/$(database)/documents/authorized_emails/$(email))`, más reglas de datos que nieguen la lectura a quien no tenga doc en `users`.
- **Si se decide dejarlo abierto conscientemente:** retirar el panel de whitelist para no confundir.
- **Esfuerzo:** medio.
- Más contexto en [[Panel de administración y whitelist]] y [[Reglas de seguridad]].

---

## [ ] Fase 4: validar los minijuegos en un Android real
La optimización (4.1-4.9) está implementada y verificada en el código, pero solo se probó en Windows (mock: compila y pasan los tests). **Nadie la ha jugado en un dispositivo.**
- [ ] FPS estables en los 4 juegos (Caca Catch, Flappy Poop, Toilet Jump, Poop Invaders)
- [ ] Consumo de batería razonable en una sesión de unos 10 minutos
- [ ] SFX con `AudioPool` sin cortes y respetando el silencio
- [ ] La música local del menú Zen se pausa en segundo plano
- [ ] *(Opcional, no hecho)* *pooling* real de `LaserComponent` y `GameParticleComponent` (`_disableAndPool()` sigue siendo `removeFromParent()`). Solo si el perfilado lo justifica.

Ver [[Arquitectura de los minijuegos]].

---

## Pendientes heredados (del plan v1 y de las fases 1-3 del v2)

### [ ] Prueba E2E manual en un Android real
No se puede automatizar aquí. Cubre las dependencias de la Fase 5 y los arreglos del v2:
- [ ] Login y registro (email + Google)
- [ ] Guardar una KK con y sin red, y comprobar las rachas
- [ ] Chat con fotos (Storage) y avatares
- [ ] Push de eventos, duelos y chat
- [ ] **Pushes al cerrar sesión con dos cuentas** (v2 2.4): el móvil deja de recibir los de la cuenta cerrada
- [ ] **Duelos a 5 puntos** (v2 2.2): termina, muestra el resultado 48 h y avisa por push
- [ ] **Autodestrucción de cuenta** (v2 1.1) con la función desplegada. Probarla también con una cuenta **de Google**: desde la Fase 5 se reautentica con Google (ver [[Pendientes, riesgos y hallazgos#✅ 2. Las cuentas de Google no podían borrarse ni cambiar el email (resuelto)]])
- [ ] **Backup y restauración JSON** (v2 1.3) y compartir
- [ ] Exportar CSV (admin) y Excel (panel de stats)
- [ ] Mapa de calor y conquista mundial
- [ ] Banner offline
- [ ] Widgets → [[Plan del widget Android (pendiente)]]

### [ ] Alerta de presupuesto (~5 €) en Google Cloud para las Functions
Pendiente desde el v1 (1.4). En la consola de Google Cloud: Facturación → Presupuestos y alertas → presupuesto del proyecto `kkpenco-app-2026` con avisos al 50 %, 90 % y 100 %.

---

## Recordatorios transversales
- Todo cambio en la capa de datos necesita **las dos implementaciones: el repositorio de Firestore y el mock**. Ver [[Modo simulación (mock)]].
- Los cambios de reglas se despliegan aparte (`firebase deploy --only firestore:rules`).
