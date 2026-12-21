// Removing a lecture or a quiz is its owning teacher's call (and the
// admin's), with everything that hangs off it; nobody else may, and XP
// awards are never deleted by anyone.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  setDoc,
  updateDoc,
  deleteDoc,
  getDocs,
  query,
  where,
  writeBatch,
  serverTimestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const ADMIN = 'admin-uid';
const TEACHER = 'teacher-uid';
const TEACHER2 = 'teacher2-uid';
const STUDENT_UID = 'student-uid';
const STUDENT = 'student-1';
const L1 = 'lecture-1';
const L2 = 'lecture-2';
const L3 = 'lecture-3';
const OTHER = 'lecture-other';
const QUIZ = 'quiz-1';
const QUIZ2 = 'quiz-2';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'admin' });
  for (const [uid, name] of [[TEACHER, 'مدرس'], [TEACHER2, 'مدرس ٢']]) {
    await setDoc(doc(db, 'users', uid), { role: 'teacher', name, email: `${uid}@example.com` });
    await setDoc(doc(db, 'teachers', uid), { name, allowedGrades: [3], status: 'active' });
  }
  await setDoc(doc(db, 'users', STUDENT_UID), { role: 'student', name: 'طالب', studentId: STUDENT });
  await setDoc(doc(db, 'students', STUDENT), {
    name: 'طالب', teacherId: TEACHER, grade: 3, authUid: STUDENT_UID,
  });
  await setDoc(doc(db, 'lectures', L1), {
    title: 'الأولى', teacherId: TEACHER, grade: 3, sequence: 1,
    previousLectureId: null, videoUrl: '', hasQuiz: true,
  });
  await setDoc(doc(db, 'lectures', L2), {
    title: 'التانية', teacherId: TEACHER, grade: 3, sequence: 2,
    previousLectureId: L1, videoUrl: '', hasQuiz: true,
  });
  await setDoc(doc(db, 'lectures', L3), {
    title: 'التالتة', teacherId: TEACHER, grade: 3, sequence: 3,
    previousLectureId: L2, videoUrl: '',
  });
  await setDoc(doc(db, 'lectures', OTHER), {
    title: 'محاضرة زميل', teacherId: TEACHER2, grade: 3, sequence: 1,
    previousLectureId: null, videoUrl: '', hasQuiz: true,
  });
  const quiz = (lectureId) => ({
    lectureId, teacherId: TEACHER, grade: 3, title: 'كويز', type: 'exam',
    timeLimitMinutes: 10, randomizeQuestions: false, totalScore: 5,
    questions: [{ id: 'q1', text: 'س', type: 'multipleChoice', options: ['أ', 'ب'], points: 5 }],
  });
  await setDoc(doc(db, 'quizzes', QUIZ), quiz(L2));
  await setDoc(doc(db, 'quizzes', QUIZ2), quiz(L1));
  await setDoc(doc(db, 'quizzes', QUIZ, 'answerKey', 'q1'), { answer: 'أ' });
  await setDoc(doc(db, 'quizzes', QUIZ, 'versions', '1'), {
    quizId: QUIZ, version: 1, archivedAt: new Date(),
  });
  await setDoc(doc(db, 'lectures', L2, 'files', 'file-1'), {
    name: 'ملف', url: 'https://drive.google.com/file', createdAt: new Date(),
  });
  await setDoc(doc(db, 'submissions', 'sub-1'), {
    quizId: QUIZ, lectureId: L2, studentId: STUDENT, teacherId: TEACHER,
    answers: { q1: 'أ' }, totalScore: 5, submittedAt: new Date(),
  });
  await setDoc(doc(db, 'attendance', `${STUDENT}_${L2}`), {
    studentId: STUDENT, lectureId: L2, teacherId: TEACHER,
    studentName: 'طالب', grade: 3, centerName: 'سنتر', createdAt: new Date(),
  });
  await setDoc(doc(db, 'questions', 'question-1'), {
    lectureId: L2, studentId: STUDENT, teacherId: TEACHER,
    message: 'سؤال عن المحاضرة', status: 'open', createdAt: new Date(),
  });
  const studentDoc = (name, id, data) =>
    setDoc(doc(db, 'students', STUDENT, name, id), data);
  await studentDoc('progress', L2, {
    studentId: STUDENT, lectureId: L2, watchedPercent: 1,
    lastPositionSeconds: 600, durationSeconds: 600, completed: true,
    updatedAt: new Date(),
  });
  await studentDoc('quizGates', L2, {
    studentId: STUDENT, lectureId: L2, quizId: QUIZ, submissionId: 'sub-1',
    score: 5, totalScore: 5, passed: true, updatedAt: new Date(),
  });
  await studentDoc('examStarts', QUIZ, {
    quizId: QUIZ, teacherId: TEACHER, startedAt: new Date(),
  });
  await studentDoc('examExits', `${QUIZ}_1`, {
    quizId: QUIZ, exitNumber: 1, teacherId: TEACHER, exitedAt: new Date(),
  });
  await studentDoc('examResets', 'reset-1', {
    quizId: QUIZ, teacherId: TEACHER, resetBy: TEACHER, resetAt: new Date(),
  });
  await studentDoc('xpAwards', 'quiz_sub-1', {
    studentId: STUDENT, source: 'quiz', sourceId: 'sub-1', points: 30,
    awardedAt: new Date(),
  });
});

