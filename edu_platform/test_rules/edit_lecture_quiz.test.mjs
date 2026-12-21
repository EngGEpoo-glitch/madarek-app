// Editing a lecture and a quiz after creating them. The owning teacher may
// rename the lecture, replace its video and file links, and edit the quiz
// (title, clock, shuffling, questions, answers, points) even after students
// hand it in. Nobody else may. The grade, the quiz type and the hand-in
// lock never move, every quiz edit archives the version it replaces in the
// same batch, and a submission and its >70% gate receipt are untouched by
// the edit: results already earned stay exactly as they were.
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
  deleteDoc,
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
const EXAM = 'quiz-exam';
const FILE = 'file-1';

const exam = () => ({
  lectureId: LECTURE,
  teacherId: TEACHER,
  grade: 3,
  title: 'امتحان الخلية',
  type: 'exam',
  timeLimitMinutes: 20,
  randomizeQuestions: false,
  totalScore: 10,
  questions: [
    { id: 'q1', text: 'سؤال', type: 'multipleChoice', options: ['أ', 'ب'], points: 10 },
  ],
  version: 1,
  locked: true,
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
  await setDoc(doc(db, 'lectures', LECTURE, 'files', FILE), {
    name: 'ملخص', url: 'https://drive.google.com/file/d/abc/view',
    createdAt: serverTimestamp(),
  });
  await setDoc(doc(db, 'quizzes', EXAM), exam());
  await setDoc(doc(db, 'quizzes', EXAM, 'answerKey', 'q1'), { answer: 'أ' });
  await setDoc(doc(db, 'submissions', `${SID}_${EXAM}`), {
    quizId: EXAM, lectureId: LECTURE, studentId: SID, teacherId: TEACHER,
    answers: { q1: 'أ' }, totalScore: 10, score: 10,
    quizVersion: 1, quizTitle: 'امتحان الخلية', submittedAt: serverTimestamp(),
  });
  await setDoc(doc(db, 'students', SID, 'quizGates', LECTURE), {
    studentId: SID, lectureId: LECTURE, quizId: EXAM,
    submissionId: `${SID}_${EXAM}`, score: 10, totalScore: 10,
    passed: true, updatedAt: serverTimestamp(),
  });
});

const teacherDb = testEnv.authenticatedContext(TEACHER).firestore();
const otherDb = testEnv.authenticatedContext(OTHER_TEACHER).firestore();
const studentDb = testEnv.authenticatedContext(STUDENT).firestore();
const anonDb = testEnv.unauthenticatedContext().firestore();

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

await check('owner renames the lecture and replaces the video', () =>
  updateDoc(doc(teacherDb, 'lectures', LECTURE), {
    title: 'محاضرة معدّلة', videoUrl: 'https://example.com/v.m3u8',
    updatedAt: serverTimestamp(),
  }), true);
await check('attack: another teacher edits the lecture', () =>
  updateDoc(doc(otherDb, 'lectures', LECTURE), {
    title: 'سرقة', updatedAt: serverTimestamp(),
  }), false);
await check('attack: a student edits the lecture', () =>
  updateDoc(doc(studentDb, 'lectures', LECTURE), {
    title: 'سرقة', updatedAt: serverTimestamp(),
  }), false);
await check('attack: the owner moves the lecture to another grade', () =>
  updateDoc(doc(teacherDb, 'lectures', LECTURE), {
    grade: 4, updatedAt: serverTimestamp(),
  }), false);
await check('owner edits a file link', async () => {
  const before = await getDoc(doc(teacherDb, 'lectures', LECTURE, 'files', FILE));
  await updateDoc(doc(teacherDb, 'lectures', LECTURE, 'files', FILE), {
    name: 'ملخص معدّل', url: 'https://drive.google.com/file/d/xyz/view',
    createdAt: before.data().createdAt,
  });
}, true);
await check('attack: another teacher edits a file link', async () => {
  const before = await getDoc(doc(teacherDb, 'lectures', LECTURE, 'files', FILE));
  await updateDoc(doc(otherDb, 'lectures', LECTURE, 'files', FILE), {
    name: 'سرقة', url: 'https://drive.google.com/file/d/xyz/view',
    createdAt: before.data().createdAt,
  });
}, false);
await check('attack: owner points a file link at a lookalike host', async () => {
  const before = await getDoc(doc(teacherDb, 'lectures', LECTURE, 'files', FILE));
  await updateDoc(doc(teacherDb, 'lectures', LECTURE, 'files', FILE), {
    name: 'ملخص', url: 'https://drive.google.com.evil.example/file',
    createdAt: before.data().createdAt,
  });
}, false);
await check('attack: another teacher deletes a file link', () =>
  deleteDoc(doc(otherDb, 'lectures', LECTURE, 'files', FILE)), false);

