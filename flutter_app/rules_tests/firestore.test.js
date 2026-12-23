// Tests de firestore.rules contra el emulador.
// Ejecutar desde flutter_app/:
//   firebase emulators:exec --only firestore --project demo-kkpenco "npm --prefix rules_tests test"
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  arrayRemove,
  arrayUnion,
  collection,
  deleteDoc,
  doc,
  getCountFromServer,
  getDoc,
  getDocs,
  increment,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-kkpenco',
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});

after(async () => {
  await env.cleanup();
});

const hace = (minutos) => Timestamp.fromMillis(Date.now() - minutos * 60 * 1000);

const evento = (uid, extra = {}) => ({
  userId: uid,
  timestamp: Timestamp.now(),
  consistency: 'Normal',
  color: 'Marrón',
  difficulty: 3,
  ...extra,
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/ana'), { username: 'Ana', role: 'user', kcoins: 50 });
    await setDoc(doc(db, 'users/bea'), { username: 'Bea', role: 'user', kcoins: 50 });
    await setDoc(doc(db, 'users/admin'), { username: 'Admin', role: 'admin' });
    await setDoc(doc(db, 'events/viejo'), evento('ana', { timestamp: hace(10) }));
    await setDoc(doc(db, 'events/reciente'), evento('ana', { timestamp: hace(1) }));
    await setDoc(doc(db, 'chat/m1'), {
      userId: 'ana', content: 'hola', timestamp: Timestamp.now(), type: 'text', reactions: {},
    });
    await setDoc(doc(db, 'duels/d1'), {
      challengerId: 'ana', challengedId: 'bea', participants: ['ana', 'bea'], status: 'pending',
    });
    await setDoc(doc(db, 'authorized_emails/x@y.com'), { email: 'x@y.com' });
  });
});

const como = (uid) => env.authenticatedContext(uid).firestore();
const anonimo = () => env.unauthenticatedContext().firestore();

describe('users', () => {
  test('sin sesión no se puede leer ningún perfil', async () => {
    await assertFails(getDoc(doc(anonimo(), 'users/ana')));
  });

  test('al registrarse no se puede crear el doc con rol admin', async () => {
    await assertFails(setDoc(doc(como('carla'), 'users/carla'), { username: 'C', role: 'admin' }));
    await assertSucceeds(setDoc(doc(como('carla'), 'users/carla'), { username: 'C', role: 'user' }));
  });

  test('el dueño no puede cambiarse el rol', async () => {
    await assertFails(updateDoc(doc(como('ana'), 'users/ana'), { role: 'admin' }));
  });

  test('el dueño puede cambiar su nombre', async () => {
    await assertSucceeds(updateDoc(doc(como('ana'), 'users/ana'), { username: 'Ana B.' }));
  });

  test('otro usuario no puede tocar los kcoins ajenos', async () => {
    await assertFails(updateDoc(doc(como('bea'), 'users/ana'), { kcoins: 0 }));
  });

  test('solo el admin borra usuarios', async () => {
    await assertFails(deleteDoc(doc(como('bea'), 'users/ana')));
    await assertSucceeds(deleteDoc(doc(como('admin'), 'users/ana')));
  });

  // REN-5: el widget calcula su puesto con un count() de los que van delante
  test('con sesión se puede contar quién va por delante en el ranking', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'users/ana'), { poopCount: 5 });
      await updateDoc(doc(ctx.firestore(), 'users/bea'), { poopCount: 9 });
    });
    const delante = (db) => query(collection(db, 'users'), where('poopCount', '>', 5));

    const snap = await assertSucceeds(getCountFromServer(delante(como('ana'))));
    assert.equal(snap.data().count, 1);
    await assertFails(getCountFromServer(delante(anonimo())));
  });
});

