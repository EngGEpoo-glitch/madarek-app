// Two holes the security review found: an ended plan could still write progress
// (and collect the lecture's XP) for a lecture it never opened, and a hand-in
// with no answers could still lock a quiz for the whole class.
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
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const STUDENT_UID = 'student-uid';
const SID = 'sid-1';
const NEW_LECTURE = 'lecture-new';
const OPENED_LECTURE = 'lecture-opened';
const HOMEWORK = 'quiz-homework';

const day = 24 * 60 * 60 * 1000;
const past = Timestamp.fromDate(new Date(Date.now() - 5 * day));

async function seed(endedPlan) {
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
      activationCode: 'CODE1234',
      createdAt: Timestamp.now(),
      totalScore: 0,
      ...(endedPlan
        ? { subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() - day)) }
        : {}),
    });
    for (const id of [NEW_LECTURE, OPENED_LECTURE]) {
      await setDoc(doc(db, 'lectures', id), {
        title: 'محاضرة',
        teacherId: TEACHER,
        grade: 3,
        sequence: 1,
        videoUrl: '',
        createdAt: Timestamp.now(),
      });
    }
    await setDoc(doc(db, 'students', SID, 'progress', OPENED_LECTURE), {
      studentId: SID,
      lectureId: OPENED_LECTURE,
      watchedPercent: 0.9,
      lastPositionSeconds: 540,
      durationSeconds: 600,
      completed: true,
      updatedAt: past,
    });
    // A homework is handed in inside a recorded start, so the seed records one
    // five minutes ago and the limit is thirty.
    await setDoc(doc(db, 'students', SID, 'examStarts', HOMEWORK), {
      quizId: HOMEWORK,
      teacherId: TEACHER,
      startedAt: Timestamp.fromDate(new Date(Date.now() - 5 * 60 * 1000)),
    });
    await setDoc(doc(db, 'quizzes', HOMEWORK), {
      lectureId: OPENED_LECTURE,
      teacherId: TEACHER,
      grade: 3,
      title: 'واجب',
      type: 'homework',
      timeLimitMinutes: 30,
      randomizeQuestions: false,
      totalScore: 5,
      questions: [
        { id: 'q1', text: 'س١', type: 'shortAnswer', options: [], points: 5 },
      ],
      createdAt: Timestamp.now(),
    });
  });
}

const student = () => testEnv.authenticatedContext(STUDENT_UID).firestore();

const progress = (lectureId, percent = 0.2) => ({
  studentId: SID,
  lectureId,
  watchedPercent: percent,
  lastPositionSeconds: Math.round(600 * percent),
  durationSeconds: 600,
  completed: percent >= 0.8,
  updatedAt: serverTimestamp(),
});

const handIn = (answers) => {
  const db = student();
  return runTransaction(db, async (tx) => {
    const quizRef = doc(db, 'quizzes', HOMEWORK);
    const snapshot = await tx.get(quizRef);
    const quiz = snapshot.data();
    tx.set(doc(db, 'submissions', `${SID}_${HOMEWORK}`), {
      quizId: HOMEWORK,
      lectureId: quiz.lectureId,
      studentId: SID,
      teacherId: quiz.teacherId,
      answers,
      totalScore: quiz.totalScore,
      submittedAt: serverTimestamp(),
    });
    tx.update(quizRef, { locked: true });
  });
};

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

await seed(true);
await check(
  'ended plan: progress on a lecture never opened',
  () =>
    setDoc(
      doc(student(), 'students', SID, 'progress', NEW_LECTURE),
      progress(NEW_LECTURE),
    ),
  false,
);
await check(
  'ended plan: progress on a lecture already opened',
  () =>
    setDoc(
      doc(student(), 'students', SID, 'progress', OPENED_LECTURE),
      progress(OPENED_LECTURE, 0.95),
    ),
  true,
);

await seed(false);
await check(
  'an active plan: progress on a lecture never opened',
  () =>
    setDoc(
      doc(student(), 'students', SID, 'progress', NEW_LECTURE),
      progress(NEW_LECTURE),
    ),
  true,
);

await seed(false);
await check('handing in with no answers', () => handIn({}), false);
await check('handing in with one answer', () => handIn({ q1: 'إجابة' }), true);

await seed(false);
try {
  await handIn({});
} catch (_) {
  // refused, as it should be
}
const quizAfter = await testEnv.withSecurityRulesDisabled(async (ctx) =>
  (await ctx.firestore().doc(`quizzes/${HOMEWORK}`).get()).data(),
);
if (quizAfter?.locked === true) {
  failed = true;
  lines.push('WRONG       the refused hand-in locked the quiz anyway');
} else {
  lines.push('OK          a refused hand-in leaves the quiz open');
}

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. The plan bounds progress, and an empty hand-in is refused.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
