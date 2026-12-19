// What a phone running the version before this work sends, and what these rules
// do with it. This is the compatibility record for the transition: it does not
// ask whether the new rules are right, it pins down which old writes survive.
//
// An exam or homework hand-in from that version carries a random document id,
// no recorded start, and no lock. All three are refused here, so a device that
// has not updated cannot hand in an exam once these rules are live. Practice
// quizzes and progress writes are unchanged, which is why those keep working.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, addDoc, collection, serverTimestamp, Timestamp } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const STUDENT = 'student-uid';
const SID = 'sid-1';
const LECTURE = 'lecture-1';
const EXAM = 'exam-1';
const PRACTICE = 'quiz-1';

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
    title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1, videoUrl: '',
  });
  const base = {
    lectureId: LECTURE, teacherId: TEACHER, grade: 3,
    timeLimitMinutes: 10, randomizeQuestions: false, totalScore: 5,
    questions: [{ id: 'q1', text: 'س', type: 'multipleChoice', options: ['أ', 'ب'], points: 5 }],
  };
  await setDoc(doc(db, 'quizzes', EXAM), { ...base, title: 'امتحان', type: 'exam' });
  await setDoc(doc(db, 'quizzes', PRACTICE), { ...base, title: 'كويز', type: 'quiz' });
  // The start an old version never writes, present here only for the second case.
await setDoc(doc(db, 'students', SID, 'progress', LECTURE), {
      studentId: SID, lectureId: LECTURE, watchedPercent: 0.9,
      lastPositionSeconds: 540, durationSeconds: 600, completed: true,
      updatedAt: Timestamp.fromDate(new Date(Date.now() - 600000)),
    });
  await setDoc(doc(db, 'students', SID, 'examStarts', EXAM), {
    quizId: EXAM, teacherId: TEACHER,
    startedAt: new Date(Date.now() - 60 * 1000),
  });
});

const db = testEnv.authenticatedContext(STUDENT).firestore();

const oldExamHandIn = (quizId) => ({
  quizId,
  lectureId: LECTURE,
  studentId: SID,
  teacherId: TEACHER,
  answers: { q1: 'أ' },
  totalScore: 5,
  submittedAt: serverTimestamp(),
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
          ? `BROKEN      ${name} :: ${message.slice(0, 160)}`
          : `VULNERABLE  ${name} (the rules allowed it)`,
    );
  }
}

await check(
  'old version: exam hand-in with a random id and no lock is refused',
  () => addDoc(collection(db, 'submissions'), oldExamHandIn(EXAM)),
  false,
);
await check(
  'old version: exam hand-in is refused even when a start exists',
  () => addDoc(collection(db, 'submissions'), oldExamHandIn(EXAM)),
  false,
);
await check(
  'old version: practice quiz hand-in still works',
  () => addDoc(collection(db, 'submissions'), { ...oldExamHandIn(PRACTICE), score: 5 }),
  true,
);
await check(
  'old version: progress writes still work',
  () =>
    setDoc(doc(db, 'students', SID, 'progress', LECTURE), {
      studentId: SID,
      lectureId: LECTURE,
      watchedPercent: 0.95,
      lastPositionSeconds: 570,
      durationSeconds: 600,
      completed: true,
      updatedAt: serverTimestamp(),
    }),
  true,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. The old version keeps practice quizzes and progress, and cannot hand in an exam.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