// SEG-2: límites de la economía en el propio doc
describe('users: economía del dueño', () => {
  const ana = () => doc(como('ana'), 'users/ana');
  const fijar = (datos) => env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), 'users/ana'), { username: 'Ana', role: 'user', ...datos }));

  test('el batch de addEvent pasa (poopCount +1, K$ de la KK, logros y contadores)', async () => {
    await fijar({ kcoins: 50, poopCount: 3, achievements: ['first_poop'], achStats: { totalCount: 3 } });
    await assertSucceeds(updateDoc(ana(), {
      poopCount: increment(1),
      kcoins: increment(30),
      currentStreak: 2,
      maxStreak: 9,
      lastPoop: Timestamp.now(),
      achStats: { totalCount: 4 },
      achievements: arrayUnion('streak_3', 'night_owl'),
    }));
  });

  test('los K$ suben como mucho 5000 por escritura y bajan libremente', async () => {
    await assertSucceeds(updateDoc(ana(), { kcoins: increment(5000) }));
    await assertFails(updateDoc(ana(), { kcoins: increment(5001) }));
    await assertSucceeds(updateDoc(ana(), { kcoins: 0 }));
  });

  test('desde un saldo negativo antiguo se puede volver a 0 (deleteEvent)', async () => {
    await fijar({ kcoins: -9000 });
    await assertSucceeds(updateDoc(ana(), { kcoins: 0 }));
  });

  test('poopCount solo cambia de uno en uno, también con datos en double', async () => {
    await fijar({ poopCount: 7.5 });
    await assertSucceeds(updateDoc(ana(), { poopCount: increment(-1) }));
    await assertSucceeds(updateDoc(ana(), { poopCount: increment(1) }));
    await assertFails(updateDoc(ana(), { poopCount: increment(2) }));
    await assertFails(updateDoc(ana(), { poopCount: 500 }));
  });

  test('duelsCompleted solo sube de uno en uno', async () => {
    await assertSucceeds(updateDoc(ana(), { duelsCompleted: increment(1) }));
    await assertFails(updateDoc(ana(), { duelsCompleted: increment(2) }));
    await assertFails(updateDoc(ana(), { duelsCompleted: 0 }));
  });

  test('la recompensa del chat escribe K$ y el contador del tope diario', async () => {
    await assertSucceeds(setDoc(ana(), {
      kcoins: increment(2),
      chatRewards: { day: '2026-12-14', reaction: 1, share: 0, photo: 0 },
    }, { merge: true }));
  });

  test('una skin solo se desbloquea pagando', async () => {
    await assertFails(updateDoc(ana(), { unlockedSkins: arrayUnion('👑') }));
    await assertSucceeds(updateDoc(ana(), {
      kcoins: increment(-30), unlockedSkins: arrayUnion('👑'),
    }));
  });

  test('al crear el doc no se puede regalar saldo ni KK', async () => {
    const carla = doc(como('carla'), 'users/carla');
    await assertFails(setDoc(carla, { username: 'C', kcoins: 999999 }));
    await assertFails(setDoc(carla, { username: 'C', poopCount: 50 }));
    await assertFails(setDoc(carla, { username: 'C', unlockedSkins: ['👑'] }));
    // addKcoins con merge sobre un doc que aún no existe
    await assertSucceeds(setDoc(carla, { kcoins: increment(15) }, { merge: true }));
  });

  test('el nombre de usuario tiene un máximo', async () => {
    // El máximo de la UI (30 caracteres) cabe aunque sean emojis
    await assertSucceeds(updateDoc(ana(), { username: '💩'.repeat(30) }));
    await assertFails(updateDoc(ana(), { username: 'x'.repeat(101) }));
    await assertFails(setDoc(doc(como('carla'), 'users/carla'), { username: 'x'.repeat(101) }));
  });
});

// SEG-4: email y tokens FCM, solo para el dueño
describe('users/{uid}/private', () => {
  test('el dueño lee y escribe su doc privado; nadie más', async () => {
    await assertSucceeds(setDoc(doc(como('ana'), 'users/ana/private/data'), {
      email: 'ana@x.com', fcmTokens: arrayUnion('t1'),
    }, { merge: true }));
    await assertSucceeds(getDoc(doc(como('ana'), 'users/ana/private/data')));
    await assertFails(getDoc(doc(como('bea'), 'users/ana/private/data')));
    await assertFails(setDoc(doc(como('bea'), 'users/ana/private/data'), { email: 'x' }));
    await assertFails(getDoc(doc(anonimo(), 'users/ana/private/data')));
  });
});

// ARQ-3: el panel de estadísticas lee la evolución mensual de todo el grupo
describe('users/{uid}/monthly_stats', () => {
  test('con sesión se leen las de cualquiera; solo el dueño o el admin escriben', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'users/ana/monthly_stats/2026-03'), {
        count: 4, estimatedWeight: 1200, month: '2026-03',
      }));

    const snap = await assertSucceeds(getDocs(collection(como('bea'), 'users/ana/monthly_stats')));
    assert.equal(snap.size, 1);
    await assertFails(getDocs(collection(anonimo(), 'users/ana/monthly_stats')));

    await assertFails(setDoc(doc(como('bea'), 'users/ana/monthly_stats/2026-03'), { count: 99 }));
    await assertSucceeds(setDoc(doc(como('ana'), 'users/ana/monthly_stats/2026-03'),
      { count: increment(1) }, { merge: true }));
  });
});

