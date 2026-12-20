// Student email + password registration: a one-time code links the student
// to one teacher and cannot link a second student, explicit terms consent
// is required by the rules themselves, the registered address must be the
// authenticated address, a second teacher is added by spending a second
// code on an enrollment, switching is only to an enrolled teacher, and the
// student's data is readable by the admin and their current teacher only,
// while the email and the student's own phone live in
// students/{id}/private/contact, readable by the admin/owner and the
// student alone — the teacher sees the parent number (on the student
// document, for the WhatsApp parent report) and nothing private.
// The teacher's name reaches the student as a snapshot stamped on the code
// at generation and copied onto the enrollment; teachers/{id} itself stays
// unreadable to students, and a snapshot that does not match the code (or
// the teacher, at generation) is refused.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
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

const TEACHER_1 = 'teacher-1';
const TEACHER_2 = 'teacher-2';
const TEACHER_3 = 'teacher-3';
const PACKAGE = 'package-1';
const CODE_1 = 'ABCD2345';
const CODE_2 = 'EFGH3456';
const UID = 'email-student-uid';
const UID_2 = 'second-student-uid';
const SID = 'email-student-id';
const SID_2 = 'second-student-id';
const EMAIL = 'student@example.com';
const DEVICE_ID = '9f3c1a7be04d25c68a1f0b93d7e54c28';
const days = 24 * 60 * 60 * 1000;

async function seed() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const teacherNames = {
      [TEACHER_1]: 'أستاذ أحمد',
      [TEACHER_2]: 'أستاذة سارة',
      [TEACHER_3]: 'أستاذ كريم',
    };
    for (const teacher of [TEACHER_1, TEACHER_2, TEACHER_3]) {
      await setDoc(doc(db, 'teachers', teacher), {
        name: teacherNames[teacher],
        allowedGrades: [3],
        status: 'active',
      });
      await setDoc(doc(db, 'users', teacher), { role: 'teacher' });
    }
    await setDoc(doc(db, 'users', 'admin-1'), { role: 'admin' });
    await setDoc(doc(db, 'packages', PACKAGE), {
      name: 'باقة شهر',
      codeCount: 50,
      durationDays: 30,
      price: 100,
    });
    for (const [code, teacherId] of [
      [CODE_1, TEACHER_1],
      [CODE_2, TEACHER_2],
    ]) {
      await setDoc(doc(db, 'codes', code), {
        code,
        teacherId,
        teacherName: teacherNames[teacherId],
        packageId: PACKAGE,
        allowedGrades: [3],
        isUsed: false,
        expiresAt: Timestamp.fromDate(new Date(Date.now() + 37 * days)),
        activationExpiresAt: Timestamp.fromDate(
          new Date(Date.now() + 7 * days),
        ),
        durationDays: 30,
        createdAt: Timestamp.now(),
      });
    }
  });
}

let failed = false;
async function check(name, run, shouldPass) {
  try {
    await run();
    console.log(`${shouldPass ? 'OK        ' : 'VULNERABLE'} ${name}`);
    if (!shouldPass) failed = true;
  } catch (error) {
    // A read refusal arrives with the rule-evaluation trace as its message
    // and the denial on error.code, so both are checked (same as
    // code_login.test.mjs). The code is the canonical denial signal; any
    // other error still counts as BROKEN below.
    const denied =
      error?.code === 'permission-denied' ||
      /PERMISSION_DENIED|permission-denied|insufficient/i.test(
        String(error?.message ?? error),
      );
    console.log(
      `${!shouldPass && denied ? 'OK        ' : 'BROKEN    '} ${name}` +
        (denied ? ' (refused)' : ` :: ${String(error?.message ?? error).slice(0, 160)}`),
    );
    if (shouldPass || !denied) failed = true;
  }
}

const dbFor = (uid, email = EMAIL, emailVerified = false) =>
  testEnv
    .authenticatedContext(uid, { email, email_verified: emailVerified })
    .firestore();

