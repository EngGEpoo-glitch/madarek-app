// Proves that an exam or a homework can be handed in once, inside its own time
// limit, and that a practice quiz is unaffected. Run it against firestore.rules
// on the emulator:
//   - before the enforcing half: the attack lines print VULNERABLE, exit 1
//   - after it: every line prints OK, exit 0
// It talks only to the local emulator. It never touches the real project.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  setDoc,
  writeBatch,
  serverTimestamp,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const ADMIN = 'admin-uid';
const EXAM = 'quiz-exam';
const PRACTICE = 'quiz-practice';
const startedHalfAnHourAgo = Timestamp.fromDate(new Date(Date.now() - 30 * 60 * 1000));

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', TEACHER), { role: 'teacher', name: 'مدرس' });
  await setDoc(doc(db, 'teachers', TEACHER), {
    name: 'مدرس',
    allowedGrades: [3],
    status: 'active',
  });
  await setDoc(doc(db, 'lectures', 'lecture-1'), {
    title: 'محاضرة',
    teacherId: TEACHER,
    grade: 3,
    sequence: 1,
    videoUrl: '',
  });
  const quiz = (type) => ({
    lectureId: 'lecture-1',
    teacherId: TEACHER,
    grade: 3,
    title: 'اختبار',
    type,
    timeLimitMinutes: 10,
    randomizeQuestions: false,
    totalScore: 10,
    questions: [{ id: 'q1', text: 'سؤال', type: 'multipleChoice', options: ['أ', 'ب'], points: 10 }],
  });
  await setDoc(doc(db, 'quizzes', EXAM), quiz('exam'));
  await setDoc(doc(db, 'quizzes', PRACTICE), quiz('quiz'));
  for (const [uid, sid] of [
    ['uid-1', 'sid-1'],
    ['uid-2', 'sid-2'],
    ['uid-3', 'sid-3'],
    ['uid-4', 'sid-4'],
    ['uid-5', 'sid-5'],
    ['uid-6', 'sid-6'],
  ]) {
    await setDoc(doc(db, 'users', uid), { role: 'student', studentId: sid, name: 'طالب' });
    await setDoc(doc(db, 'students', sid), {
      studentId: sid,
      authUid: uid,
      name: 'طالب',
      teacherId: TEACHER,
      grade: 3,
      parentPhone: '0100000000',
      status: 'active',
      activationCode: 'CODE1234',
      totalScore: 0,
    });
    await setDoc(doc(db, 'students', sid, 'progress', 'lecture-1'), {
      studentId: sid, lectureId: 'lecture-1', watchedPercent: 0.9,
      lastPositionSeconds: 540, durationSeconds: 600, completed: true,
      updatedAt: serverTimestamp(),
    });
  }
  await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'أدمن' });
  // sid-4 has a start inside its window, sid-5 one that closed, and sid-6 a
  // closed start that already has a hand-in against it.
  for (const sid of ['sid-4', 'sid-5', 'sid-6']) {
    await setDoc(doc(db, 'students', sid, 'examStarts', EXAM), {
      quizId: EXAM,
      teacherId: TEACHER,
      startedAt: sid === 'sid-4' ? Timestamp.now() : startedHalfAnHourAgo,
    });
  }
  await setDoc(doc(db, 'submissions', `sid-6_${EXAM}`), {
    quizId: EXAM,
    lectureId: 'lecture-1',
    studentId: 'sid-6',
    teacherId: TEACHER,
    answers: { q1: 'أ' },
    totalScore: 10,
    submittedAt: Timestamp.now(),
  });
  // The second student opened the exam half an hour ago, so its ten-minute
  // limit is over. Only the server may write a past start, so this is written
  // with the rules off.
  await setDoc(doc(db, 'students', 'sid-2', 'examStarts', EXAM), {
    quizId: EXAM,
    teacherId: TEACHER,
    startedAt: startedHalfAnHourAgo,
  });
});

const lines = [];
let failed = false;
async function check(name, makePromise, expectAllowed) {
  try {
    await (expectAllowed ? assertSucceeds : assertFails)(makePromise());
    lines.push(`OK          ${name}`);
  } catch (error) {
    failed = true;
    const message = String(error?.message ?? error);
    const refused = /PERMISSION_DENIED|permission-denied|insufficient/i.test(message);
    lines.push(
      !expectAllowed && refused
        ? `OK          ${name}`
        : expectAllowed
          ? `BROKEN      ${name} :: ${message.slice(0, 200)}`
          : `VULNERABLE  ${name} (the rules allowed it)`,
    );
  }
}

const dbFor = (uid) => testEnv.authenticatedContext(uid).firestore();

const submission = (db, sid, quizId, extra = {}) => ({
  quizId,
  lectureId: 'lecture-1',
  studentId: sid,
  teacherId: TEACHER,
  answers: { q1: 'أ' },
  totalScore: 10,
  submittedAt: serverTimestamp(),
  ...extra,
});

