"use strict";

// Cloud Functions de KKpenco: envían avisos push (FCM) ante nuevos eventos,
// duelos y mensajes de chat. La API legacy de envío desde el cliente la cerró
// Google en 2024, así que el envío server-side se hace aquí, en un entorno de
// confianza. Requiere plan Blaze (activo). Desplegar desde `flutter_app/`:
//   cd functions && npm install
//   cd .. && firebase deploy --only functions

const {
  onDocumentCreated,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const {
  beforeUserCreated,
  HttpsError: AuthHttpsError,
} = require("firebase-functions/v2/identity");
const { logger } = require("firebase-functions");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();
const { FieldValue, Timestamp } = require("firebase-admin/firestore");
const messaging = admin.messaging();

// Defaults de preferencias IDÉNTICOS al cliente
// (DatabaseService.defaultNotifPrefs): eventos y duelos activos, chat opt-in.
const DEFAULT_PREFS = { events: true, duels: true, chat: false };

function prefEnabled(userData, key) {
  const prefs = (userData && userData.notifPrefs) || {};
  const val = prefs[key];
  return typeof val === "boolean" ? val : DEFAULT_PREFS[key];
}

// SEG-4 / BUG-12: el email y los tokens FCM viven en users/{uid}/private/data
// (solo los lee su dueño), con una lista de tokens, uno por dispositivo.
// Mientras dure la migración también vale el `fcmToken` antiguo del doc
// público (lo siguen escribiendo los APK anteriores a la Fase 4).
function privateRef(uid) {
  return db.collection("users").doc(uid).collection("private").doc("data");
}

function tokensOf(userData, privateData) {
  const tokens = new Set();
  const legacy = userData && userData.fcmToken;
  if (typeof legacy === "string" && legacy) tokens.add(legacy);
  const list = privateData && privateData.fcmTokens;
  if (Array.isArray(list)) {
    for (const t of list) if (typeof t === "string" && t) tokens.add(t);
  }
  return [...tokens];
}

// Quita un token caducado de los dos sitios. Un doc que no existe no es un
// error: no queda nada que limpiar.
async function removeToken(uid, token) {
  const userRef = db.collection("users").doc(uid);
  await Promise.all([
    privateRef(uid)
      .update({ fcmTokens: FieldValue.arrayRemove(token) })
      .catch(() => null),
    userRef
      .get()
      .then((s) => (s.get("fcmToken") === token
        ? userRef.update({ fcmToken: FieldValue.delete() })
        : null))
      .catch(() => null),
  ]);
}

// Coordenada a 2 decimales (~1 km), con la mitad lejos del cero, igual que
// KKEvent.roundCoordinate en la app (SEG-4)
function round2(v) {
  return (Math.sign(v) * Math.round(Math.abs(v) * 100)) / 100;
}

/**
 * Envía una notificación a un conjunto de usuarios (por uid), respetando su
 * preferencia `prefKey` y su token FCM. Excluye a los uids indicados y limpia
 * los tokens que ya no estén registrados.
 */
async function notifyUsers({
  prefKey,
  recipientUids,
  excludeUids = [],
  title,
  body,
  data = {},
}) {
  const exclude = new Set(excludeUids);
  const uids = [...new Set(recipientUids)].filter(
    (uid) => uid && !exclude.has(uid)
  );
  if (uids.length === 0) return;

  const refs = uids.map((uid) => db.collection("users").doc(uid));
  const snaps = await db.getAll(...refs, ...uids.map(privateRef));
  const privates = snaps.slice(uids.length);

  const targets = []; // { uid, token }
  snaps.slice(0, uids.length).forEach((snap, i) => {
    if (!snap.exists) return;
    const u = snap.data();
    if (!prefEnabled(u, prefKey)) return;
    // Quien provoca el aviso va en excludeUids: a quien lo ha bloqueado
    // tampoco le llega. `hasOwn` y no `in`: el campo lo escribe el cliente, y
    // con un texto `in` lanzaría un error y dejaría a todos sin aviso
    const blocked = privates[i].get("blockedUsers") || {};
    if (excludeUids.some((uid) => Object.hasOwn(blocked, uid))) return;
    for (const token of tokensOf(u, privates[i].data())) {
      targets.push({ uid: snap.id, token });
    }
  });
  if (targets.length === 0) return;

  const stringData = {};
  for (const [k, v] of Object.entries(data)) stringData[k] = String(v);

  const res = await messaging.sendEachForMulticast({
    tokens: targets.map((t) => t.token),
    notification: { title, body },
    data: stringData,
    android: { priority: "high" },
  });

  // Limpieza de tokens caducados/invalidos
  const cleanups = [];
  res.responses.forEach((r, i) => {
    if (r.success) return;
    const code = r.error && r.error.code;
    if (
      code === "messaging/registration-token-not-registered" ||
      code === "messaging/invalid-registration-token"
    ) {
      cleanups.push(removeToken(targets[i].uid, targets[i].token));
    } else {
      logger.warn("Fallo al enviar push", { uid: targets[i].uid, code });
    }
  });
  await Promise.all(cleanups);
}

async function allOtherUserUids(excludeUid) {
  // El grupo es pequeño: leer la colección `users` (unos pocos docs) es barato.
  const snap = await db.collection("users").get();
  return snap.docs.map((d) => d.id).filter((id) => id !== excludeUid);
}

// 1) Nueva KK -> avisar al resto del grupo
exports.onEventCreated = onDocumentCreated("events/{eventId}", async (event) => {
  const data = event.data && event.data.data();
  if (!data) return;
  // SEG-4: los APK anteriores a la Fase 4 aún mandan el GPS exacto
  const rounded = roundedCoords(data, "");
  if (rounded) await event.data.ref.update(rounded);
  // Registros antiguos (restaurar una copia, sincronización muy tardía): no
  // son una KK «de ahora» y una copia de 500 KK mandaría 500 avisos.
  // Las fechas futuras tampoco (simétrico).
  const ts = data.timestamp;
  if (ts && typeof ts.toMillis === "function" &&
      Math.abs(Date.now() - ts.toMillis()) > 60 * 60 * 1000) {
    return;
  }
  const authorUid = data.userId;
  const username = data.username || "Alguien";
  const recipients = await allOtherUserUids(authorUid);
  await notifyUsers({
    prefKey: "events",
    recipientUids: recipients,
    excludeUids: [authorUid],
    title: "💩 ¡Nueva KK!",
    body: `${username} acaba de registrar una KK`,
    data: { type: "event" },
  });
});

// 2) Duelo creado -> avisar al desafiado
exports.onDuelCreated = onDocumentCreated("duels/{duelId}", async (event) => {
  const d = event.data && event.data.data();
  if (!d) return;
  await notifyUsers({
    prefKey: "duels",
    recipientUids: [d.challengedId],
    excludeUids: [d.challengerId],
    title: "⚔️ ¡Te han retado!",
    body: `${d.challengerName || "Alguien"} te ha desafiado a un duelo de cacas`,
    data: { type: "duel", duelId: event.params.duelId },
  });
});

// 3) Duelo aceptado/finalizado -> avisar a ambos participantes
exports.onDuelUpdated = onDocumentUpdated("duels/{duelId}", async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  if (!before || !after) return;
  if (before.status === after.status) return;

  const both = [after.challengerId, after.challengedId];

  if (after.status === "active") {
    await notifyUsers({
      prefKey: "duels",
      recipientUids: both,
      title: "⚔️ ¡Duelo aceptado!",
      body: `El duelo entre ${after.challengerName} y ${after.challengedName} ha comenzado`,
      data: { type: "duel", duelId: event.params.duelId },
    });
  } else if (after.status === "finished") {
    const chCount = after.challengerCount || 0;
    const cdCount = after.challengedCount || 0;
    let result;
    if (chCount === cdCount) {
      result = `Empate a ${chCount} 💩`;
    } else {
      const winner =
        chCount > cdCount ? after.challengerName : after.challengedName;
      result = `Ganó ${winner} (${Math.max(chCount, cdCount)}-${Math.min(
        chCount,
        cdCount
      )}) 💩`;
    }
    await notifyUsers({
      prefKey: "duels",
      recipientUids: both,
      title: "🏁 Duelo finalizado",
      body: result,
      data: { type: "duel", duelId: event.params.duelId },
    });
  }
});

