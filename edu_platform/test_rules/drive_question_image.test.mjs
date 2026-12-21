// A question image from Google Drive. Only the file id rides inside the
// quiz's questions, written by the owning teacher through the same create
// and edit paths as every other question field. These checks prove no new
// door opened: another teacher and a student cannot write an image
// question into somebody else's quiz, the student reads the quiz (image id
// included, that is how the picture renders) but never the archived
// version or the answer key, and the share link is not a field anybody can
// smuggle onto the quiz document itself.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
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
const OTHER_TEACHER = 'other-teacher-uid';
const STUDENT = 'student-uid';
const SID = 'sid-1';
const LECTURE = 'lecture-1';
const IMAGE_ID = '1AbC_dEfGhIjKlMnOpQrStUvWxYz0123';

const imageQuestion = {
  id: 'q1', text: '', type: 'multipleChoice', options: ['أ', 'ب'],
  points: 5, imageDriveId: IMAGE_ID,
};
const quizDoc = (teacherId) => ({
  lectureId: LECTURE, teacherId, grade: 3, title: 'كويز بالصورة',
  type: 'exam', timeLimitMinutes: 20, randomizeQuestions: false,
  totalScore: 5, questions: [imageQuestion], version: 1,
  createdAt: serverTimestamp(),
});

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', TEACHER), { role: 'teacher' });
  await setDoc(doc(db, 'teachers', TEACHER), { name: 'مدرس', allowedGrades: [3], status: 'active' });
  await setDoc(doc(db, 'users', OTHER_TEACHER), { role: 'teacher' });
  await setDoc(doc(db, 'teachers', OTHER_TEACHER), { name: 'مدرس تاني', allowedGrades: [3], status: 'active' });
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
});

const teacherDb = testEnv.authenticatedContext(TEACHER).firestore();
const otherDb = testEnv.authenticatedContext(OTHER_TEACHER).firestore();
const studentDb = testEnv.authenticatedContext(STUDENT).firestore();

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

await check('owner creates a quiz whose question is an image with no text', () => {
  const batch = writeBatch(teacherDb);
  batch.set(doc(teacherDb, 'quizzes', 'quiz-image'), quizDoc(TEACHER));
  batch.set(doc(teacherDb, 'quizzes', 'quiz-image', 'answerKey', 'q1'), { answer: 'أ' });
  return batch.commit();
}, true);

await check('attack: another teacher creates an image quiz on this lecture', () =>
  setDoc(doc(otherDb, 'quizzes', 'quiz-stolen'), quizDoc(OTHER_TEACHER)), false);
await check('attack: a student creates an image quiz', () =>
  setDoc(doc(studentDb, 'quizzes', 'quiz-student'), quizDoc(TEACHER)), false);
await check('attack: owner smuggles a share link onto the quiz document', () =>
  setDoc(doc(teacherDb, 'quizzes', 'quiz-link'), {
    ...quizDoc(TEACHER),
    imageUrl: `https://drive.google.com/file/d/${IMAGE_ID}/view`,
  }), false);

await check('the student reads the quiz and its image id', async () => {
  const snapshot = await getDoc(doc(studentDb, 'quizzes', 'quiz-image'));
  if (snapshot.data()?.questions?.[0]?.imageDriveId !== IMAGE_ID) {
    throw new Error('image id missing from the student read');
  }
}, true);
await check('attack: the student reads the answer key beside the image', () =>
  getDoc(doc(studentDb, 'quizzes', 'quiz-image', 'answerKey', 'q1')), false);

await check('attack: another teacher edits the image question', () => {
  const batch = writeBatch(otherDb);
  batch.set(doc(otherDb, 'quizzes', 'quiz-image', 'versions', '1'), {
    version: 1, title: 'كويز بالصورة', type: 'exam', timeLimitMinutes: 20,
    randomizeQuestions: false, totalScore: 5, questions: [imageQuestion],
    answerKey: { q1: 'أ' }, archivedAt: serverTimestamp(),
  });
  batch.update(doc(otherDb, 'quizzes', 'quiz-image'), {
    questions: [{ ...imageQuestion, imageDriveId: '9ZyX_wVuTsRqPoNmLkJiHgFeDcBa9876' }],
    version: 2, updatedAt: serverTimestamp(),
  });
  return batch.commit();
}, false);

await check('owner edits the image question, archiving version 1', () => {
  const batch = writeBatch(teacherDb);
  batch.set(doc(teacherDb, 'quizzes', 'quiz-image', 'versions', '1'), {
    version: 1, title: 'كويز بالصورة', type: 'exam', timeLimitMinutes: 20,
    randomizeQuestions: false, totalScore: 5, questions: [imageQuestion],
    answerKey: { q1: 'أ' }, archivedAt: serverTimestamp(),
  });
  batch.update(doc(teacherDb, 'quizzes', 'quiz-image'), {
    title: 'كويز بالصورة المعدّل', version: 2,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}, true);

await check('attack: the student reads the archived image version', () =>
  getDoc(doc(studentDb, 'quizzes', 'quiz-image', 'versions', '1')), false);
await check('attack: a student rewrites the image id', () =>
  updateDoc(doc(studentDb, 'quizzes', 'quiz-image'), {
    questions: [{ ...imageQuestion, imageDriveId: '9ZyX_wVuTsRqPoNmLkJiHgFeDcBa9876' }],
  }), false);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. The image rides the owner-only quiz paths and opens nothing new.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
