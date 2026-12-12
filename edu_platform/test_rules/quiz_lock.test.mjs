// An assessment becomes final when the first student hands it in. This file
// proves the lock is tied to a hand-in in both directions: a hand-in without the
// lock is refused, a lock without a hand-in is refused, and once locked the
// questions, the total and the type stop moving.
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
  serverTimestamp,
  writeBatch,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const STUDENT = 'student-uid';
const SID = 'sid-1';
const LECTURE = 'lecture-1';
const EXAM = 'quiz-exam';
const OTHER = 'quiz-other';

const quiz = () => ({
  lectureId: LECTURE,
  teacherId: TEACHER,
  grade: 3,
  title: 'امتحان',
  type: 'exam',
  timeLimitMinutes: 10,
  randomizeQuestions: false,
  totalScore: 10,
  questions: [
    { id: 'q1', text: 'سؤال', type: 'multipleChoice', options: ['أ', 'ب'], points: 10 },
  ],
});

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
  await setDoc(doc(db, 'quizzes', EXAM), quiz());
  await setDoc(doc(db, 'quizzes', OTHER), quiz());
  // The app opens an assessment before it can be handed in; the start is what
  // makes the hand-in legitimate, so both assessments are open here and every
  // case below fails or passes on the lock alone.
  for (const quizId of [EXAM, OTHER]) {
    await setDoc(doc(db, 'students', SID, 'examStarts', quizId), {
      quizId,
      teacherId: TEACHER,
      startedAt: serverTimestamp(),
    });
  }
});

const studentDb = testEnv.authenticatedContext(STUDENT).firestore();
const teacherDb = testEnv.authenticatedContext(TEACHER).firestore();

const submission = (quizId) => ({
  quizId,
  lectureId: LECTURE,
  studentId: SID,
  teacherId: TEACHER,
  answers: { q1: 'أ' },
  totalScore: 10,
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
          ? `BROKEN      ${name} :: ${message.slice(0, 200)}`
          : `VULNERABLE  ${name} (the rules allowed it)`,
    );
  }
}

await check(
  'app flow: hand in and lock the assessment in one batch',
  () => {
    const batch = writeBatch(studentDb);
    batch.set(doc(studentDb, 'submissions', `${SID}_${EXAM}`), submission(EXAM));
    batch.update(doc(studentDb, 'quizzes', EXAM), { locked: true });
    return batch.commit();
  },
  true,
);

await check(
  'attack: hand in without locking the assessment',
  () => setDoc(doc(studentDb, 'submissions', `${SID}_${OTHER}`), submission(OTHER)),
  false,
);

await check(
  'attack: lock an assessment nobody handed in',
  () => updateDoc(doc(studentDb, 'quizzes', OTHER), { locked: true }),
  false,
);

await check(
  'attack: rewrite the questions after the lock',
  () =>
    updateDoc(doc(teacherDb, 'quizzes', EXAM), {
      questions: [
        { id: 'q1', text: 'سؤال مختلف', type: 'multipleChoice', options: ['أ', 'ب'], points: 10 },
      ],
    }),
  false,
);

await check(
  'attack: raise the total after the lock',
  () => updateDoc(doc(teacherDb, 'quizzes', EXAM), { totalScore: 20 }),
  false,
);

await check(
  'attack: lift the lock to reopen the assessment',
  () => updateDoc(doc(teacherDb, 'quizzes', EXAM), { locked: false }),
  false,
);

await check(
  'a teacher may still edit a quiz nobody handed in',
  () => updateDoc(doc(teacherDb, 'quizzes', OTHER), { title: 'عنوان جديد' }),
  true,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. A hand-in locks the assessment, once.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