async function requireAdmin(request, message) {
  const uid = request.auth && request.auth.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const me = await db.collection("users").doc(uid).get();
  if (me.get("role") !== "admin") {
    throw new HttpsError("permission-denied", message);
  }
}

// 5) Autodestrucción de cuenta. Debe ser server-side: las reglas de Firestore
// no permiten al dueño borrar su propio doc de `users` ni sus eventos de más
// de 5 minutos, así que el borrado desde el cliente fallaba SIEMPRE. Con el
// Admin SDK las reglas no aplican. El cliente reautentica antes de llamar.
// Orden: datos primero, usuario de Auth al final — si algo falla a medias, la
// cuenta sigue existiendo y se puede reintentar sin dejar huérfanos sin dueño.
async function deleteAccount(uid) {
  try {
    const { email } = await admin.auth().getUser(uid);
    // 1. Referencias a borrar: eventos, monthly_stats, mensajes de chat (los
    // suyos y los de sistema que firmó, p. ej. logros compartidos), duelos en
    // los que participa, denuncias que envió o recibió, su indicador de
    // «escribiendo» y su doc de usuario.
    const [eventsSnap, statsSnap, privateSnap, chatSnap, systemChatSnap, duelsSnap,
      sentReportsSnap, receivedReportsSnap] =
      await Promise.all([
        db.collection("events").where("userId", "==", uid).get(),
        db.collection("users").doc(uid).collection("monthly_stats").get(),
        db.collection("users").doc(uid).collection("private").get(),
        db.collection("chat").where("userId", "==", uid).get(),
        db.collection("chat").where("senderUid", "==", uid).get(),
        db.collection("duels").where("participants", "array-contains", uid).get(),
        db.collection("reports").where("reporterUid", "==", uid).get(),
        db.collection("reports").where("reportedUid", "==", uid).get(),
      ]);

    // Un Set evita borrar dos veces el mismo doc (dos consultas de chat)
    const paths = new Set();
    const refs = [];
    const add = (ref) => {
      if (!paths.has(ref.path)) {
        paths.add(ref.path);
        refs.push(ref);
      }
    };
    [eventsSnap, statsSnap, privateSnap, chatSnap, systemChatSnap, duelsSnap,
      sentReportsSnap, receivedReportsSnap].forEach((s) =>
      s.docs.forEach((d) => add(d.ref))
    );
    add(db.collection("typing").doc(uid));
    add(db.collection("users").doc(uid));
    // Su correo también es un dato suyo: para volver habrá que invitarle
    if (email) add(db.collection("authorized_emails").doc(email.toLowerCase()));

    // 2. Borrado en lotes de 500 (límite de un batch de Firestore)
    for (let i = 0; i < refs.length; i += 500) {
      const batch = db.batch();
      refs.slice(i, i + 500).forEach((ref) => batch.delete(ref));
      await batch.commit();
    }

    // 3. Storage: avatar y fotos subidas al chat. No bloquea el borrado si
    // falla (p. ej. sin archivos): los datos personales clave ya no existen.
    const bucket = admin.storage().bucket();
    await Promise.all([
      bucket
        .deleteFiles({ prefix: `avatars/${uid}` })
        .catch((e) => logger.warn("Storage avatars", { uid, e: e.message })),
      bucket
        .deleteFiles({ prefix: `chat_images/${uid}/` })
        .catch((e) => logger.warn("Storage chat", { uid, e: e.message })),
    ]);

    // 4. Usuario de Auth, al final de todo
    await admin.auth().deleteUser(uid);

    logger.info("Cuenta eliminada", {
      uid,
      events: eventsSnap.size,
      chat: chatSnap.size + systemChatSnap.size,
      duels: duelsSnap.size,
    });
    return { deletedEvents: eventsSnap.size };
  } catch (e) {
    logger.error("Fallo al eliminar la cuenta", { uid, error: e.message });
    throw new HttpsError(
      "internal",
      "No se pudo completar el borrado. Inténtalo de nuevo."
    );
  }
}