// The transaction StudentEmailAuthService.register sends.
const register = ({
  uid = UID,
  sid = SID,
  email = EMAIL,
  consent = true,
  studentPhone = '+201012345679',
  privateContact = true,
  leakOnStudentDoc = false,
  loginEmailStamp = false,
} = {}) => {
  const db = dbFor(uid, email);
  return runTransaction(db, async (tx) => {
    tx.set(doc(db, 'students', sid), {
      studentId: sid,
      authUid: uid,
      name: 'أحمد محمد',
      teacherId: TEACHER_1,
      grade: 3,
      parentPhone: '+201012345678',
      parentPhoneCountry: 'EG',
      ...(leakOnStudentDoc
        ? { email, studentPhone, recoveryEmail: email, recoveryEmailVerified: false }
        : {}),
      ...(consent
        ? { termsAcceptedAt: serverTimestamp(), termsVersion: 'v1' }
        : {}),
      subscriptionEndsAt: Timestamp.fromDate(
        new Date(Date.now() + 30 * days),
      ),
      status: 'active',
      deviceId: DEVICE_ID,
      activationCode: CODE_1,
      createdAt: serverTimestamp(),
      totalScore: 0,
    });
    if (privateContact) {
      tx.set(doc(db, 'students', sid, 'private', 'contact'), {
        studentId: sid,
        authUid: uid,
        email,
        ...(studentPhone ? { studentPhone } : {}),
        recoveryEmail: email,
        recoveryEmailVerified: false,
        createdAt: serverTimestamp(),
      });
    }
    tx.set(doc(db, 'users', uid), {
      role: 'student',
      name: 'أحمد محمد',
      studentId: sid,
      createdAt: serverTimestamp(),
    });
    tx.set(doc(db, 'studentEnrollments', `${uid}_${TEACHER_1}`), {
      authUid: uid,
      studentId: sid,
      teacherId: TEACHER_1,
      activationCode: CODE_1,
      teacherName: 'أستاذ أحمد',
      createdAt: serverTimestamp(),
    });
    tx.update(doc(db, 'codes', CODE_1), {
      isUsed: true,
      studentId: sid,
      usedAt: serverTimestamp(),
      ...(loginEmailStamp ? { loginEmail: email } : {}),
    });
  });
};

await seed();
await check(
  'email registration with explicit consent spends the code once',
  () => register(),
  true,
);
await check(
  'the same code cannot link a second student',
  () => register({ uid: UID_2, sid: SID_2, email: 'other@example.com' }),
  false,
);

await seed();
await check(
  'email registration without terms consent is refused',
  () => register({ consent: false }),
  false,
);

await seed();
await check(
  'registering an address that is not the authenticated address is refused',
  () => {
    const db = dbFor(UID, 'someone-else@example.com');
    return runTransaction(db, async (tx) => {
      tx.set(doc(db, 'students', SID), {
        studentId: SID,
        authUid: UID,
        name: 'أحمد محمد',
        teacherId: TEACHER_1,
        grade: 3,
        parentPhone: '+201012345678',
        parentPhoneCountry: 'EG',
        termsAcceptedAt: serverTimestamp(),
        termsVersion: 'v1',
        status: 'active',
        deviceId: DEVICE_ID,
        activationCode: CODE_1,
        createdAt: serverTimestamp(),
        totalScore: 0,
      });
      tx.set(doc(db, 'students', SID, 'private', 'contact'), {
        studentId: SID,
        authUid: UID,
        email: EMAIL,
        studentPhone: '+201012345679',
        recoveryEmail: EMAIL,
        recoveryEmailVerified: false,
        createdAt: serverTimestamp(),
      });
      tx.set(doc(db, 'users', UID), {
        role: 'student',
        name: 'أحمد محمد',
        studentId: SID,
        createdAt: serverTimestamp(),
      });
      tx.update(doc(db, 'codes', CODE_1), {
        isUsed: true,
        studentId: SID,
        usedAt: serverTimestamp(),
      });
    });
  },
  false,
);

await seed();
await check(
  'email registration without the student phone is refused',
  () => register({ studentPhone: null }),
  false,
);

await seed();
await check(
  'email registration without the private contact document is refused',
  () => register({ privateContact: false }),
  false,
);

await seed();
await check(
  'email/studentPhone leaked onto the teacher-readable student doc is refused',
  () => register({ leakOnStudentDoc: true }),
  false,
);

await seed();
await check(
  'stamping the student email on the teacher-readable code is refused',
  () => register({ loginEmailStamp: true }),
  false,
);