const archiveV1 = () => ({
  version: 1, title: 'امتحان الخلية', type: 'exam', timeLimitMinutes: 20,
  randomizeQuestions: false, totalScore: 10,
  questions: exam().questions, answerKey: { q1: 'أ' },
  archivedAt: serverTimestamp(),
});
const editedQuiz = () => ({
  title: 'امتحان الخلية المعدّل', timeLimitMinutes: 30,
  randomizeQuestions: true, totalScore: 20,
  questions: [
    { id: 'q1', text: 'سؤال معدّل', type: 'multipleChoice', options: ['أ', 'ب'], points: 20 },
  ],
  version: 2, updatedAt: serverTimestamp(),
});

await check('attack: edit without archiving the replaced version', () =>
  updateDoc(doc(teacherDb, 'quizzes', EXAM), editedQuiz()), false);
await check('attack: another teacher edits the quiz with an archive', () => {
  const batch = writeBatch(otherDb);
  batch.set(doc(otherDb, 'quizzes', EXAM, 'versions', '1'), archiveV1());
  batch.update(doc(otherDb, 'quizzes', EXAM), editedQuiz());
  return batch.commit();
}, false);
await check('attack: a student edits the quiz', () =>
  updateDoc(doc(studentDb, 'quizzes', EXAM), editedQuiz()), false);
await check('attack: signed-out edit of the quiz', () =>
  updateDoc(doc(anonDb, 'quizzes', EXAM), editedQuiz()), false);
await check('attack: owner changes the quiz type while editing', () => {
  const batch = writeBatch(teacherDb);
  batch.set(doc(teacherDb, 'quizzes', EXAM, 'versions', '1'), archiveV1());
  batch.update(doc(teacherDb, 'quizzes', EXAM), { ...editedQuiz(), type: 'quiz' });
  return batch.commit();
}, false);
await check('attack: owner lifts the hand-in lock while editing', () => {
  const batch = writeBatch(teacherDb);
  batch.set(doc(teacherDb, 'quizzes', EXAM, 'versions', '1'), archiveV1());
  batch.update(doc(teacherDb, 'quizzes', EXAM), { ...editedQuiz(), locked: false });
  return batch.commit();
}, false);
await check('attack: owner rewrites the answer key outside an edit', () =>
  updateDoc(doc(teacherDb, 'quizzes', EXAM, 'answerKey', 'q1'), { answer: 'ب' }), false);

await check('app flow: owner edits a handed-in quiz, archiving version 1', () => {
  const batch = writeBatch(teacherDb);
  batch.set(doc(teacherDb, 'quizzes', EXAM, 'versions', '1'), archiveV1());
  batch.update(doc(teacherDb, 'quizzes', EXAM), editedQuiz());
  batch.update(doc(teacherDb, 'quizzes', EXAM, 'answerKey', 'q1'), { answer: 'ب' });
  return batch.commit();
}, true);

await check('the handed-in result and its gate did not move', async () => {
  const submission = await getDoc(doc(teacherDb, 'submissions', `${SID}_${EXAM}`));
  const gate = await getDoc(doc(teacherDb, 'students', SID, 'quizGates', LECTURE));
  const archive = await getDoc(doc(teacherDb, 'quizzes', EXAM, 'versions', '1'));
  if (submission.data()?.score !== 10 || submission.data()?.totalScore !== 10) {
    throw new Error('the submission score/total moved');
  }
  if (gate.data()?.passed !== true || gate.data()?.totalScore !== 10) {
    throw new Error('the gate receipt moved');
  }
  if (archive.data()?.totalScore !== 10 || archive.data()?.answerKey?.q1 !== 'أ') {
    throw new Error('the archive is not the version the student answered');
  }
}, true);

await check('attack: student reads the archived version and its key', () =>
  getDoc(doc(studentDb, 'quizzes', EXAM, 'versions', '1')), false);
await check('attack: another teacher reads the archived version', () =>
  getDoc(doc(otherDb, 'quizzes', EXAM, 'versions', '1')), false);
await check('attack: owner rewrites the archive afterwards', () =>
  updateDoc(doc(teacherDb, 'quizzes', EXAM, 'versions', '1'), { totalScore: 99 }), false);
await check('attack: owner deletes the archive', () =>
  deleteDoc(doc(teacherDb, 'quizzes', EXAM, 'versions', '1')), false);
await check('attack: owner skips a version number', () => {
  const batch = writeBatch(teacherDb);
  batch.set(doc(teacherDb, 'quizzes', EXAM, 'versions', '2'), {
    ...archiveV1(), version: 2, title: 'امتحان الخلية المعدّل',
    timeLimitMinutes: 30, randomizeQuestions: true, totalScore: 20,
    questions: editedQuiz().questions, answerKey: { q1: 'ب' },
  });
  batch.update(doc(teacherDb, 'quizzes', EXAM), { ...editedQuiz(), version: 4 });
  return batch.commit();
}, false);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. Only the owner edits, and handed-in results stay put.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