exports.deleteMyAccount = onCall(async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) {
    throw new HttpsError(
      "unauthenticated",
      "Debes iniciar sesión para eliminar tu cuenta."
    );
  }
  return deleteAccount(uid);
});

// 5b) Borrar la cuenta de otra persona, por su correo (solo admin). Es para
// quien lo pide sin tener ya la app: Google Play exige poder hacerlo.
exports.deleteUserAccount = onCall(async (request) => {
  await requireAdmin(request, "Solo el administrador puede borrar cuentas ajenas.");
  const email = ((request.data && request.data.email) || "").toString().trim().toLowerCase();
  if (!email) {
    throw new HttpsError("invalid-argument", "Escribe el correo de la cuenta.");
  }
  let user;
  try {
    user = await admin.auth().getUserByEmail(email);
  } catch (e) {
    if (e.code === "auth/user-not-found" || e.code === "auth/invalid-email") {
      throw new HttpsError("not-found", "No hay ninguna cuenta con ese correo.");
    }
    throw e;
  }
  if (user.uid === request.auth.uid) {
    throw new HttpsError(
      "failed-precondition",
      "Esa es tu cuenta: bórrala desde tu perfil."
    );
  }
  return deleteAccount(user.uid);
});

// 4) Mensaje de chat -> avisar al resto (opt-in, desactivado por defecto)
exports.onChatCreated = onDocumentCreated("chat/{msgId}", async (event) => {
  const m = event.data && event.data.data();
  if (!m) return;
  // SEG-4: una KK compartida desde un APK anterior a la Fase 4 lleva el GPS
  // exacto en metadata
  if (m.type === "share_poop") {
    const rounded = roundedCoords(m.metadata || {}, "metadata.");
    if (rounded) await event.data.ref.update(rounded);
  }
  // No avisar de los mensajes del sistema (logros, duelos, nudges)
  if (m.userId === "system" || m.type === "system") return;
  const authorUid = m.userId;
  const username = m.username || "Alguien";
  const content = (m.content || "").toString();
  const body =
    content.length > 80
      ? `${content.substring(0, 77)}...`
      : content || "📷 Foto";
  const recipients = await allOtherUserUids(authorUid);
  await notifyUsers({
    prefKey: "chat",
    recipientUids: recipients,
    excludeUids: [authorUid],
    title: username,
    body,
    data: { type: "chat" },
  });
});

