// Admin «المدرسين» expansion boundary: the export and the monthly renewal
// are only as admin-only as the reads/writes under them. These cases pin
// that boundary with invented data only — no real student is ever read by
// a test. No rules change ships with the feature; this file proves the
// existing rules already refuse non-admins, so a future rules edit that
// widens student reads fails here first.
//
// The admin list checks assert that BOTH seeded documents (one per teacher)
// are in the result, not that the collection holds exactly two documents.
// Every rules test file shares one emulator database in sequence, so an
// exact collection size is a property of the harness, not of the rules:
// a leftover document from another file would fail this test without any
// rule being wrong, and a missing seeded document is the failure that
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

const ADMIN = 'admin-uid';
const TEACHER_A = 'teacher-a-uid';
const TEACHER_B = 'teacher-b-uid';
const STUDENT_UID = 'student-uid';
const SID_A = 'sid-a';
const SID_B = 'sid-b';
const PACKAGE = 'pkg-30';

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
      [SID_B, TEACHER_B, 'other-student-uid'],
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

const admin = () => testEnv.authenticatedContext(ADMIN).firestore();
const teacherA = () => testEnv.authenticatedContext(TEACHER_A).firestore();
const student = () => testEnv.authenticatedContext(STUDENT_UID).firestore();
const anon = () => testEnv.unauthenticatedContext().firestore();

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

// The export reads: admin sees every teacher's students; nobody else can
// assemble the platform table (or another teacher's slice of it).
await check('admin lists all students for export', async () => {
  const snap = await getDocs(collection(admin(), 'students'));
  expectSeeded(snap, [SID_A, SID_B], 'students');
}, true);
await check('admin lists all teachers', async () => {
  const snap = await getDocs(collection(admin(), 'teachers'));
  expectSeeded(snap, [TEACHER_A, TEACHER_B], 'teachers');
}, true);
await check('teacher cannot list all students', () =>
  getDocs(collection(teacherA(), 'students')), false);
await check("teacher cannot read another teacher's students", () =>
  getDocs(query(collection(teacherA(), 'students'), where('teacherId', '==', TEACHER_B))), false);
await check("teacher cannot get another teacher's student", () =>
  getDoc(doc(teacherA(), 'students', SID_B)), false);
await check('teacher cannot read packages (export/code data)', () =>
  getDocs(collection(teacherA(), 'packages')), false);
await check('student cannot read another student', () =>
  getDoc(doc(student(), 'students', SID_B)), false);
await check('student cannot list students', () =>
  getDocs(collection(student(), 'students')), false);
await check('signed-out cannot read students', () =>
  getDoc(doc(anon(), 'students', SID_A)), false);
await check('signed-out cannot list teachers', () =>
  getDocs(collection(anon(), 'teachers')), false);

// The renewal writes: only the admin moves an end date without a code.
await check('admin renews a student by moving only the end date', () =>
  updateDoc(doc(admin(), 'students', SID_A), { subscriptionEndsAt: inDays(40) }), true);
await check('teacher cannot renew even their own student', () =>
  updateDoc(doc(teacherA(), 'students', SID_A), { subscriptionEndsAt: inDays(40) }), false);
await check('student cannot renew without a code', () =>
  updateDoc(doc(student(), 'students', SID_A), { subscriptionEndsAt: inDays(40) }), false);
await check('signed-out cannot renew', () =>
  updateDoc(doc(anon(), 'students', SID_A), { subscriptionEndsAt: inDays(40) }), false);

// The new code: admin creates it stamped with teacher + package; the
// remembered default package lives on the teacher doc, admin-written.
await check('admin adds a code inside the teacher package', () =>
  setDoc(doc(admin(), 'codes', 'TEACHER2'), {
    code: 'TEACHER2',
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
  setDoc(doc(teacherA(), 'codes', 'TEACHER3'), {
    code: 'TEACHER3',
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
  updateDoc(doc(admin(), 'teachers', TEACHER_A), { defaultPackageId: PACKAGE }), true);
await check('teacher cannot set their own default package', () =>
  updateDoc(doc(teacherA(), 'teachers', TEACHER_A), { defaultPackageId: PACKAGE }), false);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the lines above.'
    : '\nRESULT: PASSED. Export, renewal and code-in-package stay admin-only.',
);
await testEnv.cleanup();
if (failed) process.exit(1);
