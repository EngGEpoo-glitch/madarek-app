// Removing a lecture or a quiz is the platform admin's call, and a lecture's
// title is the teacher's to correct.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, deleteDoc, serverTimestamp } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const ADMIN = 'admin-uid';
const TEACHER = 'teacher-uid';
const TEACHER2 = 'teacher2-uid';
const LECTURE = 'lecture-1';
const OTHER = 'lecture-2';
const QUIZ = 'quiz-1';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'admin' });
  for (const [uid, name] of [[TEACHER, 'مدرس'], [TEACHER2, 'مدرس ٢']]) {
    await setDoc(doc(db, 'users', uid), { role: 'teacher', name, email: `${uid}@example.com` });
    await setDoc(doc(db, 'teachers', uid), { name, allowedGrades: [3], status: 'active' });
  }
  await setDoc(doc(db, 'lectures', LECTURE), {
    title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1, videoUrl: '',
  });
  await setDoc(doc(db, 'lectures', OTHER), {
    title: 'محاضرة تانية', teacherId: TEACHER2, grade: 3, sequence: 1, videoUrl: '',
  });
  await setDoc(doc(db, 'quizzes', QUIZ), {
    lectureId: LECTURE, teacherId: TEACHER, grade: 3, title: 'كويز', type: 'quiz',
    timeLimitMinutes: 10, randomizeQuestions: false, totalScore: 5,
    questions: [{ id: 'q1', text: 'س', type: 'multipleChoice', options: ['أ', 'ب'], points: 5 }],
  });
});

const admin = testEnv.authenticatedContext(ADMIN).firestore();
const teacher = testEnv.authenticatedContext(TEACHER).firestore();
const teacher2 = testEnv.authenticatedContext(TEACHER2).firestore();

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
  'teacher renames their own lecture',
  () =>
    updateDoc(doc(teacher, 'lectures', LECTURE), {
      title: 'محاضرة معدّلة',
      updatedAt: serverTimestamp(),
    }),
  true,
);
await check(
  'teacher renames another teacher\'s lecture',
  () =>
    updateDoc(doc(teacher, 'lectures', OTHER), {
      title: 'اسم من عندي',
      updatedAt: serverTimestamp(),
    }),
  false,
);
await check(
  'teacher empties a lecture title',
  () =>
    updateDoc(doc(teacher, 'lectures', LECTURE), {
      title: '',
      updatedAt: serverTimestamp(),
    }),
  false,
);
await check(
  'teacher deletes their own lecture',
  () => deleteDoc(doc(teacher, 'lectures', LECTURE)),
  false,
);
await check(
  'teacher deletes their own quiz',
  () => deleteDoc(doc(teacher, 'quizzes', QUIZ)),
  false,
);
await check(
  'admin deletes a lecture',
  () => deleteDoc(doc(admin, 'lectures', OTHER)),
  true,
);
await check(
  'admin deletes a quiz',
  () => deleteDoc(doc(admin, 'quizzes', QUIZ)),
  true,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. Removal is the admin\'s, the title is the teacher\'s.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