// 6) Restaurar una copia de seguridad (BUG-2). Desde el cliente era imposible
// para un usuario normal: las reglas solo le dejan borrar eventos de menos de
// 5 minutos. Aquí, con el Admin SDK, se validan y acotan los campos y se
// sustituye el historial. Orden seguro: primero se escriben los nuevos y
// después se borran los antiguos (leídos antes); si algo falla a medias
// puede haber duplicados, pero nunca se pierde el historial, y reintentar lo
// deja bien. La función fija poopCount y lastPoop; el resto de contadores del
// doc del usuario (achStats, rachas...) los recalcula el cliente, que tiene
// la lógica de logros.
const MAX_BACKUP_EVENTS = 5000;

function finiteNumber(v) {
  return typeof v === "number" && Number.isFinite(v) ? v : null;
}

function clamp(n, min, max) {
  return Math.min(max, Math.max(min, n));
}

function shortString(v, max) {
  return typeof v === "string" && v.trim().length > 0 ? v.slice(0, max) : null;
}

// Convierte un registro de la copia en un doc de `events` válido, o null si
// no tiene una fecha creíble.
function sanitizeBackupEvent(raw, uid, fallbackName) {
  if (!raw || typeof raw !== "object") return null;
  const ms = finiteNumber(raw.timestamp);
  if (ms === null || ms < Date.UTC(2000, 0, 1) || ms > Date.now() + 5 * 60 * 1000) {
    return null;
  }

  const doc = {
    userId: uid,
    username: shortString(raw.username, 50) || fallbackName,
    timestamp: Timestamp.fromMillis(ms),
    consistency: shortString(raw.consistency, 40) || "Normal",
    color: shortString(raw.color, 40) || "Marrón",
    location: shortString(raw.location, 40) || "Casa",
    difficulty: Math.round(clamp(finiteNumber(raw.difficulty) ?? 3, 1, 5)),
    estimatedWeight: clamp(finiteNumber(raw.estimatedWeight) ?? 0, 0, 5000),
  };
  const duration = finiteNumber(raw.duration);
  if (duration !== null) doc.duration = Math.round(clamp(duration, 0, 86400));
  const notes = shortString(raw.notes, 500);
  if (notes) doc.notes = notes;
  const lat = finiteNumber(raw.latitude);
  const lng = finiteNumber(raw.longitude);
  if (lat !== null && lng !== null && Math.abs(lat) <= 90 && Math.abs(lng) <= 180) {
    doc.latitude = round2(lat);
    doc.longitude = round2(lng);
  }
  return doc;
}

