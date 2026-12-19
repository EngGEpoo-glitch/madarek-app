// Yousef's 2026-12-18 rules: a realistic parent phone (Egypt eleven digits,
// ten refused, country stored), a code that must be activated within seven
// days, and a student email that only counts as verified when Firebase's
// token says so.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  doc,
  setDoc,
  updateDoc,
  serverTimestamp,
  Timestamp,
  runTransaction,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: {
    rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8'),
  },
});

const TEACHER = 'teacher-uid';
const PACKAGE = 'package-1';
const CODE = 'ABCD2345';
const STUDENT_UID = 'fresh-student-uid';
const SID = 'new-student-id';
const DEVICE_ID = '9f3c1a7be04d25c68a1f0b93d7e54c28';
const days = 24 * 60 * 60 * 1000;

async function seed({ activationDaysFromNow = 7 } = {}) {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'teachers', TEACHER), {
      name: 'مدرس',
      allowedGrades: [3],
      status: 'active',
    });
    await setDoc(doc(db, 'packages', PACKAGE), {
      name: 'باقة شهر',
      codeCount: 50,
      durationDays: 30,
      price: 100,
    });
    await setDoc(doc(db, 'codes', CODE), {
      code: CODE,
      teacherId: TEACHER,
      packageId: PACKAGE,
      allowedGrades: [3],
      isUsed: false,
      expiresAt: Timestamp.fromDate(new Date(Date.now() + 37 * days)),
      activationExpiresAt: Timestamp.fromDate(
        new Date(Date.now() + activationDaysFromNow * days),
      ),
      durationDays: 30,
      createdAt: Timestamp.now(),
    });
  });
}

let failed = false;
async function check(name, run, shouldPass) {
  try {
    await run();
    console.log(`${shouldPass ? 'OK        ' : 'VULNERABLE'} ${name}`);
    if (!shouldPass) failed = true;
  } catch (error) {
    const denied = /PERMISSION_DENIED|permission-denied|insufficient/i.test(
      String(error?.message ?? error),
    );
    console.log(
      `${!shouldPass && denied ? 'OK        ' : 'BROKEN    '} ${name}` +
        (denied ? ' (refused)' : ` :: ${String(error?.message ?? error).slice(0, 160)}`),
    );
    if (shouldPass || !denied) failed = true;
  }
}

const register = ({
  parentPhone = '+201012345678',
  parentPhoneCountry = 'EG',
  recoveryEmailVerified = false,
  loginEmail = null,
} = {}) => {
  const db = testEnv.authenticatedContext(STUDENT_UID).firestore();
  return runTransaction(db, async (tx) => {
    tx.set(doc(db, 'students', SID), {
      studentId: SID,
      authUid: STUDENT_UID,
      name: 'أحمد محمد',
      teacherId: TEACHER,
      grade: 3,
      parentPhone,
      parentPhoneCountry,
      recoveryEmail: 'student@example.com',
      recoveryEmailVerified,
      subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() + 30 * days)),
      status: 'active',
      deviceId: DEVICE_ID,
      activationCode: CODE,
      createdAt: serverTimestamp(),
      totalScore: 0,
    });
    tx.set(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'أحمد محمد',
      studentId: SID,
      createdAt: serverTimestamp(),
    });
    tx.update(doc(db, 'codes', CODE), {
      isUsed: true,
      studentId: SID,
      usedAt: serverTimestamp(),
      // Only when a test is deliberately trying to smuggle it in.
      ...(loginEmail == null ? {} : { loginEmail }),
    });
  });
};

await seed();
await check('eleven-digit Egyptian parent phone with country', () => register(), true);

await seed();
await check(
  'ten-digit Egyptian parent phone is refused',
  () => register({ parentPhone: '+20101234567' }),
  false,
);

await seed();
await check(
  'bare ten-digit Egyptian number from an old build is refused',
  () => register({ parentPhone: '0101234567' }),
  false,
);

await seed();
await check(
  'registering already email-verified is refused',
  () => register({ recoveryEmailVerified: true }),
  false,
);

// The code document is readable by whoever holds the code, so the student's
// address must never land on it - not even their own.
await seed();
await check(
  'a registration that writes the student email on the code document is refused',
  () => register({ loginEmail: 'student@example.com' }),
  false,
);

await seed();
await check(
  'a registration that writes someone else email on the code document is refused',
  () => register({ loginEmail: 'someone-else@example.com' }),
  false,
);

await seed({ activationDaysFromNow: -1 });
await check('code past its seven-day activation window is refused', () => register(), false);

// Marking the email verified: only with Firebase's proof on the token.
await seed();
await register();
const unverifiedDb = testEnv
  .authenticatedContext(STUDENT_UID, {
    email: 'student@example.com',
    email_verified: false,
  })
  .firestore();
await check(
  'student cannot mark own email verified without the token proof',
  () =>
    updateDoc(doc(unverifiedDb, 'students', SID), {
      recoveryEmailVerified: true,
    }),
  false,
);
const verifiedDb = testEnv
  .authenticatedContext(STUDENT_UID, {
    email: 'student@example.com',
    email_verified: true,
  })
  .firestore();
await check(
  'verified token for the same address marks the email verified',
  () =>
    updateDoc(doc(verifiedDb, 'students', SID), {
      recoveryEmailVerified: true,
    }),
  true,
);

if (failed) process.exit(1);
