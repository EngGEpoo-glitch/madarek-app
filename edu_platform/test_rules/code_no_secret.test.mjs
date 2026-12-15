// A code document is readable before anyone signs in - that is how a student
// gets back in with their own code - so it may never carry a secret. The three
// keys a spent code may hold are isUsed, studentId and usedAt, and nothing else.
//
// The comment in the rules says so; this file is what enforces it. Every case
// below adds one more key to a code document on a path a client can reach, and
// the run fails with SECRET if the rules let it through.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDocs,
  runTransaction,
  serverTimestamp,
  setDoc,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: {
    rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8'),
  },
});

const TEACHER = 'teacher-uid';
const ADMIN = 'admin-uid';
const STUDENT_UID = 'student-uid';
const SID = 'sid-1';
const PACKAGE = 'pkg-30';
const RENEWAL = 'RENEW123';
const FRESH = 'FRESH234';

const day = 24 * 60 * 60 * 1000;
const inDays = (days) => Timestamp.fromDate(new Date(Date.now() + days * day));

// Keys a well-meaning or careless change might put on a code document. Each one
// is a secret if it is ever there: the student's own code, or a password.
const FORBIDDEN_KEYS = [
  'studentActivationCode',
  'activationCode',
  'studentCode',
  'password',
  'pin',
  'secret',
];

async function seed() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'إدارة' });
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب',
      studentId: SID,
    });
    await setDoc(doc(db, 'teachers', TEACHER), {
      name: 'مدرس',
      allowedGrades: [3],
      status: 'active',
    });
    await setDoc(doc(db, 'students', SID), {
      studentId: SID,
      authUid: STUDENT_UID,
      name: 'طالب',
      teacherId: TEACHER,
      grade: 3,
      parentPhone: '0100000000',
      status: 'active',
      activationCode: 'ORIGINAL',
      createdAt: Timestamp.now(),
      totalScore: 0,
      subscriptionEndsAt: inDays(-1),
    });
    await setDoc(doc(db, 'packages', PACKAGE), {
      name: 'باقة شهر',
      codeCount: 100,
      durationDays: 30,
      price: 500,
    });
    // An unused renewal code, and an unused registration code.
    for (const id of [RENEWAL, FRESH]) {
      await setDoc(doc(db, 'codes', id), {
        code: id,
        teacherId: TEACHER,
        packageId: PACKAGE,
        allowedGrades: [3],
        isUsed: false,
        expiresAt: inDays(30),
        createdAt: Timestamp.now(),
      });
    }
  });
}

const studentDb = () => testEnv.authenticatedContext(STUDENT_UID).firestore();

// The renewal the app performs: spend the code and move the end date together.
const renew = (extraCodeFields = {}) => {
  const db = studentDb();
  return runTransaction(db, async (tx) => {
    const codeRef = doc(db, 'codes', RENEWAL);
    await tx.get(codeRef);
    tx.update(doc(db, 'students', SID), {
      subscriptionEndsAt: inDays(30),
      lastRenewalCode: RENEWAL,
    });
    tx.update(codeRef, {
      isUsed: true,
      studentId: SID,
      usedAt: serverTimestamp(),
      ...extraCodeFields,
    });
  });
};

// The registration the app performs: create the student and spend the code.
const register = (extraCodeFields = {}) => {
  const db = testEnv.authenticatedContext('fresh-student-uid').firestore();
  return runTransaction(db, async (tx) => {
    const codeRef = doc(db, 'codes', FRESH);
    const code = (await tx.get(codeRef)).data();
    tx.set(doc(db, 'students', 'new-student-id'), {
      studentId: 'new-student-id',
      authUid: 'fresh-student-uid',
      name: 'طالب جديد',
      teacherId: code.teacherId,
      grade: 3,
      parentPhone: '01001234567',
      subscriptionEndsAt: inDays(30),
      status: 'active',
      activationCode: FRESH,
      createdAt: serverTimestamp(),
      totalScore: 0,
    });
    tx.set(doc(db, 'users', 'fresh-student-uid'), {
      role: 'student',
      name: 'طالب جديد',
      studentId: 'new-student-id',
      createdAt: serverTimestamp(),
    });
    tx.update(codeRef, {
      isUsed: true,
      studentId: 'new-student-id',
      usedAt: serverTimestamp(),
      ...extraCodeFields,
    });
  });
};

const lines = [];
let failed = false;
async function check(name, run, shouldPass, tag = 'BROKEN') {
  try {
    await run();
    if (shouldPass) lines.push(`OK          ${name}`);
    else {
      failed = true;
      lines.push(`${tag}      ${name} (the rules allowed it)`);
    }
  } catch (error) {
    const denied = /PERMISSION_DENIED|permission-denied|insufficient/i.test(
      String(error?.message ?? error),
    );
    if (!shouldPass && denied) lines.push(`OK          ${name} (refused)`);
    else {
      failed = true;
      lines.push(
        `BROKEN      ${name} :: ${String(error?.message ?? error).slice(0, 160)}`,
      );
    }
  }
}

// 1. the honest paths still work
await seed();
await check('a renewal that writes only isUsed, studentId and usedAt', () => renew(), true);

await seed();
await check(
  'a registration that writes only isUsed, studentId and usedAt',
  () => register(),
  true,
);

// 2. no path may add a key to a code document
for (const key of FORBIDDEN_KEYS) {
  await seed();
  await check(
    `a renewal adding "${key}" to the code document`,
    () => renew({ [key]: 'ORIGINAL' }),
    false,
    'SECRET',
  );
}

for (const key of FORBIDDEN_KEYS) {
  await seed();
  await check(
    `a registration adding "${key}" to the code document`,
    () => register({ [key]: FRESH }),
    false,
    'SECRET',
  );
}

// 3. the create side: an administrator may not mint a code that carries one
await seed();
await check(
  'an administrator creating a code that carries the student code',
  () => {
    const db = testEnv.authenticatedContext(ADMIN).firestore();
    return setDoc(doc(db, 'codes', 'NEWCODE2'), {
      code: 'NEWCODE2',
      teacherId: TEACHER,
      packageId: PACKAGE,
      allowedGrades: [3],
      isUsed: false,
      expiresAt: inDays(30),
      createdAt: serverTimestamp(),
      studentActivationCode: 'ORIGINAL',
    });
  },
  false,
  'SECRET',
);

// 4. the invariant over the whole store: after every honest write above, no
// code document holds a key outside the documented three.
await seed();
await renew();
const allowed = new Set(['code', 'teacherId', 'packageId', 'allowedGrades', 'isUsed', 'expiresAt', 'createdAt', 'studentId', 'usedAt']);
const stray = [];
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const snapshot = await getDocs(collection(ctx.firestore(), 'codes'));
  for (const document of snapshot.docs) {
    for (const key of Object.keys(document.data())) {
      if (!allowed.has(key)) stray.push(`${document.id}.${key}`);
    }
  }
});
if (stray.length === 0) {
  lines.push('OK          no code document holds a key outside the documented set');
} else {
  failed = true;
  lines.push(`SECRET      a code document carries a secret: ${stray.join(', ')}`);
}

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. A code document holds no secret, on any path a client can reach.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