exports.restoreBackup = onCall(
  { timeoutSeconds: 300, memory: "512MiB" },
  async (request) => {
    const uid = request.auth && request.auth.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Debes iniciar sesión para restaurar una copia."
      );
    }
    const raw = request.data && request.data.events;
    if (!Array.isArray(raw)) {
      throw new HttpsError(
        "invalid-argument",
        "La copia no contiene una lista de registros."
      );
    }
    if (raw.length > MAX_BACKUP_EVENTS) {
      throw new HttpsError(
        "invalid-argument",
        `La copia tiene demasiados registros (máximo ${MAX_BACKUP_EVENTS}).`
      );
    }

    const userSnap = await db.collection("users").doc(uid).get();
    const fallbackName = (userSnap.exists && userSnap.get("username")) || "Sin Nombre";
    const docs = raw
      .map((e) => sanitizeBackupEvent(e, uid, fallbackName))
      .filter((d) => d !== null);

    try {
      const oldSnap = await db
        .collection("events")
        .where("userId", "==", uid)
        .select()
        .get();

      // flush() resuelve aunque fallen operaciones sueltas: los fallos solo se
      // ven en la promesa de cada escritura, así que se cuentan aquí. Si falla
      // alguna escritura nueva, NO se borra el historial antiguo.
      const writer = db.bulkWriter();
      const countFailures = (promises) =>
        Promise.all(promises.map((p) => p.then(() => 0, () => 1))).then(
          (r) => r.reduce((a, b) => a + b, 0)
        );

      const created = docs.map((d) => writer.create(db.collection("events").doc(), d));
      await writer.flush();
      const createFailures = await countFailures(created);
      if (createFailures > 0) {
        await writer.close();
        throw new Error(`${createFailures} registros no se pudieron escribir`);
      }

      const deleted = oldSnap.docs.map((d) => writer.delete(d.ref));
      await writer.close();
      const deleteFailures = await countFailures(deleted);

      // SEG-2: las reglas solo dejan al dueño mover poopCount de uno en uno,
      // así que el total y el último registro los escribe la función. Las
      // rachas y los meses dependen de la zona horaria y los calcula la app.
      const newest = docs.reduce(
        (max, d) => (max === null || d.timestamp.toMillis() > max.toMillis() ? d.timestamp : max),
        null
      );
      await db.collection("users").doc(uid).set(
        { poopCount: docs.length, lastPoop: newest || FieldValue.delete() },
        { merge: true }
      );

      logger.info("Copia restaurada", {
        uid,
        restored: docs.length,
        skipped: raw.length - docs.length,
        replaced: oldSnap.size,
        deleteFailures,
      });
      // Se devuelven los registros tal como quedaron guardados para que el
      // cliente calcule los contadores con ellos y no con la copia sin sanear.
      return {
        restored: docs.length,
        skipped: raw.length - docs.length,
        events: docs.map((d) => ({ ...d, timestamp: d.timestamp.toMillis() })),
      };
    } catch (e) {
      logger.error("Fallo al restaurar la copia", { uid, error: e.message });
      throw new HttpsError(
        "internal",
        "No se pudo restaurar la copia. Inténtalo de nuevo."
      );
    }
  }
);