// A second teacher: spend a second code on an enrollment, then switch.
await seed();
await register();
const studentDb = dbFor(UID);
await check(
  'an enrollment snapshot that does not match the code is refused',
  () =>
    runTransaction(studentDb, async (tx) => {
      tx.set(doc(studentDb, 'studentEnrollments', `${UID}_${TEACHER_2}`), {
        authUid: UID,
        studentId: SID,
        teacherId: TEACHER_2,
        activationCode: CODE_2,
        teacherName: 'اسم مخترع',
        createdAt: serverTimestamp(),
      });
      tx.update(doc(studentDb, 'codes', CODE_2), {
        isUsed: true,
        studentId: SID,
        usedAt: serverTimestamp(),
      });
    }),
  false,
);
await check(
  'a second code enrolls the student with a second teacher',
  () =>
    runTransaction(studentDb, async (tx) => {
      tx.set(doc(studentDb, 'studentEnrollments', `${UID}_${TEACHER_2}`), {
        authUid: UID,
        studentId: SID,
        teacherId: TEACHER_2,
        activationCode: CODE_2,
        teacherName: 'أستاذة سارة',
        createdAt: serverTimestamp(),
      });
      tx.update(doc(studentDb, 'codes', CODE_2), {
        isUsed: true,
        studentId: SID,
        usedAt: serverTimestamp(),
      });
    }),
  true,
);
await check(
  'switching to an enrolled teacher is allowed',
  () => updateDoc(doc(studentDb, 'students', SID), { teacherId: TEACHER_2 }),
  true,
);
await check(
  'switching to a teacher with no enrollment is refused',
  () => updateDoc(doc(studentDb, 'students', SID), { teacherId: TEACHER_3 }),
  false,
);
await check(
  'the current teacher can read the student profile',
  () => getDoc(doc(dbFor(TEACHER_2, 't2@example.com'), 'students', SID)),
  true,
);
await check(
  'a teacher the student left cannot read the student data',
  () => getDoc(doc(dbFor(TEACHER_1, 't1@example.com'), 'students', SID)),
  false,
);
await check(
  'the student cannot read the teacher document itself',
  () => getDoc(doc(studentDb, 'teachers', TEACHER_2)),
  false,
);
await check(
  'the admin can read the student data',
  () => getDoc(doc(dbFor('admin-1', 'admin@example.com'), 'students', SID)),
  true,
);
// Privacy (owner-approved): teacher sees the parent number only.
await check(
  'the current teacher cannot read the private contact (email/student phone)',
  () =>
    getDoc(
      doc(dbFor(TEACHER_2, 't2@example.com'), 'students', SID, 'private', 'contact'),
    ),
  false,
);
await check(
  'the admin can read the private contact',
  () =>
    getDoc(
      doc(dbFor('admin-1', 'admin@example.com'), 'students', SID, 'private', 'contact'),
    ),
  true,
);
await check(
  'the student can read their own private contact',
  () => getDoc(doc(studentDb, 'students', SID, 'private', 'contact')),
  true,
);
// A real second student profile, so the refusal below is isolation
// between students, not just a missing profile.
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), 'users', UID_2), {
    role: 'student',
    studentId: SID_2,
  });
});
await check(
  'another student cannot read the private contact',
  () =>
    getDoc(
      doc(dbFor(UID_2, 'other@example.com'), 'students', SID, 'private', 'contact'),
    ),
  false,
);
await check(
  'the student document the teacher reads carries parentPhone and no email/studentPhone',
  async () => {
    const snap = await getDoc(
      doc(dbFor(TEACHER_2, 't2@example.com'), 'students', SID),
    );
    const data = snap.data();
    if (data.parentPhone !== '+201012345678') throw new Error('parentPhone missing');
    if ('email' in data || 'studentPhone' in data || 'recoveryEmail' in data) {
      throw new Error('private field leaked onto student document');
    }
  },
  true,
);

// Email verification is only ever Firebase's proof on the token.
await check(
  'unverified token cannot mark the email verified',
  () =>
    updateDoc(
      doc(dbFor(UID, EMAIL, false), 'students', SID, 'private', 'contact'),
      { recoveryEmailVerified: true },
    ),
  false,
);
await check(
  'verified token for the same address marks the email verified',
  () =>
    updateDoc(
      doc(dbFor(UID, EMAIL, true), 'students', SID, 'private', 'contact'),
      { recoveryEmailVerified: true },
    ),
  true,
);
await check(
  'the teacher cannot write the private contact',
  () =>
    updateDoc(
      doc(dbFor(TEACHER_2, 't2@example.com'), 'students', SID, 'private', 'contact'),
      { studentPhone: '+201000000000' },
    ),
  false,
);

// Code generation stamps the teacher's real name, or none at all.
await seed();
const adminDb = dbFor('admin-1', 'admin@example.com');
const generatedCode = (code, teacherName) => ({
  code,
  teacherId: TEACHER_1,
  packageId: PACKAGE,
  allowedGrades: [3],
  ...(teacherName ? { teacherName } : {}),
  isUsed: false,
  expiresAt: Timestamp.fromDate(new Date(Date.now() + 37 * days)),
  activationExpiresAt: Timestamp.fromDate(new Date(Date.now() + 7 * days)),
  durationDays: 30,
  createdAt: serverTimestamp(),
});
await check(
  'generating a code with an invented teacher name is refused',
  () => setDoc(doc(adminDb, 'codes', 'JKLM5678'), generatedCode('JKLM5678', 'اسم مخترع')),
  false,
);
await check(
  'generating a code stamped with the teacher name is allowed',
  () => setDoc(doc(adminDb, 'codes', 'JKLM5678'), generatedCode('JKLM5678', 'أستاذ أحمد')),
  true,
);
await check(
  'generating a code without a teacher name still works (older builds)',
  () => setDoc(doc(adminDb, 'codes', 'NPQR6789'), generatedCode('NPQR6789', null)),
  true,
);

console.log(
  failed
    ? '\nRESULT: FAILED. See the lines above.'
    : '\nRESULT: PASSED. Email registration, consent, privacy and teacher switching hold.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
