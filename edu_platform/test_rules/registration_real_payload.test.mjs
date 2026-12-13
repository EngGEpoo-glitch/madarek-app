// Replays the registration the app actually sends, with the values that are in
// the live project for code JAL6NZZL: grades 1..12, a thirty-day package, a
// phone clock three hours ahead, and a device id of the shape the app
// generates. If this passes, the rules accept that registration and a refusal
// on a real phone is not coming from these values.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  doc,
  setDoc,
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

const TEACHER = 'b36VSBw027fpiU6YhiCUC1rXL0E3';
const PACKAGE = 'VbTajYLwlaTiEyLpbrUa';
const CODE = 'JAL6NZZL';
const STUDENT_UID = 'fresh-student-uid';
const SID = 'new-student-id';

// The app's device id: 32 lowercase hex characters, from Random.secure().
const DEVICE_ID = '9f3c1a7be04d25c68a1f0b93d7e54c28';

const minutes = 60 * 1000;
const hours = 60 * minutes;
const days = 24 * hours;

async function seed() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'teachers', TEACHER), {
      name: 'مدرس',
      allowedGrades: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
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
      allowedGrades: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
      isUsed: false,
      // 12 January 2027, the value that is live.
      expiresAt: Timestamp.fromDate(new Date('2027-01-12T00:00:00Z')),
      createdAt: Timestamp.now(),
    });
  });
}

await seed();

// The phone is three hours ahead, which is the skew that was reported.
const phoneNow = Date.now() + 3 * hours;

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
        `BROKEN      ${name} :: ${String(error?.message ?? error).slice(0, 200)}`,
      );
    }
  }
}

const register = ({
  subscriptionEndsAt,
  grade = 12,
  parentPhone = '01001234567',
  recoveryEmail = 'parent@example.com',
  deviceId = DEVICE_ID,
} = {}) => {
  const db = testEnv.authenticatedContext(STUDENT_UID).firestore();
  return runTransaction(db, async (tx) => {
    const codeRef = doc(db, 'codes', CODE);
    const code = (await tx.get(codeRef)).data();
    tx.set(doc(db, 'students', SID), {
      studentId: SID,
      authUid: STUDENT_UID,
      name: 'أحمد محمد',
      teacherId: code.teacherId,
      grade,
      parentPhone,
      recoveryEmail,
      subscriptionEndsAt,
      status: 'active',
      deviceId,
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
    tx.update(codeRef, {
      isUsed: true,
      studentId: SID,
      usedAt: serverTimestamp(),
    });
  });
};

// What the build on the phone sends today: the plan end computed on the phone.
await check(
  'the live values, with the plan end taken from the phone clock (+3h)',
  () =>
    register({
      subscriptionEndsAt: Timestamp.fromDate(new Date(phoneNow + 30 * days)),
    }),
  true,
);

// What this commit sends: the end date the code itself carries.
await seed();
await check(
  "the live values, with the plan end taken from the code's own date",
  () =>
    register({
      subscriptionEndsAt: Timestamp.fromDate(new Date('2027-01-12T00:00:00Z')),
    }),
  true,
);

// A phone that is more than a day ahead is outside the rules' slack.
await seed();
await check(
  'a plan end two days past what the package allows',
  () =>
    register({
      subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() + 32 * days)),
    }),
  false,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. The live values register, and only a plan end past the package is refused.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