const admin = testEnv.authenticatedContext(ADMIN).firestore();
const teacher = testEnv.authenticatedContext(TEACHER).firestore();
const teacher2 = testEnv.authenticatedContext(TEACHER2).firestore();
const student = testEnv.authenticatedContext(STUDENT_UID).firestore();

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

// The title is still the teacher's to correct, and only their own.
await check('teacher renames their own lecture',
  () => updateDoc(doc(teacher, 'lectures', L2), {
    title: 'التانية معدّلة', updatedAt: serverTimestamp(),
  }), true);
await check("teacher renames another teacher's lecture",
  () => updateDoc(doc(teacher, 'lectures', OTHER), {
    title: 'اسم من عندي', updatedAt: serverTimestamp(),
  }), false);
await check('teacher empties a lecture title',
  () => updateDoc(doc(teacher, 'lectures', L2), {
    title: '', updatedAt: serverTimestamp(),
  }), false);

// Nobody but the owner (or the admin) deletes the item or its trail.
for (const [name, path] of [
  ['lecture', ['lectures', L2]],
  ['quiz', ['quizzes', QUIZ]],
  ['quiz version archive', ['quizzes', QUIZ, 'versions', '1']],
  ['submission', ['submissions', 'sub-1']],
  ['attendance', ['attendance', `${STUDENT}_${L2}`]],
  ['question', ['questions', 'question-1']],
  ['progress', ['students', STUDENT, 'progress', L2]],
  ['quiz gate', ['students', STUDENT, 'quizGates', L2]],
  ['exam start', ['students', STUDENT, 'examStarts', QUIZ]],
  ['exam exit', ['students', STUDENT, 'examExits', `${QUIZ}_1`]],
  ['exam reset', ['students', STUDENT, 'examResets', 'reset-1']],
]) {
  await check(`another teacher deletes the ${name}`,
    () => deleteDoc(doc(teacher2, ...path)), false);
}
await check('student deletes their own submission',
  () => deleteDoc(doc(student, 'submissions', 'sub-1')), false);
await check('student deletes their own progress',
  () => deleteDoc(doc(student, 'students', STUDENT, 'progress', L2)), false);
await check('student deletes their own exam exit',
  () => deleteDoc(doc(student, 'students', STUDENT, 'examExits', `${QUIZ}_1`)), false);

// XP stays, whoever asks.
await check('owning teacher deletes an XP award',
  () => deleteDoc(doc(teacher, 'students', STUDENT, 'xpAwards', 'quiz_sub-1')), false);
await check('student deletes their own XP award',
  () => deleteDoc(doc(student, 'students', STUDENT, 'xpAwards', 'quiz_sub-1')), false);
await check('admin deletes an XP award',
  () => deleteDoc(doc(admin, 'students', STUDENT, 'xpAwards', 'quiz_sub-1')), false);

// The quiz flag clears only for the owner, only from set to clear.
await check("teacher clears another teacher's quiz flag",
  () => updateDoc(doc(teacher, 'lectures', OTHER), {
    hasQuiz: false, updatedAt: serverTimestamp(),
  }), false);
await check('owner clears the quiz flag of their lecture',
  () => updateDoc(doc(teacher, 'lectures', L1), {
    hasQuiz: false, updatedAt: serverTimestamp(),
  }), true);
await check('owner clears an already-clear quiz flag',
  () => updateDoc(doc(teacher, 'lectures', L1), {
    hasQuiz: false, updatedAt: serverTimestamp(),
  }), false);