// SEG-2: lo único que un usuario puede escribir en el doc de otro
describe('users: recompensas del rival', () => {
  const anaVistaPorBea = () => doc(como('bea'), 'users/ana');

  test('al cerrar un duelo: duelsCompleted + 1 y el logro duelist', async () => {
    await assertSucceeds(setDoc(anaVistaPorBea(),
      { duelsCompleted: increment(1) }, { merge: true }));
    await assertSucceeds(setDoc(anaVistaPorBea(),
      { achievements: arrayUnion('duelist') }, { merge: true }));
  });

  test('no puede fijar duelsCompleted ni sumar más de uno', async () => {
    await assertFails(updateDoc(anaVistaPorBea(), { duelsCompleted: 5 }));
    await assertFails(updateDoc(anaVistaPorBea(), { duelsCompleted: increment(2) }));
  });

  test('no puede dar otros logros ni quitar los que hay', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      updateDoc(doc(ctx.firestore(), 'users/ana'), { achievements: ['first_poop'] }));
    await assertFails(updateDoc(anaVistaPorBea(), { achievements: arrayUnion('duel_master') }));
    await assertFails(updateDoc(anaVistaPorBea(), { achievements: ['duelist'] }));
    await assertFails(updateDoc(anaVistaPorBea(), { achievements: arrayRemove('first_poop') }));
  });

  test('no puede tocar nada más', async () => {
    await assertFails(updateDoc(anaVistaPorBea(), { kcoins: increment(1) }));
    await assertFails(updateDoc(anaVistaPorBea(), {
      duelsCompleted: increment(1), username: 'hackeada',
    }));
  });
});

describe('events', () => {
  test('no se puede crear un evento a nombre de otro', async () => {
    await assertFails(setDoc(doc(como('bea'), 'events/e1'), evento('ana')));
  });

  test('la dificultad debe estar entre 1 y 5', async () => {
    await assertFails(setDoc(doc(como('ana'), 'events/e1'), evento('ana', { difficulty: 6 })));
    await assertSucceeds(setDoc(doc(como('ana'), 'events/e1'), evento('ana')));
  });

  test('el dueño borra su evento solo durante 5 minutos', async () => {
    await assertSucceeds(deleteDoc(doc(como('ana'), 'events/reciente')));
    await assertFails(deleteDoc(doc(como('ana'), 'events/viejo')));
  });

  test('el admin puede borrar eventos antiguos', async () => {
    await assertSucceeds(deleteDoc(doc(como('admin'), 'events/viejo')));
  });

  test('nadie edita eventos ajenos (salvo el admin)', async () => {
    await assertFails(updateDoc(doc(como('bea'), 'events/viejo'), { notes: 'x' }));
    await assertSucceeds(updateDoc(doc(como('admin'), 'events/viejo'), { notes: 'x' }));
  });

  test('las notas tienen un máximo (SEG-5)', async () => {
    // El máximo de la UI (300 caracteres) cabe aunque sean emojis
    await assertSucceeds(setDoc(doc(como('ana'), 'events/e1'), evento('ana', { notes: '💩'.repeat(300) })));
    await assertFails(setDoc(doc(como('ana'), 'events/e2'), evento('ana', { notes: 'x'.repeat(1001) })));
    await assertFails(updateDoc(doc(como('ana'), 'events/viejo'), { notes: 'x'.repeat(1001) }));
  });

  test('una nota antigua larga no bloquea otros cambios del evento', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      updateDoc(doc(ctx.firestore(), 'events/viejo'), { notes: 'x'.repeat(3000) }));
    await assertSucceeds(updateDoc(doc(como('ana'), 'events/viejo'), { username: 'Ana' }));
  });
});

