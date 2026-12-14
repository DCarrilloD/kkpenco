// Tests de las Cloud Functions contra los emuladores (Fase 3 del plan).
// Ejecutar desde flutter_app/:
//   firebase emulators:exec --only auth,firestore,functions,storage --project demo-kkpenco "npm --prefix rules_tests run test:functions"
import { createRequire } from 'node:module';
import { beforeEach, describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp as initAdminApp } from 'firebase-admin/app';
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

async function nuevaUsuaria(nombre) {
  const email = `${nombre.toLowerCase()}-${Date.now()}@test.com`;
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
        { timestamp: haceHoras(2), notes: 'x'.repeat(600), duration: 120.6 },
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
    ]);

    await llamar('deleteMyAccount');

    for (const ruta of ['events/e1', 'chat/mio', 'chat/logro', 'duels/d1', `typing/${uid}`, `users/${uid}`]) {
      assert.equal((await db.doc(ruta).get()).exists, false, `${ruta} debería haberse borrado`);
    }
    assert.ok((await db.doc('chat/ajeno').get()).exists);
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
