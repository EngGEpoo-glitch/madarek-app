// A teacher removes a student from their list by archiving, never by deleting:
// a term's work cannot disappear because someone tapped the wrong thing. An
// administrator keeps the delete, but not for a student who has work behind
// them.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  deleteDoc,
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
const ADMIN = 'admin-uid';
const STUDENT_UID = 'student-uid';
const SID = 'sid-1';
const day = 24 * 60 * 60 * 1000;

const baseStudent = {
  studentId: SID,
  authUid: STUDENT_UID,
  name: 'طالب',
  teacherId: TEACHER,
  grade: 3,
  parentPhone: '0100000000',
  status: 'active',
  activationCode: 'CODE1234',
  createdAt: Timestamp.now(),
  totalScore: 0,
};

async function seed(student = {}) {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'إدارة' });
    for (const uid of [TEACHER, OTHER_TEACHER]) {
      await setDoc(doc(db, 'users', uid), { role: 'teacher', name: 'مدرس' });
    }
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب',
      studentId: SID,
    });
    await setDoc(doc(db, 'students', SID), { ...baseStudent, ...student });
  });
}

const as = (uid) => testEnv.authenticatedContext(uid).firestore();
const remove = (uid = TEACHER) => deleteDoc(doc(as(uid), 'students', SID));
const archive = (uid = TEACHER, extra = {}, status = 'archived') =>
  updateDoc(doc(as(uid), 'students', SID), {
    status,
    archivedAt: serverTimestamp(),
    archivedBy: uid,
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

// 1. the teacher's delete
await seed();
await check('a teacher deletes their own student', () => remove(TEACHER), false);

// 2. the teacher's archive, in both directions
await seed();
await check('a teacher archives their student', () => archive(TEACHER), true);

await seed({ status: 'archived' });
await check(
  'a teacher restores an archived student',
  () => archive(TEACHER, {}, 'active'),
  true,
);

await seed();
await check(
  "a teacher archives another teacher's student",
  () => archive(OTHER_TEACHER),
  false,
);

// Restoring is the owner's alone, exactly like archiving: a second teacher
// cannot bring another teacher's archived student back.
await seed({ status: 'archived' });
await check(
  "a teacher restores another teacher's archived student",
  () => archive(OTHER_TEACHER, {}, 'active'),
  false,
);

// A restore moves only the archive fields: the plan and the code stay put.
await seed({ status: 'archived' });
await check(
  'restoring also extends the subscription',
  () =>
    archive(
      TEACHER,
      {
        subscriptionEndsAt: Timestamp.fromDate(
          new Date(Date.now() + 30 * day),
        ),
      },
      'active',
    ),
  false,
);

await seed({ status: 'archived' });
await check(
  'restoring also rewrites the activation code',
  () => archive(TEACHER, { activationCode: 'NEWCODE1' }, 'active'),
  false,
);

// The move is a real transition, not a stamp on a student already there.
await seed();
await check(
  'a teacher "restores" a student who is already active',
  () => archive(TEACHER, {}, 'active'),
  false,
);

await seed();
await check(
  'archiving also rewrites the name',
  () => archive(TEACHER, { name: 'اسم تاني' }),
  false,
);

// 3. the administrator's delete, with work behind the student
await seed({ subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() + 10 * day)) });
await check('an admin deletes a student whose plan is still running', () => remove(ADMIN), false);

await seed({ totalScore: 42 });
await check('an admin deletes a student who has a score', () => remove(ADMIN), false);

await seed();
await check('an admin deletes a student with nothing behind them', () => remove(ADMIN), true);

await seed({ subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() - 10 * day)) });
await check(
  'an admin deletes a student whose plan ended long ago',
  () => remove(ADMIN),
  true,
);

// 4. the student's own account deletion keeps its path
await seed({ totalScore: 42 });
await check(
  'a student deletes their own record from the account screen',
  () => remove(STUDENT_UID),
  true,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. A teacher archives and never deletes, and a student with work is not deleted by an admin.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