describe('chat', () => {
  test('no se puede firmar un mensaje con el uid de otro', async () => {
    await assertFails(setDoc(doc(como('bea'), 'chat/m2'), {
      userId: 'ana', content: 'suplantado', timestamp: Timestamp.now(),
    }));
  });

  test('un mensaje de sistema debe llevar senderUid propio', async () => {
    const sistema = { userId: 'system', type: 'system', content: 'logro', timestamp: Timestamp.now() };
    await assertFails(setDoc(doc(como('bea'), 'chat/s1'), { ...sistema, senderUid: 'ana' }));
    await assertSucceeds(setDoc(doc(como('bea'), 'chat/s2'), { ...sistema, senderUid: 'bea' }));
  });

  test('no se puede editar el contenido de un mensaje', async () => {
    await assertFails(updateDoc(doc(como('ana'), 'chat/m1'), { content: 'editado' }));
  });

  test('se puede reaccionar a un mensaje', async () => {
    await assertSucceeds(updateDoc(doc(como('bea'), 'chat/m1'), { reactions: { '👍': ['bea'] } }));
  });

  test('solo el autor o el admin borran un mensaje', async () => {
    await assertFails(deleteDoc(doc(como('bea'), 'chat/m1')));
    await assertSucceeds(deleteDoc(doc(como('ana'), 'chat/m1')));
  });

  test('el contenido de un mensaje tiene un máximo (SEG-5)', async () => {
    const msg = (content) => ({ userId: 'bea', content, timestamp: Timestamp.now(), type: 'text' });
    // El máximo de la UI (500 caracteres) cabe aunque sean emojis
    await assertSucceeds(setDoc(doc(como('bea'), 'chat/largo'), msg('💩'.repeat(500))));
    await assertFails(setDoc(doc(como('bea'), 'chat/enorme'), msg('x'.repeat(2001))));
  });
});

// SEG-3: cada uno solo toca lo suyo en reacciones y retos
describe('chat: reacciones y retos', () => {
  const m1 = (uid) => doc(como(uid), 'chat/m1');
  const fijar = (reactions, extra = {}) => env.withSecurityRulesDisabled((ctx) =>
    updateDoc(doc(ctx.firestore(), 'chat/m1'), { reactions, ...extra }));

  test('se añade y se quita la reacción propia', async () => {
    await fijar({ '👍': ['ana'] });
    await assertSucceeds(updateDoc(m1('bea'), { reactions: { '👍': ['ana', 'bea'] } }));
    // Al quitar la última de un emoji la app borra la clave
    await fijar({ '🔥': ['bea'] });
    await assertSucceeds(updateDoc(m1('bea'), { reactions: {} }));
  });

  test('no se puede añadir ni quitar la reacción de otro', async () => {
    await fijar({ '👍': ['ana'] });
    await assertFails(updateDoc(m1('bea'), { reactions: {} }));
    await assertFails(updateDoc(m1('bea'), { reactions: { '👍': ['ana', 'carla'] } }));
    await assertFails(updateDoc(m1('bea'), { reactions: { '👍': ['bea'] } }));
  });

  test('solo los 6 emojis del chat, y uno por escritura', async () => {
    await assertFails(updateDoc(m1('bea'), { reactions: { '🍆': ['bea'] } }));
    await assertFails(updateDoc(m1('bea'), { reactions: { '👍': ['bea'], '💩': ['bea'] } }));
  });

  test('una reacción antigua con otro emoji no bloquea las nuevas', async () => {
    await fijar({ '❤️': ['ana'] });
    await assertSucceeds(updateDoc(m1('bea'), { reactions: { '❤️': ['ana'], '👑': ['bea'] } }));
  });

  test('en un reto solo se escribe la entrada propia de attempts y el líder', async () => {
    await fijar({}, { metadata: { targetScore: 10, attempts: { ana: 3 } } });
    await assertSucceeds(updateDoc(m1('bea'), {
      metadata: { targetScore: 10, attempts: { ana: 3, bea: 12 }, leaderName: 'Bea', leaderScore: 12 },
    }));
    await assertFails(updateDoc(m1('bea'), {
      metadata: { targetScore: 10, attempts: { ana: 0, bea: 12 }, leaderName: 'Bea', leaderScore: 12 },
    }));
    await assertFails(updateDoc(m1('bea'), {
      metadata: { targetScore: 1, attempts: { ana: 3, bea: 12 }, leaderName: 'Bea', leaderScore: 12 },
    }));
  });
});

describe('typing', () => {
  test('solo se escribe el propio indicador', async () => {
    await assertFails(setDoc(doc(como('bea'), 'typing/ana'), { name: 'Ana' }));
    await assertSucceeds(setDoc(doc(como('bea'), 'typing/bea'), { name: 'Bea' }));
  });
});

