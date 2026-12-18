// Proves (or disproves) that one activation code can register more than one
// student. Run it against firestore.rules on the emulator:
//   - before 01-activation-code.patch: the attack lines print VULNERABLE, exit 1
//   - after the patch: every line prints OK, exit 0
// It talks only to the local emulator. It never touches the real project.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  setDoc,
  getDocs,
  collection,
  query,
  where,
  writeBatch,
  runTransaction,
  serverTimestamp,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const CODE = 'ABCD2345'; // the code the attacker reuses
const CODE_OK = 'WXYZ6789'; // a second code, for the honest app flow
const future = Timestamp.fromDate(new Date(Date.now() + 30 * 24 * 3600 * 1000));

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', TEACHER), { role: 'teacher', name: 'مدرس' });
  await setDoc(doc(db, 'teachers', TEACHER), {
    name: 'مدرس',
    allowedGrades: [3, 4],
    status: 'active',
  });
  await setDoc(doc(db, 'packages', 'pkg-30'), { name: 'باقة', durationDays: 30 });
  for (const code of [CODE, CODE_OK]) {
    await setDoc(doc(db, 'codes', code), {
      code,
      teacherId: TEACHER,
      packageId: 'pkg-30',
      allowedGrades: [3, 4],
      isUsed: false,
      expiresAt: future,
      createdAt: Timestamp.now(),
    });
  }
});

const lines = [];
let failed = false;
// expectAllowed=true: the write is something the app must be able to do.
// expectAllowed=false: the write is an attack the rules must refuse.
// The check is written out rather than left to assertFails/assertSucceeds: a
// refusal can come from the rules or from the client's own guard inside the
// transaction, and assertFails rethrows anything that is not a Firebase error,
// which made a refusal look like an allowed write.
async function check(name, makePromise, expectAllowed) {
  try {
    await makePromise();
    if (expectAllowed) lines.push(`OK          ${name}`);
    else {
      failed = true;
      lines.push(`VULNERABLE  ${name} (the rules allowed it)`);
    }
  } catch (error) {
    if (expectAllowed) {
      failed = true;
      lines.push(`BROKEN      ${name} :: ${String(error?.message).slice(0, 200)}`);
    } else {
      lines.push(`OK          ${name} (refused)`);
    }
  }
}

const dbFor = (uid) => testEnv.authenticatedContext(uid).firestore();

const studentFields = (sid, uid, code) => ({
  studentId: sid,
  authUid: uid,
  name: 'طالب',
  teacherId: TEACHER,
  grade: 3,
  parentPhone: '01000000002',
  status: 'active',
  deviceId: 'a'.repeat(32),
  activationCode: code,
  createdAt: serverTimestamp(),
  totalScore: 0,
});
const userFields = (sid) => ({
  role: 'student',
  name: 'طالب',
  studentId: sid,
  createdAt: serverTimestamp(),
});

// The attack: what a modified client sends. It creates the student and the
// profile exactly like the app, and simply leaves out the write that marks the
// code as used.
const registerWithoutSpendingCode = (uid, sid, code) => () => {
  const db = dbFor(uid);
  const batch = writeBatch(db);
  batch.set(doc(db, 'students', sid), studentFields(sid, uid, code));
  batch.set(doc(db, 'users', uid), userFields(sid));
  return batch.commit();
};

// The honest flow: the same transaction the app runs in
// FirestoreStudentRepository.register.
const registerLikeTheApp = (uid, sid, code) => () => {
  const db = dbFor(uid);
  return runTransaction(db, async (tx) => {
    const snap = await tx.get(doc(db, 'codes', code));
    if (!snap.exists() || snap.data().isUsed !== false) throw new Error('code not usable');
    tx.set(doc(db, 'students', sid), studentFields(sid, uid, code));
    tx.set(doc(db, 'users', uid), userFields(sid));
    tx.update(doc(db, 'codes', code), {
      isUsed: true,
      studentId: sid,
      usedAt: serverTimestamp(),
    });
  });
};

await check(
  'attack: first student registers with the code and does not spend it',
  registerWithoutSpendingCode('attacker-1', 'sid-attacker-1', CODE),
  false,
);
await check(
  'attack: second student registers with the same code',
  registerWithoutSpendingCode('attacker-2', 'sid-attacker-2', CODE),
  false,
);
await check(
  'attack: third student registers with the same code',
  registerWithoutSpendingCode('attacker-3', 'sid-attacker-3', CODE),
  false,
);

await check(
  'app flow: a student registers and the code is spent in the same transaction',
  registerLikeTheApp('honest-1', 'sid-honest-1', CODE_OK),
  true,
);
await check(
  'a spent code cannot register a second student (app flow)',
  registerLikeTheApp('honest-2', 'sid-honest-2', CODE_OK),
  false,
);
await check(
  'a spent code cannot register a second student (attack flow)',
  registerWithoutSpendingCode('attacker-4', 'sid-attacker-4', CODE_OK),
  false,
);
await check(
  'attack: spend a code against a student record that belongs to someone else',
  () => {
    // sid-honest-1 belongs to honest-1. attacker-5 tries to mark CODE as used
    // on it, which would burn the code without registering anybody.
    const db = dbFor('attacker-5');
    return setDoc(
      doc(db, 'codes', CODE),
      { isUsed: true, studentId: 'sid-honest-1', usedAt: serverTimestamp() },
      { merge: true },
    );
  },
  false,
);

// What actually ended up in the database.
let studentsOnCode = 0;
let codeStillUnused = false;
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  const snap = await getDocs(
    query(collection(db, 'students'), where('activationCode', '==', CODE)),
  );
  studentsOnCode = snap.size;
  codeStillUnused = (await getDoc(doc(db, 'codes', CODE))).data().isUsed === false;
});

console.log(lines.join('\n'));
console.log(
  `\nStudents registered with code ${CODE}: ${studentsOnCode}` +
    ` (code still marked unused: ${codeStillUnused})`,
);
if (studentsOnCode > 1) failed = true;
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. One activation code registers at most one student.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
