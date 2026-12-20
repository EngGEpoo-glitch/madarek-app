// Admin «المدرسين» expansion boundary: the export and the monthly renewal
// are only as admin-only as the reads/writes under them. These cases pin
// that boundary with invented data only — no real student is ever read by
// a test. No rules change ships with the feature; this file proves the
// existing rules already refuse non-admins, so a future rules edit that
// widens student reads fails here first.
//
// Every rules test file shares one emulator database in sequence
// (run-all-tests.sh, one emulators:exec session), so this file is isolated
// from the other files three ways: it clears the database before seeding,
// every seeded id carries an "-export-" marker no other file uses, and the
// admin list checks assert that BOTH seeded documents (one per teacher)
// are in the result instead of asserting an exact collection size. An
// exact size is a property of the harness, not of the rules: a leftover
// document from another file would fail an exact count without any rule
// being wrong, while a missing seeded document is the failure that
// actually means the admin export read broke.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const ADMIN = 'admin-export-uid';
const TEACHER_A = 'teacher-export-a-uid';
const TEACHER_B = 'teacher-export-b-uid';
const STUDENT_UID = 'student-export-uid';
const OTHER_STUDENT_UID = 'other-student-export-uid';
const SID_A = 'sid-export-a';
const SID_B = 'sid-export-b';
const PACKAGE = 'pkg-export-30';
// Code ids must match the generated-code alphabet in the rules
// (^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$); these do, and no other
// test file mints them.
const ADMIN_CODE = 'EXPRT222';
const TEACHER_CODE = 'EXPRT333';

const day = 24 * 60 * 60 * 1000;
const inDays = (days) => Timestamp.fromDate(new Date(Date.now() + days * day));

async function seed() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', ADMIN), { role: 'admin' });
    await setDoc(doc(db, 'users', TEACHER_A), { role: 'teacher', name: 'مدرس أ' });
    await setDoc(doc(db, 'users', TEACHER_B), { role: 'teacher', name: 'مدرس ب' });
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب وهمي',
      studentId: SID_A,
    });
    await setDoc(doc(db, 'teachers', TEACHER_A), {
      name: 'مدرس أ',
      email: 'a@example.com',
      phone: '01000000001',
      allowedGrades: [3],
      status: 'active',
      studentCount: 1,
    });
    await setDoc(doc(db, 'teachers', TEACHER_B), {
      name: 'مدرس ب',
      email: 'b@example.com',
      phone: '01000000002',
      allowedGrades: [2],
      status: 'active',
      studentCount: 1,
    });
    for (const [sid, teacherId, authUid] of [
      [SID_A, TEACHER_A, STUDENT_UID],
      [SID_B, TEACHER_B, OTHER_STUDENT_UID],
    ]) {
      await setDoc(doc(db, 'students', sid), {
        studentId: sid,
        authUid,
        name: 'طالب وهمي',
        teacherId,
        grade: 3,
        parentPhone: '01000000000',
        status: 'active',
        activationCode: 'ORIGINAL',
        createdAt: Timestamp.now(),
        totalScore: 0,
        subscriptionEndsAt: inDays(10),
      });
    }
    await setDoc(doc(db, 'packages', PACKAGE), {
      name: 'باقة شهر',
      codeCount: 100,
      durationDays: 30,
      price: 500,
    });
  });
}

// One context per identity for the whole file, like the other rules
// files: a fresh app per check only multiplies cleanup surface.
let adminDb;
let teacherDb;
let studentDb;
let anonDb;
function openContexts() {
  adminDb = testEnv.authenticatedContext(ADMIN).firestore();
  teacherDb = testEnv.authenticatedContext(TEACHER_A).firestore();
  studentDb = testEnv.authenticatedContext(STUDENT_UID).firestore();
  anonDb = testEnv.unauthenticatedContext().firestore();
}

let failed = false;
async function check(name, run, shouldPass) {
  try {
    await run();
    if (shouldPass) console.log(`OK          ${name}`);
    else {
      failed = true;
      console.log(`VULNERABLE  ${name} (allowed)`);
    }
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
    if (!shouldPass && denied) console.log(`OK          ${name} (refused)`);
    else {
      failed = true;
      console.log(
        `BROKEN      ${name} :: ${String(error?.message ?? error).slice(0, 160)}`,
      );
    }
  }
}