// Records that only go with their parent are never deleted on their own,
// even by the owner: attendance with its lecture, the archive and the
// answer key with their quiz.
await check('owner deletes attendance on its own',
  () => deleteDoc(doc(teacher, 'attendance', `${STUDENT}_${L2}`)), false);
await check('owner deletes the quiz archive on its own',
  () => deleteDoc(doc(teacher, 'quizzes', QUIZ, 'versions', '1')), false);
await check('owner deletes an answer key on its own',
  () => deleteDoc(doc(teacher, 'quizzes', QUIZ, 'answerKey', 'q1')), false);

// The app reads the exam trail by quiz before deleting it.
await check('owner lists exam exits for their quiz',
  () => getDocs(query(
    collection(teacher, 'students', STUDENT, 'examExits'),
    where('quizId', '==', QUIZ),
  )), true);
await check("another teacher lists exam exits for the quiz",
  () => getDocs(query(
    collection(teacher2, 'students', STUDENT, 'examExits'),
    where('quizId', '==', QUIZ),
  )), false);

// The owner's cascade: everything hanging off the lecture and its quiz,
// including records that were never written for this student. Attendance
// is not here: it only goes in the batch that deletes the lecture itself.
await check('owner deletes the lecture trail in one batch', () => {
  const batch = writeBatch(teacher);
  batch.delete(doc(teacher, 'submissions', 'sub-1'));
  batch.delete(doc(teacher, 'questions', 'question-1'));
  batch.delete(doc(teacher, 'lectures', L2, 'files', 'file-1'));
  batch.delete(doc(teacher, 'quizzes', QUIZ, 'answerKey', 'q1'));
  batch.delete(doc(teacher, 'quizzes', QUIZ, 'versions', '1'));
  batch.delete(doc(teacher, 'students', STUDENT, 'progress', L2));
  batch.delete(doc(teacher, 'students', STUDENT, 'quizGates', L2));
  batch.delete(doc(teacher, 'students', STUDENT, 'examStarts', QUIZ));
  batch.delete(doc(teacher, 'students', STUDENT, 'examExits', `${QUIZ}_1`));
  batch.delete(doc(teacher, 'students', STUDENT, 'examResets', 'reset-1'));
  batch.delete(doc(teacher, 'students', STUDENT, 'progress', 'lecture-never'));
  batch.delete(doc(teacher, 'students', STUDENT, 'examStarts', 'quiz-never'));
  batch.delete(doc(teacher, 'quizzes', QUIZ));
  return batch.commit();
}, true);

// Re-linking the chain, deleting the lecture and its attendance land
// together: attendance only goes with the lecture itself.
await check('owner re-links the next lecture and deletes the lecture', () => {
  const batch = writeBatch(teacher);
  batch.update(doc(teacher, 'lectures', L3), {
    sequence: 2, previousLectureId: L1, updatedAt: serverTimestamp(),
  });
  batch.delete(doc(teacher, 'attendance', `${STUDENT}_${L2}`));
  batch.delete(doc(teacher, 'lectures', L2));
  return batch.commit();
}, true);

// The re-link shape is narrow: no title rides along, no two-place drop, no
// predecessor from another teacher.
await check('re-link that also renames the lecture',
  () => updateDoc(doc(teacher, 'lectures', L3), {
    sequence: 1, previousLectureId: null, title: 'اسم جديد',
    updatedAt: serverTimestamp(),
  }), false);
await check('re-link dropping two sequence places',
  () => updateDoc(doc(teacher, 'lectures', L3), {
    sequence: 0, previousLectureId: null, updatedAt: serverTimestamp(),
  }), false);
await check("re-link pointing at another teacher's lecture",
  () => updateDoc(doc(teacher, 'lectures', L3), {
    sequence: 1, previousLectureId: OTHER, updatedAt: serverTimestamp(),
  }), false);
await check("another teacher re-links the owner's lecture",
  () => updateDoc(doc(teacher2, 'lectures', L3), {
    sequence: 1, previousLectureId: null, updatedAt: serverTimestamp(),
  }), false);

// The owner deletes their remaining quiz; the admin keeps the delete too.
await check('owner deletes their own quiz',
  () => deleteDoc(doc(teacher, 'quizzes', QUIZ2)), true);
await check('admin deletes a lecture',
  () => deleteDoc(doc(admin, 'lectures', OTHER)), true);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. Removal is the owner\'s, XP is nobody\'s.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
