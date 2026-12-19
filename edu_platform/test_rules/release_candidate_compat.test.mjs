// The release candidate and the rules, in both directions.
//
// The app's exam hand-in writes the submission and the lock in one batch. The
// ruleset deployed today knows nothing about the lock, so it refuses a student
// the right to update the quiz, and the whole batch fails: a phone on the new
// version could not hand in an exam at all. The rules under review refuse a
// hand-in that does not lock: a phone on the old version could not hand in
// either. This file records both halves, and the dual-mode payload that works
// against both.
//
// Run it twice: once with RULES_FILE pointing at the deployed rules, once at
// the rules under review.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, writeBatch, serverTimestamp, Timestamp } from 'firebase/firestore';

const rulesFile = process.env.RULES_FILE ?? 'firestore.rules';
const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(rulesFile, 'utf8') },
});

const TEACHER = 'teacher-uid';
const STUDENT = 'student-uid';
const SID = 'sid-1';
const LECTURE = 'lecture-1';
const EXAM = 'exam-1';
const PRACTICE = 'quiz-1';

async function seed() {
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
await setDoc(doc(db, 'students', SID, 'progress', LECTURE), {
      studentId: SID, lectureId: LECTURE, watchedPercent: 0.9,
      lastPositionSeconds: 540, durationSeconds: 600, completed: true,
      updatedAt: serverTimestamp(),
    });
    await setDoc(doc(db, 'quizzes', EXAM), { ...base, title: 'امتحان', type: 'exam' });
    await setDoc(doc(db, 'quizzes', PRACTICE), { ...base, title: 'كويز', type: 'quiz' });
  });
}

const db = () => testEnv.authenticatedContext(STUDENT).firestore();

const start = async (firestore) => {
  await setDoc(doc(firestore, 'students', SID, 'examStarts', EXAM), {
    quizId: EXAM, teacherId: TEACHER, startedAt: serverTimestamp(),
  });
};

const payload = {
  quizId: EXAM,
  lectureId: LECTURE,
  studentId: SID,
  teacherId: TEACHER,
  answers: { q1: 'أ' },
  totalScore: 5,
  submittedAt: serverTimestamp(),
};

async function attempt(name, makePromise) {
  try {
    await makePromise();
    return `ALLOWED     ${name}`;
  } catch (error) {
    const message = String(error?.message ?? error);
    const refused = /PERMISSION_DENIED|permission-denied|insufficient/i.test(message);
    return `${refused ? 'REFUSED    ' : 'FAILED     '} ${name}${refused ? '' : ` :: ${message.slice(0, 140)}`}`;
  }
}

const lines = [];

// 1. The release candidate as it is written today: submission + lock, one batch.
await seed();
{
  const firestore = db();
  await start(firestore);
  lines.push(await attempt('release candidate (submission + lock in one batch)', () => {
    const batch = writeBatch(firestore);
    batch.set(doc(firestore, 'submissions', `${SID}_${EXAM}`), payload);
    batch.update(doc(firestore, 'quizzes', EXAM), { locked: true });
    return batch.commit();
  }));
}

// 2. The dual-mode payload: try the batch, and when the ruleset refuses the
//    lock, hand in the submission on its own. This is what the app should do.
await seed();
{
  const firestore = db();
  await start(firestore);
  lines.push(await attempt('dual mode (batch, then submission alone if refused)', async () => {
    const batch = writeBatch(firestore);
    batch.set(doc(firestore, 'submissions', `${SID}_${EXAM}`), payload);
    batch.update(doc(firestore, 'quizzes', EXAM), { locked: true });
    try {
      await batch.commit();
    } catch (error) {
      const code = String(error?.code ?? '');
      if (!code.includes('permission-denied')) throw error;
      await setDoc(doc(firestore, 'submissions', `${SID}_${EXAM}`), payload);
    }
  }));
}

// 3. The previous version: random id, no start, no lock.
await seed();
lines.push(await attempt('previous version (random id, no start, no lock)', async () => {
  const { addDoc, collection } = await import('firebase/firestore');
  await addDoc(collection(db(), 'submissions'), payload);
}));

// 4. A practice quiz is untouched by any of this.
await seed();
lines.push(await attempt('practice quiz hand-in', async () => {
  const { addDoc, collection } = await import('firebase/firestore');
  await addDoc(collection(db(), 'submissions'), {
    ...payload,
    quizId: PRACTICE,
    score: 5,
  });
}));

console.log(`rules: ${rulesFile}`);
console.log(lines.join('\n'));
await testEnv.cleanup();
