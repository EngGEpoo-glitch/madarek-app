// A quiz with no time limit is a quiz that can never be sat: the app reads a
// missing duration as zero, and a zero-minute assessment used to hand itself in
// the moment it opened. The rules refuse any duration below a minute, and this
// file is what keeps that true - the app's own reading of zero is covered in
// test/exam_start_test.dart ("بدون وقت").
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, serverTimestamp, setDoc, Timestamp } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: {
    rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8'),
  },
});

const TEACHER = 'teacher-uid';
const LECTURE = 'lecture-1';

async function seed() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', TEACHER), { role: 'teacher', name: 'مدرس' });
    await setDoc(doc(db, 'teachers', TEACHER), {
      name: 'مدرس',
      allowedGrades: [3],
      status: 'active',
    });
    await setDoc(doc(db, 'lectures', LECTURE), {
      title: 'محاضرة',
      teacherId: TEACHER,
      grade: 3,
      sequence: 1,
      videoUrl: '',
      createdAt: Timestamp.now(),
    });
  });
}

const quiz = ({ minutes = 30, omitMinutes = false } = {}) => {
  const data = {
    lectureId: LECTURE,
    teacherId: TEACHER,
    grade: 3,
    title: 'اختبار',
    type: 'exam',
    randomizeQuestions: false,
    totalScore: 10,
    questions: [{ id: 'q1', text: 'سؤال', type: 'multipleChoice', options: ['أ', 'ب'], points: 10 }],
    createdAt: serverTimestamp(),
  };
  if (!omitMinutes) data.timeLimitMinutes = minutes;
  return data;
};

const lines = [];
let failed = false;
async function check(name, payload, shouldPass) {
  await seed();
  const db = testEnv.authenticatedContext(TEACHER).firestore();
  try {
    await setDoc(doc(db, 'quizzes', 'quiz-1'), payload);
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

await check('a quiz with a one-minute limit', quiz({ minutes: 1 }), true);
await check('a quiz with a thirty-minute limit', quiz({ minutes: 30 }), true);
await check('a quiz with the longest allowed limit', quiz({ minutes: 600 }), true);
await check('a quiz with no time limit at all', quiz({ minutes: 0 }), false);
await check('a quiz with a negative limit', quiz({ minutes: -5 }), false);
await check('a quiz with a limit past ten hours', quiz({ minutes: 601 }), false);
await check('a quiz with the duration left out', quiz({ omitMinutes: true }), false);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. An assessment always has a real duration.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