// 7) Caducidad de duelos (BUG-5). Cierra los duelos activos cuyo plazo ya
// venció (antes solo se cerraban si algún participante registraba otra KK) y
// borra los retos que nadie aceptó en 7 días (no existe opción de rechazar).
const PENDING_DUEL_TTL_MS = 7 * 24 * 60 * 60 * 1000;

exports.closeExpiredDuels = onSchedule("every day 04:00", async () => {
  const now = Date.now();
  const [active, pending] = await Promise.all([
    db.collection("duels").where("status", "==", "active").get(),
    db.collection("duels").where("status", "==", "pending").get(),
  ]);

  let closed = 0;
  for (const doc of active.docs) {
    const end = doc.get("endDate");
    if (!end || end.toMillis() > now) continue;

    // Transacción: si un participante lo cerró justo ahora, no se cuenta dos
    // veces el duelo completado.
    const d = await db.runTransaction(async (tx) => {
      const snap = await tx.get(doc.ref);
      const data = snap.data();
      if (!data || data.status !== "active") return null;
      tx.update(doc.ref, {
        status: "finished",
        finishedAt: FieldValue.serverTimestamp(),
      });
      [data.challengerId, data.challengedId].forEach((uid) =>
        tx.set(
          db.collection("users").doc(uid),
          { duelsCompleted: FieldValue.increment(1) },
          { merge: true }
        )
      );
      return data;
    });
    if (!d) continue;
    closed++;

    const ch = d.challengerCount || 0;
    const cd = d.challengedCount || 0;
    let winnerName = "Empate";
    let winnerId = null;
    if (ch > cd) {
      winnerName = d.challengerName;
      winnerId = d.challengerId;
    } else if (cd > ch) {
      winnerName = d.challengedName;
      winnerId = d.challengedId;
    }

    // Mismo mensaje y logro que cuando lo cierra la app
    const writes = [
      db.collection("chat").add({
        userId: "system",
        username: "Duelo Finalizado 🏆",
        content: `El duelo entre ${d.challengerName} y ${d.challengedName} ha terminado. ¡El ganador es: ${winnerName}! con un marcador de ${ch} a ${cd} 💩`,
        timestamp: FieldValue.serverTimestamp(),
        type: "system",
        reactions: {},
      }),
    ];
    if (winnerId) {
      writes.push(
        db
          .collection("users")
          .doc(winnerId)
          .set({ achievements: FieldValue.arrayUnion("duelist") }, { merge: true })
      );
    }
    await Promise.all(writes);
  }

  const stale = pending.docs.filter((doc) => {
    const start = doc.get("startDate");
    return start && now - start.toMillis() > PENDING_DUEL_TTL_MS;
  });
  // Precondición: si alguien lo aceptó entre la consulta y el borrado, el
  // documento cambió y el borrado falla en vez de llevarse un duelo activo.
  const results = await Promise.allSettled(
    stale.map((doc) => doc.ref.delete({ lastUpdateTime: doc.updateTime }))
  );
  const deletedPending = results.filter((r) => r.status === "fulfilled").length;

  logger.info("Duelos caducados", { closed, deletedPending });
});

// 8) Migración de la Fase 4 (SEG-4). La lanza el admin una vez desde su panel,
// después de desplegar: saca el email y el token FCM del doc público de cada
// usuario (los pasa a private/data) y redondea a ~1 km las coordenadas de los
// eventos y de las KK compartidas en el chat. Idempotente: repetirla no
// cambia nada. Se puede retirar cuando todos usen un APK de la Fase 4.
function roundedCoords(data, prefix) {
  const update = {};
  for (const key of ["latitude", "longitude"]) {
    const v = data[key];
    if (typeof v === "number" && Number.isFinite(v) && round2(v) !== v) {
      update[prefix + key] = round2(v);
    }
  }
  return Object.keys(update).length > 0 ? update : null;
}

