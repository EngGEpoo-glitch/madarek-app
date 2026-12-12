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
  doc,
  setDoc,
  serverTimestamp,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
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
  for (const [uid, sid] of [['uid-1', 'sid-1'], ['uid-2', 'sid-2'], ['uid-3', 'sid-3']]) {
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
  }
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
    lines.push(
      expectAllowed
        ? `BROKEN      ${name} :: ${String(error.message).slice(0, 200)}`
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
    return setDoc(doc(db, 'submissions', `sid-1_${EXAM}`), submission(db, 'sid-1', EXAM));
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

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. An exam is handed in once, inside its limit.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
