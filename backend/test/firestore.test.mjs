import {readFileSync} from 'node:fs';
import {after, before, beforeEach, test} from 'node:test';
import {assertFails, assertSucceeds, initializeTestEnvironment} from '@firebase/rules-unit-testing';
import {doc, collection, getDoc, getDocs, setDoc, deleteDoc, serverTimestamp, Timestamp, writeBatch} from 'firebase/firestore';

let env;
const now = () => Math.floor(Date.now() / 1000);
const context = (uid, claims = {}) => env.authenticatedContext(uid, {
  firebase: {sign_in_provider: 'apple.com'}, auth_time: now(), ...claims,
}).firestore();
const owner = db => doc(db, 'players/alice');
const save = db => doc(db, 'players/alice/progress/current');
const data = (revision = 'revision-number-one', baseRevision = null) => ({
  schema: 1, snapshot: '{"format":"gilt-progress","version":1}', revision,
  baseRevision, updatedAt: serverTimestamp(),
});

before(async () => {
  env = await initializeTestEnvironment({projectId: 'demo-rollrise', firestore: {
    host: '127.0.0.1', port: 8811,
    rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
  }});
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(owner(db), {schema: 1, createdAt: Timestamp.now()});
  });
});
after(async () => { await env?.cleanup(); });

test('an Apple-signed-in owner can create and read their save', async () => {
  const db = context('alice');
  await assertSucceeds(setDoc(save(db), data()));
  await assertSucceeds(getDoc(save(db)));
});

test('guests cannot read or write player data', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(owner(db)));
  await assertFails(getDoc(save(db)));
  await assertFails(setDoc(save(db), data()));
});

test('another signed-in account cannot read, write or delete the save', async () => {
  const db = context('bob');
  await assertFails(getDoc(owner(db)));
  await assertFails(getDoc(save(db)));
  await assertFails(setDoc(save(db), data()));
  await assertFails(deleteDoc(save(db)));
});

test('unsupported providers cannot use the account save collection', async () => {
  const db = context('alice', {firebase: {sign_in_provider: 'password'}});
  await assertFails(getDoc(owner(db)));
  await assertFails(setDoc(save(db), data()));
});

test('a Google owner can activate, save, restore and delete their account', async () => {
  const db = context('bob', {firebase: {sign_in_provider: 'google.com'}});
  const account = doc(db, 'players/bob');
  const progress = doc(db, 'players/bob/progress/current');
  await assertSucceeds(setDoc(account, {schema: 1, createdAt: serverTimestamp()}));
  await assertSucceeds(setDoc(progress, data()));
  await assertSucceeds(getDoc(progress));
  await assertSucceeds(setDoc(progress, data('revision-number-two', 'revision-number-one')));
  await assertFails(setDoc(progress, data('revision-number-three', 'revision-number-one')));
  await assertFails(getDoc(save(db)));
  await assertFails(setDoc(save(db), data()));
  await assertFails(getDocs(collection(db, 'players')));
  const batch = writeBatch(db);
  batch.delete(progress); batch.delete(account);
  await assertSucceeds(batch.commit());
  await assertFails(setDoc(progress, data()));
});

test('an old Google session cannot reactivate or delete an account', async () => {
  const db = context('alice', {firebase: {sign_in_provider: 'google.com'}, auth_time: now() - 600});
  await assertFails(deleteDoc(owner(db)));
  await assertFails(deleteDoc(save(db)));
  const other = context('bob', {firebase: {sign_in_provider: 'google.com'}, auth_time: now() - 600});
  await assertFails(setDoc(doc(other, 'players/bob'), {schema: 1, createdAt: serverTimestamp()}));
});

test('players and progress cannot be enumerated', async () => {
  const db = context('alice');
  await assertFails(getDocs(collection(db, 'players')));
  await assertFails(getDocs(collection(db, 'players/alice/progress')));
});

test('a fresh explicit sign-in can activate an account', async () => {
  const db = context('bob');
  await assertSucceeds(setDoc(doc(db, 'players/bob'), {schema: 1, createdAt: serverTimestamp()}));
});

test('an old session cannot reactivate a deleted account', async () => {
  const db = context('bob', {auth_time: now() - 600});
  await assertFails(setDoc(doc(db, 'players/bob'), {schema: 1, createdAt: serverTimestamp()}));
});

test('account metadata rejects extra personal data and modifications', async () => {
  const db = context('bob');
  await assertFails(setDoc(doc(db, 'players/bob'), {schema: 1, createdAt: serverTimestamp(), email: 'not-needed@example.com'}));
  await assertFails(setDoc(owner(context('alice')), {schema: 1, createdAt: serverTimestamp()}));
});

test('a save update must reference its current revision', async () => {
  const db = context('alice');
  await assertSucceeds(setDoc(save(db), data()));
  await assertSucceeds(setDoc(save(db), data('revision-number-two', 'revision-number-one')));
  await assertFails(setDoc(save(db), data('revision-number-three', 'revision-number-one')));
});

test('reusing a revision cannot conceal an update', async () => {
  const db = context('alice');
  await assertSucceeds(setDoc(save(db), data()));
  await assertFails(setDoc(save(db), data('revision-number-one', 'revision-number-one')));
});

test('a new save cannot claim an existing parent revision', async () => {
  await assertFails(setDoc(save(context('alice')), data('revision-number-two', 'revision-number-one')));
});

test('an unsupported schema or additional field is rejected', async () => {
  const db = context('alice');
  await assertFails(setDoc(save(db), {...data(), schema: 2}));
  await assertFails(setDoc(save(db), {...data(), public: true}));
});

test('empty, oversized and multibyte oversized snapshots are rejected', async () => {
  const db = context('alice');
  for (const snapshot of ['', 'x'.repeat(262145), '€'.repeat(100000)]) {
    await assertFails(setDoc(save(db), {...data(), snapshot}));
  }
});

test('timestamps must be generated by the server', async () => {
  await assertFails(setDoc(save(context('alice')), {...data(), updatedAt: Timestamp.fromMillis(0)}));
});

test('a deleted account marker prevents automatic recreation of progress', async () => {
  const db = context('alice');
  await assertSucceeds(deleteDoc(owner(db)));
  await assertFails(setDoc(save(db), data()));
});

test('fresh reauthentication permits deleting the account and save together', async () => {
  const db = context('alice');
  await assertSucceeds(setDoc(save(db), data()));
  const batch = writeBatch(db);
  batch.delete(save(db)); batch.delete(owner(db));
  await assertSucceeds(batch.commit());
  await assertFails(setDoc(save(db), data()));
});

test('an old session cannot delete an account or its save', async () => {
  const db = context('alice', {auth_time: now() - 600});
  await assertFails(deleteDoc(owner(db)));
  await assertFails(deleteDoc(save(db)));
});

test('unrelated paths and additional save slots remain inaccessible', async () => {
  const db = context('alice');
  await assertFails(setDoc(doc(db, 'players/alice/progress/other'), data()));
  await assertFails(setDoc(doc(db, 'admin/settings'), {public: true}));
});