// The honest flow: the student opens the exam (which records the start), then
// hands in under the id that carries the student and the quiz.
await check(
  'app flow: open the exam, then hand in once',
  async () => {
    const db = dbFor('uid-1');
    await setDoc(doc(db, 'students', 'sid-1', 'examStarts', EXAM), {
      quizId: EXAM,
      teacherId: TEACHER,
      startedAt: serverTimestamp(),
    });
    // The hand-in and the lock are one batch: the assessment's questions are
    // final from the moment the first student hands it in.
    const batch = writeBatch(db);
    batch.set(doc(db, 'submissions', `sid-1_${EXAM}`), submission(db, 'sid-1', EXAM));
    batch.update(doc(db, 'quizzes', EXAM), { locked: true });
    return batch.commit();
  },
  true,
);

await check(
  'attack: hand the same exam in again',
  () => setDoc(doc(dbFor('uid-1'), 'submissions', `sid-1_${EXAM}`), submission(dbFor('uid-1'), 'sid-1', EXAM)),
  false,
);

await check(
  'attack: hand the same exam in under a fresh id',
  () => setDoc(doc(dbFor('uid-1'), 'submissions', 'anything-i-like'), submission(dbFor('uid-1'), 'sid-1', EXAM)),
  false,
);

await check(
  'attack: hand in after the time limit ran out',
  () => setDoc(doc(dbFor('uid-2'), 'submissions', `sid-2_${EXAM}`), submission(dbFor('uid-2'), 'sid-2', EXAM)),
  false,
);

await check(
  'attack: hand in an exam that was never opened',
  () => setDoc(doc(dbFor('uid-3'), 'submissions', `sid-3_${EXAM}`), submission(dbFor('uid-3'), 'sid-3', EXAM)),
  false,
);

await check(
  'practice quiz: still hands in without a recorded start',
  () => setDoc(doc(dbFor('uid-3'), 'submissions', 'practice-attempt'), submission(dbFor('uid-3'), 'sid-3', PRACTICE, { score: 10 })),
  true,
);

// --------------------------------------------- one more attempt, by permission
const teacherDb = () => testEnv.authenticatedContext(TEACHER).firestore();
const RESET_LOG = 'reset-log-1';

// The teacher's grant and its record are one batch: the start is marked and the
// log document it names is written with the same server time.
const grantAnotherAttempt = (logId) => async () => {
  const db = teacherDb();
  const batch = writeBatch(db);
  batch.update(doc(db, 'students', 'sid-4', 'examStarts', EXAM), {
    resetAllowed: true,
    resetLogId: logId,
  });
  if (logId === RESET_LOG) {
    batch.set(doc(db, 'students', 'sid-4', 'examResets', logId), {
      quizId: EXAM,
      teacherId: TEACHER,
      resetBy: TEACHER,
      resetAt: serverTimestamp(),
    });
  }
  return batch.commit();
};

await check(
  'attack: a student grants himself another attempt',
  () =>
    setDoc(
      doc(dbFor('uid-4'), 'students', 'sid-4', 'examStarts', EXAM),
      { resetAllowed: true },
      { merge: true },
    ),
  false,
);

await check(
  'attack: the teacher marks a reset without writing its record',
  grantAnotherAttempt('no-such-log'),
  false,
);

await check(
  'app flow: the teacher allows one more attempt, with its record',
  grantAnotherAttempt(RESET_LOG),
  true,
);

await check(
  'app flow: the student spends that permission on a fresh start',
  () =>
    setDoc(
      doc(dbFor('uid-4'), 'students', 'sid-4', 'examStarts', EXAM),
      { startedAt: serverTimestamp(), resetAllowed: false },
      { merge: true },
    ),
  true,
);

await check(
  'attack: a second attempt without a new permission',
  () =>
    setDoc(
      doc(dbFor('uid-4'), 'students', 'sid-4', 'examStarts', EXAM),
      { startedAt: serverTimestamp(), resetAllowed: false },
      { merge: true },
    ),
  false,
);

await check(
  'attack: a student spends a permission that was never given',
  () =>
    setDoc(
      doc(dbFor('uid-3'), 'students', 'sid-3', 'examStarts', EXAM),
      { startedAt: serverTimestamp(), resetAllowed: false },
      { merge: true },
    ),
  false,
);

await check(
  'attack: a student reopens an expired assessment by himself',
  () =>
    setDoc(
      doc(dbFor('uid-2'), 'students', 'sid-2', 'examStarts', EXAM),
      { startedAt: serverTimestamp() },
      { merge: true },
    ),
  false,
);

await check(
  'attack: the teacher allows a retry of an assessment already handed in',
  async () => {
    const db = teacherDb();
    const batch = writeBatch(db);
    batch.update(doc(db, 'students', 'sid-6', 'examStarts', EXAM), {
      resetAllowed: true,
      resetLogId: 'reset-log-6',
    });
    batch.set(doc(db, 'students', 'sid-6', 'examResets', 'reset-log-6'), {
      quizId: EXAM,
      teacherId: TEACHER,
      resetBy: TEACHER,
      resetAt: serverTimestamp(),
    });
    return batch.commit();
  },
  false,
);

await check(
  'admin clears a recorded start',
  () => deleteDoc(doc(dbFor(ADMIN), 'students', 'sid-4', 'examStarts', EXAM)),
  true,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. An exam is handed in once, inside its limit.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
