// A practice quiz can be retaken as often as the student likes, so it must pay
// nothing: the standings should reflect real work only.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp, serverTimestamp } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const STUDENT = 'student-uid';
const PRACTICE = 'quiz-practice';
const HOMEWORK = 'quiz-homework';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', TEACHER), { role: 'teacher', name: 'مدرس' });
  await setDoc(doc(db, 'users', STUDENT), { role: 'student', name: 'طالب', studentId: STUDENT });
  await setDoc(doc(db, 'teachers', TEACHER), { name: 'مدرس', allowedGrades: [3], status: 'active' });
  await setDoc(doc(db, 'students', STUDENT), {
    studentId: STUDENT, authUid: STUDENT, name: 'طالب', teacherId: TEACHER,
    grade: 3, parentPhone: '0100', status: 'active', activationCode: 'CODE1234', totalScore: 0,
  });
  await setDoc(doc(db, 'lectures', 'lecture-1'), {
    id: 'lecture-1', title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1,
  });
  for (const [id, type] of [[PRACTICE, 'quiz'], [HOMEWORK, 'homework']]) {
    await setDoc(doc(db, 'quizzes', id), {
      id, lectureId: 'lecture-1', teacherId: TEACHER, title: 'اختبار',
      type, timeLimitMinutes: 10, randomizeQuestions: false, totalScore: 4,
      questions: [], locked: false,
    });
  }
  for (const [id, quizId] of [['sub-practice', PRACTICE], ['sub-homework', HOMEWORK]]) {
    await setDoc(doc(db, 'submissions', id), {
      quizId, lectureId: 'lecture-1', studentId: STUDENT, teacherId: TEACHER,
      answers: {}, totalScore: 4, submittedAt: Timestamp.now(),
    });
  }
});

const db = testEnv.authenticatedContext(STUDENT).firestore();

async function award(submissionId, points) {
  try {
    await setDoc(
      doc(db, 'students', STUDENT, 'xpAwards', `quiz_${submissionId}`),
      {
        studentId: STUDENT,
        source: 'quiz',
        sourceId: submissionId,
        points,
        awardedAt: serverTimestamp(),
      },
    );
    return 'allowed';
  } catch (error) {
    return /PERMISSION_DENIED|permission-denied|insufficient/i.test(
      String(error?.message ?? error),
    )
      ? 'refused'
      : `error: ${String(error?.message ?? error).slice(0, 120)}`;
  }
}

const results = [
  ['a practice attempt worth 15', await award('sub-practice', 15), 'refused'],
  ['a practice attempt worth 0', await award('sub-practice', 0), 'refused'],
  ['a homework worth 20', await award('sub-homework', 20), 'allowed'],
];

let failed = false;
for (const [name, got, want] of results) {
  const ok = got === want;
  if (!ok) failed = true;
  console.log(`${ok ? 'OK         ' : 'WRONG      '} ${name}: ${got} (expected ${want})`);
}
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. Practice pays nothing on the server too.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