describe('duels', () => {
  test('el retador debe ser quien firma', async () => {
    await assertFails(setDoc(doc(como('bea'), 'duels/d2'), {
      challengerId: 'ana', challengedId: 'bea', participants: ['ana', 'bea'], status: 'pending',
    }));
    await assertSucceeds(setDoc(doc(como('bea'), 'duels/d2'), {
      challengerId: 'bea', challengedId: 'ana', participants: ['bea', 'ana'], status: 'pending',
    }));
  });

  test('quien no participa no ve el duelo', async () => {
    await assertFails(getDoc(doc(como('carla'), 'duels/d1')));
    await assertSucceeds(getDoc(doc(como('bea'), 'duels/d1')));
  });

  test('el admin puede retirar el punto de un duelo ajeno', async () => {
    await assertSucceeds(updateDoc(doc(como('admin'), 'duels/d1'), { challengerCount: 0 }));
    await assertFails(updateDoc(doc(como('admin'), 'duels/d1'), { participants: ['ana', 'admin'] }));
  });

  test('no se pueden cambiar los participantes', async () => {
    await assertFails(updateDoc(doc(como('ana'), 'duels/d1'), { participants: ['ana', 'carla'] }));
    await assertSucceeds(updateDoc(doc(como('bea'), 'duels/d1'), { status: 'active' }));
  });
});

describe('reports', () => {
  // m1 es un mensaje de ana que dice «hola»
  const denuncia = (extra = {}) => ({
    reporterUid: 'bea',
    reportedUid: 'ana',
    reportedName: 'Ana',
    reason: 'Acoso o insultos',
    messageId: 'm1',
    content: 'hola',
    timestamp: serverTimestamp(),
    ...extra,
  });
  const deUsuario = (extra = {}) => {
    const { messageId, content, ...resto } = denuncia();
    return { ...resto, ...extra };
  };

  test('se puede denunciar un mensaje ajeno, y repetirlo cambia el motivo', async () => {
    const ref = doc(como('bea'), 'reports/bea_m1');
    await assertSucceeds(setDoc(ref, denuncia()));
    await assertSucceeds(setDoc(ref, denuncia({ reason: 'Otro motivo' })));
  });

  test('una foto se denuncia con su URL', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'chat/foto'), {
      userId: 'ana', content: 'foto', timestamp: Timestamp.now(), type: 'image',
      metadata: { imagePath: 'https://x/1.jpg' },
    }));
    const ref = doc(como('bea'), 'reports/bea_foto');
    const foto = { messageId: 'foto', content: 'foto' };
    await assertFails(setDoc(ref, denuncia({ ...foto, imageUrl: 'https://x/otra.jpg' })));
    await assertSucceeds(setDoc(ref, denuncia({ ...foto, imageUrl: 'https://x/1.jpg' })));
  });

  test('se puede denunciar a un usuario', async () => {
    await assertSucceeds(setDoc(doc(como('bea'), 'reports/bea_user_ana'), deUsuario()));
    await assertFails(setDoc(doc(como('bea'), 'reports/bea_user_ana'), deUsuario({ content: 'inventado' })));
  });

  test('no se puede falsear una denuncia', async () => {
    const db = como('bea');
    const ref = doc(db, 'reports/bea_m1');
    await assertFails(setDoc(ref, denuncia({ content: 'algo que ana no dijo' })));
    await assertFails(setDoc(ref, denuncia({ reportedUid: 'carla' })));
    await assertFails(setDoc(ref, denuncia({ reporterUid: 'carla' })));
    await assertFails(setDoc(ref, denuncia({ reason: 'porque sí' })));
    await assertFails(setDoc(ref, denuncia({ timestamp: hace(60) })));
    await assertFails(setDoc(ref, denuncia({ extra: 1 })));
    await assertFails(setDoc(doc(db, 'reports/otro_id'), denuncia()));
    await assertFails(setDoc(doc(db, 'reports/bea_nada'), denuncia({ messageId: 'nada' })));
    await assertFails(setDoc(doc(anonimo(), 'reports/bea_m1'), denuncia()));
  });

  test('solo el admin ve y retira las denuncias', async () => {
    await assertSucceeds(setDoc(doc(como('bea'), 'reports/bea_m1'), denuncia()));
    for (const uid of ['ana', 'bea']) {
      await assertFails(getDocs(collection(como(uid), 'reports')));
      await assertFails(deleteDoc(doc(como(uid), 'reports/bea_m1')));
    }
    await assertSucceeds(getDocs(collection(como('admin'), 'reports')));
    await assertSucceeds(deleteDoc(doc(como('admin'), 'reports/bea_m1')));
  });
});

describe('authorized_emails', () => {
  test('solo el admin lee la whitelist', async () => {
    await assertFails(getDoc(doc(como('ana'), 'authorized_emails/x@y.com')));
    await assertSucceeds(getDoc(doc(como('admin'), 'authorized_emails/x@y.com')));
  });
});
