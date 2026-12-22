// The three assessment types and their own settings: a quiz may carry
// seconds per question, homework a deadline and a number of hand-ins, an
// exam whether going back is prevented. A field on the wrong type is
// refused, homework is measured against its deadline (not the sitting),
// and re-handing homework in steps the attempt count by exactly one up
// to the teacher's limit — never past it, and never for an exam.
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
  updateDoc,
  writeBatch,
  serverTimestamp,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const HW = 'quiz-homework';
const HW_PAST = 'quiz-homework-past';
const HW_ONE = 'quiz-homework-one';
const EXAM = 'quiz-exam';
const QUIZ = 'quiz-practice';
const tomorrow = Timestamp.fromDate(new Date(Date.now() + 24 * 60 * 60 * 1000));
const yesterday = Timestamp.fromDate(new Date(Date.now() - 24 * 60 * 60 * 1000));
const twoDaysAgo = Timestamp.fromDate(new Date(Date.now() - 2 * 24 * 60 * 60 * 1000));

const question = (extra = {}) => ({
  id: 'q1',
  text: 'ما ناتج 7 × 8 ؟',
  type: 'multipleChoice',
  options: ['54', '56'],
  points: 10,
  ...extra,
});

const quizDoc = (type, extra = {}) => ({
  lectureId: 'lecture-1',
  teacherId: TEACHER,
  grade: 3,
  title: 'اختبار',
  type,
  timeLimitMinutes: 10,
  randomizeQuestions: false,
  totalScore: 10,
  questions: [question()],
  version: 1,
  ...extra,
});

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
    hasQuiz: true,
  });
  // Homework with a deadline tomorrow and three attempts; its sitting
  // limit is ten minutes, which the deadline must outrank.
  await setDoc(doc(db, 'quizzes', HW), quizDoc('homework', {
    dueAt: tomorrow,
    maxAttempts: 3,
    questions: [question({ hint: '7 × 4 = 28، ضاعفها' })],
  }));
  await setDoc(doc(db, 'quizzes', HW_PAST), quizDoc('homework', {
    dueAt: yesterday,
    maxAttempts: 3,
  }));
  await setDoc(doc(db, 'quizzes', HW_ONE), quizDoc('homework', {
    maxAttempts: 1,
  }));
  await setDoc(doc(db, 'quizzes', EXAM), quizDoc('exam', {
    preventBack: true,
  }));
  await setDoc(doc(db, 'quizzes', QUIZ), quizDoc('quiz', {
    perQuestionSeconds: 20,
    questions: [question({ correctAnswer: '56' })],
  }));
  for (const n of [1, 2, 3, 4]) {
    const uid = `uid-${n}`;
    const sid = `sid-${n}`;
    await setDoc(doc(db, 'users', uid), { role: 'student', studentId: sid, name: 'طالب' });
    await setDoc(doc(db, 'students', sid), {
      studentId: sid,
      authUid: uid,
      name: 'طالب',
      teacherId: TEACHER,
      grade: 3,
      parentPhone: '0100000000',
      status: 'active',
      totalScore: 0,
    });
    await setDoc(doc(db, 'students', sid, 'progress', 'lecture-1'), {
      studentId: sid, lectureId: 'lecture-1', watchedPercent: 0.9,
      lastPositionSeconds: 540, durationSeconds: 600, completed: true,
      updatedAt: serverTimestamp(),
    });
  }
  // sid-1 opened the homework two days ago: its ten-minute sitting is
  // long over, but the deadline is tomorrow.
  await setDoc(doc(db, 'students', 'sid-1', 'examStarts', HW), {
    quizId: HW, teacherId: TEACHER, startedAt: twoDaysAgo,
  });
  await setDoc(doc(db, 'students', 'sid-2', 'examStarts', HW), {
    quizId: HW, teacherId: TEACHER, startedAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'students', 'sid-2', 'examStarts', HW_PAST), {
    quizId: HW_PAST, teacherId: TEACHER, startedAt: twoDaysAgo,
  });
  await setDoc(doc(db, 'students', 'sid-4', 'examStarts', HW_ONE), {
    quizId: HW_ONE, teacherId: TEACHER, startedAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'students', 'sid-4', 'examStarts', EXAM), {
    quizId: EXAM, teacherId: TEACHER, startedAt: Timestamp.now(),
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
const teacherDb = () => dbFor(TEACHER);

const createQuiz = (id, type, extra = {}) => () =>
  setDoc(doc(teacherDb(), 'quizzes', id), {
    ...quizDoc(type, extra),
    createdAt: serverTimestamp(),
  });

// ------------------------------------------------- creating each type
await check('app flow: teacher creates a per-question quiz',
  createQuiz('new-quiz', 'quiz', { perQuestionSeconds: 30 }), true);
await check('app flow: teacher creates homework with deadline, attempts, hint',
  createQuiz('new-homework', 'homework', {
    dueAt: tomorrow,
    maxAttempts: 3,
    questions: [question({ hint: 'تلميح' })],
  }), true);
await check('app flow: teacher creates a no-back exam',
  createQuiz('new-exam', 'exam', { preventBack: true }), true);
await check('legacy: teacher creates a quiz with no type fields at all',
  createQuiz('new-legacy', 'homework'), true);

await check('attack: a quiz carrying a homework deadline',
  createQuiz('bad-1', 'quiz', { dueAt: tomorrow }), false);
await check('attack: homework carrying a per-question clock',
  createQuiz('bad-2', 'homework', { perQuestionSeconds: 20 }), false);
await check('attack: an exam carrying homework attempts',
  createQuiz('bad-3', 'exam', { maxAttempts: 3 }), false);
await check('attack: homework carrying exam preventBack',
  createQuiz('bad-4', 'homework', { preventBack: true }), false);
await check('attack: per-question seconds below the floor',
  createQuiz('bad-5', 'quiz', { perQuestionSeconds: 4 }), false);
await check('attack: attempts above the ceiling',
  createQuiz('bad-6', 'homework', { maxAttempts: 11 }), false);
await check('attack: homework created already past its deadline',
  createQuiz('bad-7', 'homework', { dueAt: yesterday }), false);

// ------------------------------------------------- homework hand-ins
const handIn = (uid, sid, quizId, extra = {}, lock = false) => async () => {
  const db = dbFor(uid);
  const data = {
    quizId,
    lectureId: 'lecture-1',
    studentId: sid,
    teacherId: TEACHER,
    answers: { q1: '54' },
    totalScore: 10,
    submittedAt: serverTimestamp(),
    ...extra,
  };
  if (!lock) return setDoc(doc(db, 'submissions', `${sid}_${quizId}`), data);
  const batch = writeBatch(db);
  batch.set(doc(db, 'submissions', `${sid}_${quizId}`), data);
  batch.update(doc(db, 'quizzes', quizId), { locked: true });
  return batch.commit();
};

await check(
  'app flow: homework handed in against its deadline, not the sitting',
  handIn('uid-1', 'sid-1', HW, { attemptCount: 1 }, true),
  true,
);
await check(
  'attack: re-hand homework skipping an attempt number',
  handIn('uid-1', 'sid-1', HW, { attemptCount: 3 }),
  false,
);
await check(
  'app flow: homework handed in again, attempt two',
  handIn('uid-1', 'sid-1', HW, { attemptCount: 2, answers: { q1: '56' } }),
  true,
);
// The teacher grades attempt two; the student's third attempt must be
// accepted ungraded, dropping that grade with the replaced document.
await check(
  'app flow: teacher grades the second attempt',
  () => updateDoc(doc(teacherDb(), 'submissions', `sid-1_${HW}`), {
    score: 10,
    gradedAt: serverTimestamp(),
  }),
  true,
);
await check(
  'app flow: homework handed in a third time, grade dropped',
  handIn('uid-1', 'sid-1', HW, { attemptCount: 3 }),
  true,
);
await check(
  'attack: a fourth hand-in past the attempts allowed',
  handIn('uid-1', 'sid-1', HW, { attemptCount: 4 }),
  false,
);
await check(
  'attack: re-handing in somebody else\'s homework',
  handIn('uid-2', 'sid-1', HW, { attemptCount: 4 }),
  false,
);
await check(
  'attack: first hand-in claiming to be attempt two',
  handIn('uid-2', 'sid-2', HW, { attemptCount: 2 }, true),
  false,
);
await check(
  'app flow: first hand-in is attempt one',
  handIn('uid-2', 'sid-2', HW, { attemptCount: 1 }, true),
  true,
);
await check(
  'attack: hand in homework after its deadline',
  handIn('uid-2', 'sid-2', HW_PAST, { attemptCount: 1 }, true),
  false,
);
await check(
  'attack: open homework after its deadline',
  () => setDoc(doc(dbFor('uid-3'), 'students', 'sid-3', 'examStarts', HW_PAST), {
    quizId: HW_PAST,
    teacherId: TEACHER,
    startedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'legacy: homework with one attempt hands in with no count',
  handIn('uid-4', 'sid-4', HW_ONE, {}, true),
  true,
);
await check(
  'attack: re-hand one-attempt homework',
  handIn('uid-4', 'sid-4', HW_ONE, { attemptCount: 2 }),
  false,
);

// ------------------------------------------------- the exam stays once
await check(
  'app flow: exam handed in once',
  handIn('uid-4', 'sid-4', EXAM, {}, true),
  true,
);
await check(
  'attack: exam handed in again as a homework-style attempt',
  handIn('uid-4', 'sid-4', EXAM, { attemptCount: 2 }),
  false,
);

// ------------------------------------------------- editing type fields
const editQuiz = (extra, archiveExtra = {}) => async () => {
  const db = teacherDb();
  const batch = writeBatch(db);
  batch.set(doc(db, 'quizzes', QUIZ, 'versions', '1'), {
    version: 1,
    title: 'اختبار',
    type: 'quiz',
    timeLimitMinutes: 10,
    randomizeQuestions: false,
    totalScore: 10,
    questions: [question({ correctAnswer: '56' })],
    answerKey: {},
    perQuestionSeconds: 20,
    archivedAt: serverTimestamp(),
    ...archiveExtra,
  });
  batch.update(doc(db, 'quizzes', QUIZ), {
    version: 2,
    updatedAt: serverTimestamp(),
    ...extra,
  });
  return batch.commit();
};

await check(
  'app flow: teacher edits the per-question seconds, archiving first',
  editQuiz({ perQuestionSeconds: 30 }),
  true,
);

console.log(lines.join('\n'));
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
