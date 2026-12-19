// The gate Yousef set: a quiz opens only after 80% watched, and the next
// lecture opens only past 70% in that quiz (70% itself stays locked).
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, serverTimestamp, writeBatch } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});
const TEACHER = 'teacher-uid';
const STUDENT = 'student-uid';
const SID = 'sid-1';
const LECTURE = 'lecture-1';
const NEXT = 'lecture-2';
const QUIZ = 'quiz-1';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', TEACHER), { role: 'teacher' });
  await setDoc(doc(db, 'teachers', TEACHER), { name: 'مدرس', allowedGrades: [3], status: 'active' });
  await setDoc(doc(db, 'users', STUDENT), { role: 'student', studentId: SID });
  await setDoc(doc(db, 'students', SID), {
    studentId: SID, authUid: STUDENT, name: 'طالب', teacherId: TEACHER,
    grade: 3, parentPhone: '0100000000', status: 'active',
    activationCode: 'CODE1234', totalScore: 0,
  });
  await setDoc(doc(db, 'lectures', LECTURE), {
    title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1,
    previousLectureId: null, videoUrl: '', hasQuiz: true,
  });
  await setDoc(doc(db, 'lectures', NEXT), {
    title: 'التالي', teacherId: TEACHER, grade: 3, sequence: 2,
    previousLectureId: LECTURE, videoUrl: '',
  });
  await setDoc(doc(db, 'quizzes', QUIZ), {
    lectureId: LECTURE, teacherId: TEACHER, grade: 3, title: 'كويز',
    type: 'quiz', timeLimitMinutes: 10, randomizeQuestions: false,
    totalScore: 10,
    questions: [{ id: 'q1', text: 'س', type: 'multipleChoice', options: ['أ'], points: 10 }],
  });
});

const db = testEnv.authenticatedContext(STUDENT).firestore();
let failed = false;
async function check(name, promise, allowed) {
  try {
    await (allowed ? assertSucceeds : assertFails)(promise);
    console.log(`OK          ${name}`);
  } catch (error) {
    failed = true;
    console.log(`BROKEN      ${name} :: ${String(error?.message ?? error).slice(0, 200)}`);
  }
}
const submission = (score) => ({
  quizId: QUIZ, lectureId: LECTURE, studentId: SID, teacherId: TEACHER,
  answers: { q1: 'أ' }, totalScore: 10, score, submittedAt: serverTimestamp(),
});
const receipt = (submissionId, score, passed) => ({
  studentId: SID, lectureId: LECTURE, quizId: QUIZ, submissionId,
  score, totalScore: 10, passed, updatedAt: serverTimestamp(),
});
async function handIn(id, score, passed) {
  const batch = writeBatch(db);
  batch.set(doc(db, 'submissions', id), submission(score));
  batch.set(doc(db, 'students', SID, 'quizGates', LECTURE), receipt(id, score, passed));
  await batch.commit();
}

// Before 80% watched, the quiz refuses the hand-in.
await check('quiz locked before 80% watched', handIn('attempt-0', 10, true), false);

await testEnv.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), 'students', SID, 'progress', LECTURE), {
    studentId: SID, lectureId: LECTURE, watchedPercent: 0.9,
    lastPositionSeconds: 540, durationSeconds: 600, completed: true,
    updatedAt: serverTimestamp(),
  });
});

// 7/10 is exactly 70%: it does not pass, and claiming it does is refused.
await check('claiming 70% passed is refused', handIn('attempt-1', 7, true), false);
await check('70% hand-in with unpassed receipt', handIn('attempt-2', 7, false), true);

// Next lecture progress is refused until the gate passes.
await check(
  'next lecture locked at 70%',
  setDoc(doc(db, 'students', SID, 'progress', NEXT), {
    studentId: SID, lectureId: NEXT, watchedPercent: 0.05,
    lastPositionSeconds: 30, durationSeconds: 600, completed: false,
    updatedAt: serverTimestamp(),
  }),
  false,
);

// 8/10 passes and opens the next lecture.
await check('80% in quiz passes the gate', handIn('attempt-3', 8, true), true);
await check(
  'next lecture opens past 70%',
  setDoc(doc(db, 'students', SID, 'progress', NEXT), {
    studentId: SID, lectureId: NEXT, watchedPercent: 0.05,
    lastPositionSeconds: 30, durationSeconds: 600, completed: false,
    updatedAt: serverTimestamp(),
  }),
  true,
);

await testEnv.cleanup();
if (failed) process.exit(1);
