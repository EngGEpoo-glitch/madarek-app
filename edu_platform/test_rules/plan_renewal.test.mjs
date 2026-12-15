// Renewal: an unused code from the administrator extends a student's plan, and
// nothing else about the student record may move.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  doc,
  setDoc,
  updateDoc,
  runTransaction,
  serverTimestamp,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const STUDENT_UID = 'student-uid';
const SID = 'sid-1';
const PACKAGE = 'pkg-30';
const CODE = 'RENEW123';

const day = 24 * 60 * 60 * 1000;
const inDays = (days) => Timestamp.fromDate(new Date(Date.now() + days * day));

async function seed(codeIsUsed = false, codeExpiresInDays = 30) {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب',
      studentId: SID,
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
    await setDoc(doc(db, 'codes', CODE), {
      code: CODE,
      teacherId: TEACHER,
      packageId: PACKAGE,
      allowedGrades: [3],
      isUsed: codeIsUsed,
      expiresAt: inDays(codeExpiresInDays),
      createdAt: Timestamp.now(),
    });
  });
}

const student = () => testEnv.authenticatedContext(STUDENT_UID).firestore();

const lines = [];
let failed = false;
async function check(name, run, shouldPass) {
  try {
    await run();
    if (shouldPass) lines.push(`OK          ${name}`);
    else {
      failed = true;
      lines.push(`VULNERABLE  ${name} (allowed)`);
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

const redeem = (days = 30, extraCodeFields = {}) => {
  const db = student();
  return runTransaction(db, async (tx) => {
    const codeRef = doc(db, 'codes', CODE);
    const studentRef = doc(db, 'students', SID);
    const codeSnapshot = await tx.get(codeRef);
    if (!codeSnapshot.exists()) throw new Error('no code');
    tx.update(studentRef, {
      subscriptionEndsAt: inDays(days),
      lastRenewalCode: CODE,
    });
    tx.update(codeRef, {
      isUsed: true,
      studentId: SID,
      usedAt: serverTimestamp(),
      ...extraCodeFields,
    });
  });
};

// 1. the honest renewal
await seed();
await check('renewing with an unused code', () => redeem(30), true);

// A code document can be read before anyone signs in, so a renewal may never
// put a secret on it - not the student's code, not anything else.
await seed();
await check(
  "a renewal recording the student's code on the code document",
  () => redeem(30, { studentActivationCode: 'ORIGINAL' }),
  false,
);
await seed();
await check(
  'a renewal recording an arbitrary extra field',
  () => redeem(30, { anything: 'x' }),
  false,
);

// 2. the same code cannot buy two periods
await seed();
await redeem(30); // the first redemption spends it
await check('spending the same code twice', () => redeem(30), false);

// 3. the date may not move without a code
await seed();
await check(
  'moving the end date without a code',
  () => updateDoc(doc(student(), 'students', SID), { subscriptionEndsAt: inDays(30) }),
  false,
);

// 4. an expired code is worth nothing
await seed(false, -1);
await check('renewing with an expired code', () => redeem(30), false);

// 5. one code buys one package, not a year
await seed();
await check('renewing for longer than the package', () => redeem(365), false);

// 6. nothing else about the student may move
await seed();
await check(
  'renewing while also raising the score',
  () => {
    const db = student();
    return runTransaction(db, async (tx) => {
      const codeRef = doc(db, 'codes', CODE);
      const studentRef = doc(db, 'students', SID);
      await tx.get(codeRef);
      tx.update(studentRef, {
        subscriptionEndsAt: inDays(30),
        lastRenewalCode: CODE,
        totalScore: 999,
      });
      tx.update(codeRef, { isUsed: true, studentId: SID, usedAt: serverTimestamp() });
    });
  },
  false,
);

console.log(lines.join('\n'));
console.log(
  failed ? '\nRESULT: FAILED.' : '\nRESULT: PASSED. A code buys one period, and nothing else moves.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