exports.migratePrivacy = onCall(
  { timeoutSeconds: 540, memory: "512MiB" },
  async (request) => {
    await requireAdmin(request, "Solo el administrador puede lanzar la migración.");

    const [usersSnap, eventsSnap, chatSnap] = await Promise.all([
      db.collection("users").get(),
      db.collection("events").get(),
      db.collection("chat").where("type", "==", "share_poop").get(),
    ]);
    const legacyUsers = usersSnap.docs.filter(
      (d) => d.get("email") !== undefined || d.get("fcmToken") !== undefined
    );
    const privates = legacyUsers.length > 0
      ? await db.getAll(...legacyUsers.map((d) => privateRef(d.id)))
      : [];

    const counts = { users: 0, events: 0, chat: 0 };
    let failed = 0;

    // Por usuario, la copia en private y el borrado del doc público van en el
    // mismo batch: si falla, el email y el token siguen donde estaban.
    for (const [i, d] of legacyUsers.entries()) {
      const email = d.get("email");
      const token = d.get("fcmToken");
      const priv = {};
      // Si la app ya guardó el email en privado, ese es el bueno
      if (typeof email === "string" && email && !privates[i].get("email")) {
        priv.email = email;
      }
      if (typeof token === "string" && token) {
        priv.fcmTokens = FieldValue.arrayUnion(token);
      }
      const batch = db.batch();
      if (Object.keys(priv).length > 0) {
        batch.set(privateRef(d.id), priv, { merge: true });
      }
      batch.update(d.ref, {
        email: FieldValue.delete(),
        fcmToken: FieldValue.delete(),
      });
      try {
        await batch.commit();
        counts.users++;
      } catch (e) {
        failed++;
        logger.warn("No se pudo migrar el perfil", { uid: d.id, error: e.message });
      }
    }

    // El manejador de cada escritura se engancha al crearla: un fallo durante
    // close() no debe quedar como rechazo sin capturar (tumbaría la función).
    const writer = db.bulkWriter();
    const ops = [];
    const track = (p) => ops.push(p.then(() => 0, () => 1));
    for (const d of eventsSnap.docs) {
      const update = roundedCoords(d.data(), "");
      if (update) {
        track(writer.update(d.ref, update));
        counts.events++;
      }
    }
    for (const d of chatSnap.docs) {
      const update = roundedCoords(d.get("metadata") || {}, "metadata.");
      if (update) {
        track(writer.update(d.ref, update));
        counts.chat++;
      }
    }
    await writer.close();
    failed += (await Promise.all(ops)).reduce((a, b) => a + b, 0);

    logger.info("Migración de privacidad", { ...counts, failed });
    return { ...counts, failed };
  }
);

// 9) Lista blanca (SEG-1). Antes de crear una cuenta, por email o con Google,
// su correo tiene que estar en authorized_emails, que gestiona el admin desde
// su panel; la app recibe el error 'blocking-function-error-response'. Las
// cuentas que ya existen no pasan por aquí. Requiere haber pasado el proyecto
// a Identity Platform (consola → Authentication → Settings).
exports.checkWhitelist = beforeUserCreated(async (event) => {
  const email = ((event.data && event.data.email) || "").trim().toLowerCase();
  const ref = email ? db.collection("authorized_emails").doc(email) : null;
  const snap = ref ? await ref.get() : null;
  if (!snap || !snap.exists) {
    logger.info("Registro rechazado por la lista blanca", { email });
    throw new AuthHttpsError(
      "permission-denied",
      "Tu correo no está en la lista de invitados."
    );
  }
  // El panel de admin muestra quién de la lista ya tiene cuenta
  await ref.update({ registered: true });
});
