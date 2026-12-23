// Tests de las Cloud Functions contra los emuladores (Fase 3 del plan).
// Ejecutar desde flutter_app/:
//   firebase emulators:exec --only auth,firestore,functions,storage --project demo-kkpenco "npm --prefix rules_tests run test:functions"
import { createRequire } from 'node:module';
import { beforeEach, describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp as initAdminApp } from 'firebase-admin/app';
import { getAuth as getAdminAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { initializeApp } from 'firebase/app';
import {
  connectAuthEmulator,
  createUserWithEmailAndPassword,
  getAuth,
  signOut,
} from 'firebase/auth';
import { connectFunctionsEmulator, getFunctions, httpsCallable } from 'firebase/functions';

const PROJECT = 'demo-kkpenco';
const FIRESTORE_HOST = process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080';

const db = getFirestore(initAdminApp({ projectId: PROJECT }));
const app = initializeApp({ projectId: PROJECT, apiKey: 'demo-key' });
const auth = getAuth(app);
connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
const functions = getFunctions(app, 'us-central1');
connectFunctionsEmulator(functions, '127.0.0.1', 5001);

// La función programada se ejecuta en este proceso con su .run(): el
// emulador no dispara los onSchedule por sí solo.
process.env.GCLOUD_PROJECT = PROJECT;
const cloudFunctions = createRequire(import.meta.url)('../functions/index.js');

const llamar = (nombre, datos) => httpsCallable(functions, nombre)(datos);
const haceHoras = (h) => Date.now() - h * 3600 * 1000;

// SEG-1: checkWhitelist solo deja crear cuentas de la lista blanca
const invitar = (email) =>
  db.doc(`authorized_emails/${email}`).set({ email, role: 'user', registered: false });

async function nuevaUsuaria(nombre) {
  const email = `${nombre.toLowerCase()}-${Date.now()}@test.com`;
  await invitar(email);
  const { user } = await createUserWithEmailAndPassword(auth, email, '123456');
  await db.doc(`users/${user.uid}`).set({ username: nombre, role: 'user' });
  return user.uid;
}

beforeEach(async () => {
  await signOut(auth);
  const res = await fetch(
    `http://${FIRESTORE_HOST}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
  assert.ok(res.ok, 'no se pudo vaciar el emulador de Firestore');
});

describe('restoreBackup (BUG-2)', () => {
  test('sustituye el historial propio y acota los campos', async () => {
    const uid = await nuevaUsuaria('Ana');
    await db.doc('events/viejo').set({ userId: uid, timestamp: Timestamp.fromMillis(haceHoras(48)) });
    await db.doc('events/ajeno').set({ userId: 'otra', timestamp: Timestamp.now() });

    const { data } = await llamar('restoreBackup', {
      events: [
        { timestamp: haceHoras(1), difficulty: 9, estimatedWeight: 99999, latitude: 200, longitude: 10 },
        { timestamp: 'ayer' },
        { timestamp: haceHoras(2), notes: 'x'.repeat(600), duration: 120.6, latitude: 40.41678, longitude: -3.70379 },
        { timestamp: Date.now() + 3600 * 1000 }, // futuro: se descarta
      ],
    });
    assert.equal(data.restored, 2);
    assert.equal(data.skipped, 2);
    // Devuelve lo guardado (saneado) para que la app calcule con ello
    assert.equal(data.events.length, 2);
    assert.ok(data.events.every((e) => typeof e.timestamp === 'number'));
    assert.ok(data.events.some((e) => e.difficulty === 5 && e.estimatedWeight === 5000));

    const mios = (await db.collection('events').where('userId', '==', uid).get()).docs.map((d) => ({ id: d.id, ...d.data() }));
    assert.equal(mios.length, 2);
    assert.ok(!mios.some((e) => e.id === 'viejo'), 'el historial anterior se sustituye');

    const primero = mios.find((e) => e.difficulty === 5);
    assert.ok(primero, 'la dificultad se acota a 5');
    assert.equal(primero.estimatedWeight, 5000);
    assert.equal(primero.latitude, undefined, 'una latitud imposible se descarta');
    assert.equal(primero.username, 'Ana', 'sin nombre en la copia se usa el del perfil');

    const segundo = mios.find((e) => e.notes);
    assert.equal(segundo.notes.length, 500);
    assert.equal(segundo.duration, 121);
    assert.equal(segundo.latitude, 40.42, 'las coordenadas se guardan a ~1 km');
    assert.equal(segundo.longitude, -3.7);

    assert.ok((await db.doc('events/ajeno').get()).exists, 'no toca eventos de otros');

    // SEG-2: el total y el último registro los fija la función
    const perfil = (await db.doc(`users/${uid}`).get()).data();
    assert.equal(perfil.poopCount, 2);
    assert.equal(perfil.lastPoop.toMillis(), Math.max(...data.events.map((e) => e.timestamp)));
    assert.equal(perfil.username, 'Ana', 'no pisa el resto del perfil');
  });

  test('una copia vacía deja el contador a 0 y sin último registro', async () => {
    const uid = await nuevaUsuaria('Dani');
    await db.doc(`users/${uid}`).update({ poopCount: 7, lastPoop: Timestamp.now() });
    await llamar('restoreBackup', { events: [] });
    const perfil = (await db.doc(`users/${uid}`).get()).data();
    assert.equal(perfil.poopCount, 0);
    assert.equal(perfil.lastPoop, undefined);
  });

  test('sin sesión se rechaza', async () => {
    await assert.rejects(llamar('restoreBackup', { events: [] }), { code: 'functions/unauthenticated' });
  });

  test('una copia demasiado grande se rechaza', async () => {
    await nuevaUsuaria('Bea');
    const enorme = Array.from({ length: 5001 }, () => ({ timestamp: haceHoras(1) }));
    await assert.rejects(llamar('restoreBackup', { events: enorme }), { code: 'functions/invalid-argument' });
  });
});

describe('deleteMyAccount (BUG-11)', () => {
  test('borra también chat, duelos y typing, y nada ajeno', async () => {
    const uid = await nuevaUsuaria('Carla');
    await Promise.all([
      db.doc('events/e1').set({ userId: uid, timestamp: Timestamp.now() }),
      db.doc('chat/mio').set({ userId: uid, content: 'hola' }),
      db.doc('chat/logro').set({ userId: 'system', senderUid: uid, type: 'system' }),
      db.doc('chat/ajeno').set({ userId: 'otra', content: 'adiós' }),
      db.doc('duels/d1').set({ participants: [uid, 'otra'], status: 'active' }),
      db.doc(`typing/${uid}`).set({ name: 'Carla' }),
      db.doc(`users/${uid}/private/data`).set({ email: 'carla@x.com', fcmTokens: ['t1'] }),
      db.doc('reports/enviada').set({ reporterUid: uid, reportedUid: 'otra' }),
      db.doc('reports/recibida').set({ reporterUid: 'otra', reportedUid: uid }),
      db.doc('reports/ajena').set({ reporterUid: 'otra', reportedUid: 'otro' }),
    ]);

    await llamar('deleteMyAccount');

    assert.ok((await db.doc('reports/ajena').get()).exists);
    for (const ruta of ['events/e1', 'chat/mio', 'chat/logro', 'duels/d1', 'reports/enviada', 'reports/recibida',`typing/${uid}`, `users/${uid}`, `users/${uid}/private/data`]) {
      assert.equal((await db.doc(ruta).get()).exists, false, `${ruta} debería haberse borrado`);
    }
    assert.ok((await db.doc('chat/ajeno').get()).exists);
    const invitadas = (await db.collection('authorized_emails').get()).docs.map((d) => d.id);
    assert.ok(!invitadas.some((e) => e.startsWith('carla-')), 'su correo sale de la lista blanca');
  });
});

describe('deleteUserAccount (peticiones de borrado por correo)', () => {
  test('el admin borra la cuenta entera por su correo', async () => {
    const uid = await nuevaUsuaria('Hugo');
    const { email } = auth.currentUser;
    await Promise.all([
      db.doc('events/suyo').set({ userId: uid, timestamp: Timestamp.now() }),
      db.doc('events/ajeno').set({ userId: 'otra', timestamp: Timestamp.now() }),
    ]);
    const jefa = await nuevaUsuaria('Jefa');
    await db.doc(`users/${jefa}`).update({ role: 'admin' });

    await llamar('deleteUserAccount', { email: ` ${email.toUpperCase()} ` });

    for (const ruta of ['events/suyo', `users/${uid}`, `authorized_emails/${email}`]) {
      assert.equal((await db.doc(ruta).get()).exists, false, `${ruta} debería haberse borrado`);
    }
    await assert.rejects(getAdminAuth().getUser(uid), { code: 'auth/user-not-found' });
    assert.ok((await db.doc('events/ajeno').get()).exists);
    assert.ok((await db.doc(`users/${jefa}`).get()).exists);

    // Repetir la petición, un correo vacío y la cuenta propia
    await assert.rejects(llamar('deleteUserAccount', { email }), { code: 'functions/not-found' });
    await assert.rejects(llamar('deleteUserAccount', {}), { code: 'functions/invalid-argument' });
    await assert.rejects(llamar('deleteUserAccount', { email: auth.currentUser.email }), {
      code: 'functions/failed-precondition',
    });
    assert.ok((await db.doc(`users/${jefa}`).get()).exists);
  });

  test('nadie más puede borrar cuentas ajenas', async () => {
    const uid = await nuevaUsuaria('Iris');
    const { email } = auth.currentUser;
    await signOut(auth);
    await assert.rejects(llamar('deleteUserAccount', { email }), { code: 'functions/unauthenticated' });
    await nuevaUsuaria('Juan');
    await assert.rejects(llamar('deleteUserAccount', { email }), { code: 'functions/permission-denied' });
    assert.ok((await db.doc(`users/${uid}`).get()).exists);
  });
});

describe('avisos y usuarios bloqueados', () => {
  test('a quien ha bloqueado al autor no le llega el aviso de su mensaje', async (t) => {
    // No hay emulador de FCM: se sustituye el envío en este proceso (la misma
    // instancia de firebase-admin que usa functions/index.js)
    const messaging = createRequire(new URL('../functions/index.js', import.meta.url))('firebase-admin').messaging();
    const avisados = [];
    t.mock.method(messaging, 'sendEachForMulticast', async ({ tokens }) => {
      avisados.push(...tokens);
      return { responses: tokens.map(() => ({ success: true })) };
    });

    const usuaria = (uid, privado) => Promise.all([
      db.doc(`users/${uid}`).set({ username: uid, notifPrefs: { chat: true } }),
      db.doc(`users/${uid}/private/data`).set({ fcmTokens: [`token-${uid}`], ...privado }),
    ]);
    await usuaria('autora');
    await usuaria('amiga', { blockedUsers: { otra: 'Otra' } });
    await usuaria('harta', { blockedUsers: { autora: 'Autora' } });
    // Un cliente modificado no puede dejar sin avisos a los demás
    await usuaria('trampas', { blockedUsers: 'autora' });

    const mensaje = { userId: 'autora', username: 'Autora', content: 'hola', type: 'text' };
    await cloudFunctions.onChatCreated.run({ data: { data: () => mensaje }, params: { msgId: 'm1' } });
    assert.deepEqual(avisados.sort(), ['token-amiga', 'token-trampas']);
  });
});

describe('checkWhitelist (SEG-1)', () => {
  test('sin estar en la lista no se puede crear la cuenta', async () => {
    const email = `intrusa-${Date.now()}@test.com`;
    await assert.rejects(createUserWithEmailAndPassword(auth, email, '123456'));
    await assert.rejects(getAdminAuth().getUserByEmail(email), { code: 'auth/user-not-found' });
  });

  test('con el correo en la lista se crea y queda marcada como registrada', async () => {
    const email = `invitada-${Date.now()}@test.com`;
    await invitar(email);
    await createUserWithEmailAndPassword(auth, email, '123456');
    assert.equal((await db.doc(`authorized_emails/${email}`).get()).get('registered'), true);
  });
});

describe('migratePrivacy (SEG-4)', () => {
  test('solo el admin puede lanzarla', async () => {
    await nuevaUsuaria('Eva');
    await assert.rejects(llamar('migratePrivacy'), { code: 'functions/permission-denied' });
  });

  test('saca email y token del perfil público y redondea las coordenadas', async () => {
    const admin = await nuevaUsuaria('Admin');
    await db.doc(`users/${admin}`).update({ role: 'admin' });
    await Promise.all([
      db.doc('users/fran').set({ username: 'Fran', email: 'fran@x.com', fcmToken: 'viejo' }),
      // Ya migrada por la app: su email privado manda
      db.doc('users/gala').set({ username: 'Gala', email: 'antiguo@x.com' }),
      db.doc('users/gala/private/data').set({ email: 'nuevo@x.com', fcmTokens: ['t1'] }),
      db.doc('events/exacto').set({ userId: 'fran', latitude: 40.416775, longitude: -3.70379 }),
      db.doc('events/redondo').set({ userId: 'fran', latitude: 40.42, longitude: -3.7 }),
      db.doc('chat/kk').set({ type: 'share_poop', metadata: { latitude: 41.38879, longitude: 2.15899, weight: 200 } }),
    ]);

    const { data } = await llamar('migratePrivacy');
    // Las coordenadas puede haberlas redondeado ya onEventCreated/onChatCreated
    // al crear los docs: se comprueba el resultado, no quién lo hizo.
    assert.equal(data.users, 2);
    assert.equal(data.failed, 0);

    const fran = (await db.doc('users/fran').get()).data();
    assert.equal(fran.email, undefined);
    assert.equal(fran.fcmToken, undefined);
    assert.equal(fran.username, 'Fran');
    assert.deepEqual((await db.doc('users/fran/private/data').get()).data(),
      { email: 'fran@x.com', fcmTokens: ['viejo'] });
    assert.equal((await db.doc('users/gala/private/data').get()).get('email'), 'nuevo@x.com');

    const exacto = (await db.doc('events/exacto').get()).data();
    assert.equal(exacto.latitude, 40.42);
    assert.equal(exacto.longitude, -3.7);
    const kk = (await db.doc('chat/kk').get()).get('metadata');
    assert.deepEqual(kk, { latitude: 41.39, longitude: 2.16, weight: 200 });

    // Idempotente
    const otra = await llamar('migratePrivacy');
    assert.deepEqual(otra.data, { users: 0, events: 0, chat: 0, failed: 0 });
  });
});

describe('redondeo del GPS al crear (SEG-4, APK antiguos)', () => {
  async function esperar(comprobar) {
    const fin = Date.now() + 10000;
    while (Date.now() < fin) {
      if (await comprobar()) return;
      await new Promise((r) => setTimeout(r, 200));
    }
    assert.fail('el trigger no redondeó a tiempo');
  }

  test('una KK y una KK compartida con el GPS exacto se guardan a ~1 km', async () => {
    await db.doc('events/apkViejo').set({
      userId: 'x', timestamp: Timestamp.now(), latitude: 40.416775, longitude: -3.70379,
    });
    await db.doc('chat/apkViejo').set({
      userId: 'x', type: 'share_poop', content: 'kk', timestamp: Timestamp.now(),
      metadata: { latitude: 41.38879, longitude: 2.15899 },
    });
    await esperar(async () => (await db.doc('events/apkViejo').get()).get('latitude') === 40.42);
    await esperar(async () => (await db.doc('chat/apkViejo').get()).get('metadata.latitude') === 41.39);
    assert.equal((await db.doc('events/apkViejo').get()).get('longitude'), -3.7);
    assert.equal((await db.doc('chat/apkViejo').get()).get('metadata.longitude'), 2.16);
  });
});

describe('closeExpiredDuels (BUG-5)', () => {
  const duelo = (extra) => ({
    challengerId: 'reta', challengedId: 'retada',
    challengerName: 'Reta', challengedName: 'Retada',
    participants: ['reta', 'retada'], challengerCount: 3, challengedCount: 1,
    ...extra,
  });

  beforeEach(async () => {
    await Promise.all([
      db.doc('users/reta').set({ username: 'Reta' }),
      db.doc('users/retada').set({ username: 'Retada' }),
      db.doc('duels/vencido').set(duelo({ status: 'active', endDate: Timestamp.fromMillis(haceHoras(1)) })),
      db.doc('duels/vivo').set(duelo({ status: 'active', endDate: Timestamp.fromMillis(Date.now() + 86400000) })),
      db.doc('duels/pendienteViejo').set(duelo({ status: 'pending', startDate: Timestamp.fromMillis(haceHoras(8 * 24)) })),
      db.doc('duels/pendienteNuevo').set(duelo({ status: 'pending', startDate: Timestamp.fromMillis(haceHoras(24)) })),
    ]);
  });

  test('cierra los vencidos, borra los retos sin aceptar y no cuenta dos veces', async () => {
    await cloudFunctions.closeExpiredDuels.run({});
    await cloudFunctions.closeExpiredDuels.run({});

    assert.equal((await db.doc('duels/vencido').get()).get('status'), 'finished');
    assert.equal((await db.doc('duels/vivo').get()).get('status'), 'active');
    assert.equal((await db.doc('duels/pendienteViejo').get()).exists, false);
    assert.ok((await db.doc('duels/pendienteNuevo').get()).exists);

    const reta = (await db.doc('users/reta').get()).data();
    const retada = (await db.doc('users/retada').get()).data();
    assert.equal(reta.duelsCompleted, 1);
    assert.equal(retada.duelsCompleted, 1);
    assert.deepEqual(reta.achievements, ['duelist'], 'la ganadora recibe el logro');

    const avisos = await db.collection('chat').where('type', '==', 'system').get();
    assert.equal(avisos.size, 1);
  });
});
