// The code is the student's only credential, so it is tied to one phone: the
// first phone that uses it records itself on the student, any other phone is
// refused, and only the student's own teacher can clear the binding for one
// new phone.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  doc,
  setDoc,
  updateDoc,
  serverTimestamp,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: {
    rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8'),
  },
});

const TEACHER = 'teacher-uid';
const OTHER_TEACHER = 'teacher-other';
const STUDENT_UID = 'student-uid';
const SID = 'sid-1';
const PHONE_A = 'a'.repeat(32);
const PHONE_B = 'b'.repeat(32);
const PHONE_C = 'c'.repeat(32);

const baseStudent = {
  studentId: SID,
  authUid: STUDENT_UID,
  name: 'طالب',
  teacherId: TEACHER,
  grade: 3,
  parentPhone: '01000000000',
  status: 'active',
  activationCode: 'CODE1234',
  createdAt: Timestamp.now(),
  totalScore: 0,
};

async function seed({ deviceId } = {}) {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب',
      studentId: SID,
    });
    for (const uid of [TEACHER, OTHER_TEACHER]) {
      await setDoc(doc(db, 'users', uid), { role: 'teacher', name: 'مدرس' });
    }
    await setDoc(doc(db, 'students', SID), {
      ...baseStudent,
      ...(deviceId === undefined ? {} : { deviceId }),
    });
  });
}

const asStudent = () => testEnv.authenticatedContext(STUDENT_UID).firestore();
const asTeacher = (uid = TEACHER) =>
  testEnv.authenticatedContext(uid).firestore();

const bind = (deviceId, uid = STUDENT_UID) =>
  updateDoc(doc(testEnv.authenticatedContext(uid).firestore(), 'students', SID), {
    deviceId,
    deviceBoundAt: serverTimestamp(),
  });

const reset = (uid = TEACHER, extra = {}) =>
  updateDoc(doc(asTeacher(uid), 'students', SID), {
    deviceId: '',
    deviceResetAt: serverTimestamp(),
    deviceResetBy: uid,
    ...extra,
  });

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

// 1. the first phone binds the student
await seed();
await check('the first phone binds an unbound student', () => bind(PHONE_A), true);

// 2. once bound, no phone may move the binding, including the bound one
await seed({ deviceId: PHONE_A });
await check('a second phone takes over the binding', () => bind(PHONE_B), false);
await check('the bound phone rewrites its own binding', () => bind(PHONE_A), false);

// 3. the student cannot free themselves
await seed({ deviceId: PHONE_A });
await check(
  'the student clears their own binding',
  () =>
    updateDoc(doc(asStudent(), 'students', SID), {
      deviceId: '',
      deviceResetAt: serverTimestamp(),
      deviceResetBy: STUDENT_UID,
    }),
  false,
);

// 4. the student's own teacher resets, and only the binding changes
await seed({ deviceId: PHONE_A });
await check("the student's teacher resets the binding", () => reset(), true);

await seed({ deviceId: PHONE_A });
await check(
  'the reset also changes the name',
  () => reset(TEACHER, { name: 'اسم تاني' }),
  false,
);

await seed({ deviceId: PHONE_A });
await check('another teacher resets the binding', () => reset(OTHER_TEACHER), false);

// 5. after a reset the student binds one new phone, then the door shuts again
await seed({ deviceId: PHONE_A });
try {
  await reset();
} catch (_) {
  // A build whose rules have no reset leaves the binding in place; the two
  // checks below then fail, which is the evidence that the reset is new.
}
await check('after a reset the student binds a new phone', () => bind(PHONE_B), true);
await check('after that, a third phone is refused', () => bind(PHONE_C), false);

// 6. registration without a device id is refused, so no code can start unbound
// One fresh, unspent code and the records registration reads.
async function seedRegistration() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب',
      studentId: SID,
    });
    await setDoc(doc(db, 'teachers', TEACHER), { name: 'مدرس', allowedGrades: [3] });
    await setDoc(doc(db, 'packages', 'pkg-1'), {
      name: 'باقة',
      codeCount: 50,
      durationDays: 30,
      price: 100,
    });
    await setDoc(doc(db, 'codes', 'CODE1234'), {
      code: 'CODE1234',
      teacherId: TEACHER,
      packageId: 'pkg-1',
      allowedGrades: [3],
      isUsed: false,
      expiresAt: Timestamp.fromDate(new Date(Date.now() + 86400000)),
      createdAt: Timestamp.now(),
    });
  });
}

// The end date the seeded code carries, which is what the app now stores.
const codeEndDate = () =>
  Timestamp.fromDate(new Date(Date.now() + 86400000));

const register = (extra = {}) => {
  const db = asStudent();
  return (async () => {
    const { runTransaction } = await import('firebase/firestore');
    return runTransaction(db, async (tx) => {
      const codeRef = doc(db, 'codes', 'CODE1234');
      const code = (await tx.get(codeRef)).data();
      tx.set(doc(db, 'students', SID), {
        ...baseStudent,
        // createdAt is pinned to the server clock by the rules, and the plan
        // may not run past the package the code was sold with.
        createdAt: serverTimestamp(),
        subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() + 30 * 86400000)),
        ...extra,
      });
      tx.update(codeRef, {
        isUsed: true,
        studentId: SID,
        usedAt: serverTimestamp(),
      });
      return code;
    });
  })();
};
await seedRegistration();
await check('registering with a device id', () => register({ deviceId: PHONE_A }), true);

// A build that predates the binding sends no device id. It has to keep
// registering, or the app already on people's phones stops creating accounts;
// that account is bound on its first sign-in instead.
await seedRegistration();
await check('registering from the older build, with no device id', () => register(), true);

await seedRegistration();
await check(
  'registering with a device id that is too short',
  () => register({ deviceId: 'short' }),
  false,
);

// The app no longer computes the end date from the phone's clock: it stores the
// date the code itself carries. That value has to be accepted.
await seedRegistration();
await check(
  "registering with the code's own end date as the plan end",
  () => register({ deviceId: PHONE_A, subscriptionEndsAt: codeEndDate() }),
  true,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. The code is bound to one phone, and only the teacher can free it.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
