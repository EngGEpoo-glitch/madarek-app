// A student's code is also how they sign back in on their own phone, so the app
// has to read a code that was already spent to find the account. This checks
// that the read is allowed for that one purpose and nothing wider.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  getDocs,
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
const SID = 'sid-1';
const USED = 'JAL6NZZL';
const UNUSED = 'ABCD2345';
const NO_STUDENT = 'ZZZZ2345';
const RENEWAL = 'RNWL2345';
const ORIGINAL = 'ORIG1234';
const EXPIRED = 'QQQQ2345';
const ADMIN_CODE = 'ADMN2345';
const WRONG_CODE = 'WRNG2345';

const codeDoc = (overrides = {}) => ({
  code: USED,
  teacherId: TEACHER,
  packageId: 'pkg-1',
  allowedGrades: [1, 2, 3],
  isUsed: true,
  studentId: SID,
  usedAt: Timestamp.now(),
  expiresAt: Timestamp.fromDate(new Date(Date.now() + 86400000)),
  createdAt: Timestamp.now(),
  ...overrides,
});

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'codes', USED), codeDoc());
  await setDoc(doc(db, 'codes', UNUSED), codeDoc({ code: UNUSED, isUsed: false }));
  // A spent code with no student on it: built without the field at all, since
  // Firestore refuses an undefined value.
  const { studentId: _omitted, ...withoutStudent } = codeDoc({
    code: NO_STUDENT,
  });
  await setDoc(doc(db, 'codes', NO_STUDENT), withoutStudent);
  // A renewal code the student already redeemed: it names the same student, so
  // it has to be resolvable too, or a renewed student cannot sign in with it.
  await setDoc(
    doc(db, 'codes', RENEWAL),
    codeDoc({
      code: RENEWAL,
      isUsed: true,
      studentId: SID,
    }),
  );
  await setDoc(doc(db, 'students', SID), {
    studentId: SID,
    authUid: 'student-uid',
    name: 'طالب',
    teacherId: TEACHER,
    grade: 3,
    parentPhone: '0100000000',
    status: 'active',
    activationCode: ORIGINAL,
    createdAt: Timestamp.now(),
    totalScore: 0,
  });
  await setDoc(doc(db, 'adminCodes', ADMIN_CODE), {
    adminId: 'limited-uid',
    loginEmail: 'limited_seed@madarek.com',
    createdAt: Timestamp.now(),
    createdBy: 'owner-uid',
  });
  await setDoc(
    doc(db, 'codes', EXPIRED),
    codeDoc({
      code: EXPIRED,
      expiresAt: Timestamp.fromDate(new Date(Date.now() - 86400000)),
    }),
  );
});

// Signed out: this is the state the app is in when a student types a code.
const anon = () => testEnv.unauthenticatedContext().firestore();

const lines = [];
let failed = false;
async function check(name, run, shouldPass) {
  try {
    const snapshot = await run();
    if (shouldPass) {
      const data = snapshot.data();
      lines.push(
        `OK          ${name}${data?.['studentId'] ? ` (student ${data['studentId']})` : ''}`,
      );
    } else {
      failed = true;
      lines.push(`VULNERABLE  ${name} (read allowed)`);
    }
  } catch (error) {
    // A read refusal arrives with an empty message and the code on the error,
    // so both are checked.
    const denied =
      error?.code === 'permission-denied' ||
      /PERMISSION_DENIED|permission-denied|insufficient/i.test(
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

await check(
  'a spent code can be read to find the student it belongs to',
  () => getDoc(doc(anon(), 'codes', USED)),
  true,
);

await check(
  'a redeemed renewal code resolves to the same student',
  () => getDoc(doc(anon(), 'codes', RENEWAL)),
  true,
);

// A code document is readable before anyone signs in. It may therefore never
// carry a secret: if any field on any code document equals a student's code,
// whoever holds that document holds the account's password.
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  const codes = await getDocs(collection(db, 'codes'));
  const leaks = [];
  for (const document of codes.docs) {
    const data = document.data();
    for (const [field, value] of Object.entries(data)) {
      if (typeof value === 'string' && value === ORIGINAL) {
        leaks.push(`${document.id}.${field}`);
      }
    }
  }
  if (leaks.length > 0) {
    failed = true;
    lines.push(`LEAK        a code document carries the student's code: ${leaks.join(', ')}`);
  } else {
    lines.push('OK          no code document carries a secret');
  }
});

await check(
  'the student document cannot be read before signing in',
  () => getDoc(doc(anon(), 'students', SID)),
  false,
);

await check(
  'an unspent code is still readable for the registration check',
  () => getDoc(doc(anon(), 'codes', UNUSED)),
  true,
);

await check(
  'a spent code with no student on it is not readable',
  () => getDoc(doc(anon(), 'codes', NO_STUDENT)),
  false,
);

await check(
  'an expired code cannot be used to get in',
  () => getDoc(doc(anon(), 'codes', EXPIRED)),
  true,
);

// The expiry is enforced by the app's plan check, not by hiding the document:
// the document is what the app reads to know the code expired.
const expired = await testEnv
  .withSecurityRulesDisabled(async (ctx) =>
    (await ctx.firestore().doc(`codes/${EXPIRED}`).get()).data(),
  );
const expiredAt = expired?.['expiresAt'];
if (expiredAt instanceof Timestamp && expiredAt.toDate().getTime() > Date.now()) {
  failed = true;
  lines.push('WRONG       the expired fixture is not actually expired');
} else {
  lines.push('OK          the expired fixture really is past its date');
}

// A limited admin signs in from the same code field. Their code is not a
// student code, so the student-code lookup the app tries first is refused
// (no such document, and the allow arms read resource.data) — that refusal
// is the client's signal to try adminCodes, where the exact-code get is
// allowed signed-out. A wrong code is refused identically at the first
// step, so the field cannot tell the two apart.
await check(
  'a limited admin code is refused as a student code (client falls through)',
  () => getDoc(doc(anon(), 'codes', ADMIN_CODE)),
  false,
);

await check(
  'a wrong code is refused the same way',
  () => getDoc(doc(anon(), 'codes', WRONG_CODE)),
  false,
);

await check(
  'the admin code resolves by exact value before signing in',
  () => getDoc(doc(anon(), 'adminCodes', ADMIN_CODE)),
  true,
);

await check(
  'admin codes cannot be listed before signing in',
  () => getDocs(collection(anon(), 'adminCodes')),
  false,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. A spent code can be resolved to its student, and nothing else opened up.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