// Both seeded ids must be visible to the admin list; the total size is
// reported in the failure message only, never asserted (see header).
function expectSeeded(snap, ids, what) {
  const seen = new Set(snap.docs.map((d) => d.id));
  const missing = ids.filter((id) => !seen.has(id));
  if (missing.length > 0) {
    throw new Error(
      `admin ${what} list is missing seeded ${missing.join(', ')} ` +
        `(saw ${snap.size} document(s): ${[...seen].join(', ') || 'none'})`,
    );
  }
}

await seed();
openContexts();

// The export reads: admin sees every teacher's students; nobody else can
// assemble the platform table (or another teacher's slice of it).
await check('admin lists all students for export', async () => {
  const snap = await getDocs(collection(adminDb, 'students'));
  expectSeeded(snap, [SID_A, SID_B], 'students');
}, true);
await check('admin lists all teachers', async () => {
  const snap = await getDocs(collection(adminDb, 'teachers'));
  expectSeeded(snap, [TEACHER_A, TEACHER_B], 'teachers');
}, true);
await check('teacher cannot list all students', () =>
  getDocs(collection(teacherDb, 'students')), false);
await check("teacher cannot read another teacher's students", () =>
  getDocs(query(collection(teacherDb, 'students'), where('teacherId', '==', TEACHER_B))), false);
await check("teacher cannot get another teacher's student", () =>
  getDoc(doc(teacherDb, 'students', SID_B)), false);
await check('teacher cannot read packages (export/code data)', () =>
  getDocs(collection(teacherDb, 'packages')), false);
await check('student cannot read another student', () =>
  getDoc(doc(studentDb, 'students', SID_B)), false);
await check('student cannot list students', () =>
  getDocs(collection(studentDb, 'students')), false);
await check('signed-out cannot read students', () =>
  getDoc(doc(anonDb, 'students', SID_A)), false);
await check('signed-out cannot list teachers', () =>
  getDocs(collection(anonDb, 'teachers')), false);

// The renewal writes: only the admin moves an end date without a code.
await check('admin renews a student by moving only the end date', () =>
  updateDoc(doc(adminDb, 'students', SID_A), { subscriptionEndsAt: inDays(40) }), true);
await check('teacher cannot renew even their own student', () =>
  updateDoc(doc(teacherDb, 'students', SID_A), { subscriptionEndsAt: inDays(40) }), false);
await check('student cannot renew without a code', () =>
  updateDoc(doc(studentDb, 'students', SID_A), { subscriptionEndsAt: inDays(40) }), false);
await check('signed-out cannot renew', () =>
  updateDoc(doc(anonDb, 'students', SID_A), { subscriptionEndsAt: inDays(40) }), false);

// The new code: admin creates it stamped with teacher + package; the
// remembered default package lives on the teacher doc, admin-written.
await check('admin adds a code inside the teacher package', () =>
  setDoc(doc(adminDb, 'codes', ADMIN_CODE), {
    code: ADMIN_CODE,
    teacherId: TEACHER_A,
    packageId: PACKAGE,
    allowedGrades: [3],
    isUsed: false,
    expiresAt: inDays(37),
    activationExpiresAt: inDays(7),
    durationDays: 30,
    createdAt: serverTimestamp(),
  }), true);
await check('teacher cannot create a code', () =>
  setDoc(doc(teacherDb, 'codes', TEACHER_CODE), {
    code: TEACHER_CODE,
    teacherId: TEACHER_A,
    packageId: PACKAGE,
    allowedGrades: [3],
    isUsed: false,
    expiresAt: inDays(37),
    activationExpiresAt: inDays(7),
    durationDays: 30,
    createdAt: serverTimestamp(),
  }), false);
await check('admin remembers the teacher default package', () =>
  updateDoc(doc(adminDb, 'teachers', TEACHER_A), { defaultPackageId: PACKAGE }), true);
await check('teacher cannot set their own default package', () =>
  updateDoc(doc(teacherDb, 'teachers', TEACHER_A), { defaultPackageId: PACKAGE }), false);

console.log(
  failed
    ? '\nRESULT: FAILED. See the lines above.'
    : '\nRESULT: PASSED. Export, renewal and code-in-package stay admin-only.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
