// An administrator's delete must not throw away work. The guard reads the
// student record, because rules cannot ask a collection how many submissions a
// student has, so every hand-in counts itself on that record in the same batch.
//
// This file proves the whole chain, not just the guard: a student hands a
// practice quiz in through the shape the app sends, marks it zero, lets the plan
// end, and the delete is refused anyway. It also proves the count can only move
// up by one and only from the student it belongs to, so nobody can clear it to
// unlock a delete.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  increment,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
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
const LECTURE = 'lecture-1';
const QUIZ = 'quiz-practice';
const ATTEMPT = 'attempt-1';

const day = 24 * 60 * 60 * 1000;
const inDays = (days) => Timestamp.fromDate(new Date(Date.now() + days * day));

async function seed() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'إدارة' });
    await setDoc(doc(db, 'users', TEACHER), { role: 'teacher', name: 'مدرس' });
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
      // The plan ended long ago: the dates alone would let this record go.
      subscriptionEndsAt: inDays(-10),
    });
    await setDoc(doc(db, 'lectures', LECTURE), {
      title: 'محاضرة',
      teacherId: TEACHER,
      grade: 3,
      sequence: 1,
      videoUrl: '',
    });
    await setDoc(doc(db, 'students', SID, 'progress', LECTURE), {
      studentId: SID, lectureId: LECTURE, watchedPercent: 0.9,
      lastPositionSeconds: 540, durationSeconds: 600, completed: true,
      updatedAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'quizzes', QUIZ), {
      lectureId: LECTURE,
      teacherId: TEACHER,
      grade: 3,
      title: 'تدريب',
      type: 'quiz',
      timeLimitMinutes: 0,
      randomizeQuestions: false,
      totalScore: 10,
      questions: [
        {
          id: 'q1',
          text: 'سؤال',
          type: 'multipleChoice',
          options: ['أ', 'ب'],
          points: 10,
        },
      ],
      locked: false,
    });
  });
}

const studentDb = () => testEnv.authenticatedContext(STUDENT_UID).firestore();

// The shape the app sends: the submission and the count on the student record in
// one batch.
const handIn = ({ score = 0, bump = 1, count = true } = {}) => {
  const db = studentDb();
  const batch = writeBatch(db);
  batch.set(doc(db, 'submissions', ATTEMPT), {
    quizId: QUIZ,
    lectureId: LECTURE,
    studentId: SID,
    teacherId: TEACHER,
    answers: { q1: 'ب' },
    totalScore: 10,
    score,
    submittedAt: serverTimestamp(),
  });
  if (count) {
    batch.update(doc(db, 'students', SID), {
      submissionCount: increment(bump),
    });
  }
  return batch.commit();
};

const remove = (uid = ADMIN) =>
  deleteDoc(doc(testEnv.authenticatedContext(uid).firestore(), 'students', SID));

const lines = [];
let failed = false;
async function check(name, run, shouldPass) {
  try {
    await run();
    if (shouldPass) lines.push(`OK          ${name}`);
    else {
      failed = true;
      lines.push(`VULNERABLE  ${name} (the rules allowed it)`);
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

// 1. the hole the security agent found: a zero-score submission on an ended plan
await seed();
await check(
  'the app hand-in: the submission and the count in one batch',
  () => handIn({ score: 0 }),
  true,
);
await check(
  'an admin deletes a student whose only work scored zero, on an ended plan',
  () => remove(ADMIN),
  false,
);

// 2. the control: the same student, the same ended plan, no work
await seed();
await check(
  'an admin deletes a student with no work at all, on an ended plan',
  () => remove(ADMIN),
  true,
);

// 3. the count cannot be moved by anybody but the student, or by more than one
await seed();
await check(
  'a hand-in that counts itself twice',
  () => handIn({ bump: 2 }),
  false,
);
await seed();
await check(
  'a student clearing their own count to unlock a delete',
  () => updateDoc(doc(studentDb(), 'students', SID), { submissionCount: 0 }),
  false,
);
await seed();
await check(
  "a teacher writing a count on somebody else's student",
  () =>
    updateDoc(doc(testEnv.authenticatedContext(TEACHER).firestore(), 'students', SID), {
      submissionCount: 1,
    }),
  false,
);

// 4. an older build hands in without counting itself: the answers still land,
// and the record it leaves behind is the one the guard cannot see. The count
// stays honest rather than the hand-in failing.
await seed();
await check(
  'a hand-in from a build that does not count itself',
  () => handIn({ count: false }),
  true,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. A hand-in counts itself, and a student with work is not deleted by an admin.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
