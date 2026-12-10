// Tests de firestore.rules contra el emulador.
// Ejecutar desde flutter_app/:
//   firebase emulators:exec --only firestore --project demo-kkpenco "npm --prefix rules_tests test"
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  deleteDoc,
  doc,
  getDoc,
  setDoc,
  updateDoc,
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

  // Comportamiento actual (recompensas de duelo escritas por el rival).
  // SEG-2 lo restringirá en la Fase 4.
  test('otro usuario puede tocar duelsCompleted ajeno (permisivo, SEG-2)', async () => {
    await assertSucceeds(updateDoc(doc(como('bea'), 'users/ana'), { duelsCompleted: 1 }));
  });

  test('solo el admin borra usuarios', async () => {
    await assertFails(deleteDoc(doc(como('bea'), 'users/ana')));
    await assertSucceeds(deleteDoc(doc(como('admin'), 'users/ana')));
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

describe('authorized_emails', () => {
  test('solo el admin lee la whitelist', async () => {
    await assertFails(getDoc(doc(como('ana'), 'authorized_emails/x@y.com')));
    await assertSucceeds(getDoc(doc(como('admin'), 'authorized_emails/x@y.com')));
  });
});
