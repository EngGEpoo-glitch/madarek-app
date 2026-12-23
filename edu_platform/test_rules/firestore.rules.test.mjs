// Rules tests for edu_platform/firestore.rules.
// Every case mirrors a read or write that the Flutter app actually performs
// (allowed) or an attack the rules must refuse (denied).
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
  collection,
  query,
  where,
  getDocs,
  addDoc,
  writeBatch,
  runTransaction,
  serverTimestamp,
  Timestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync('firestore.rules', 'utf8') },
});

const future = Timestamp.fromDate(new Date(Date.now() + 30 * 24 * 3600 * 1000));
const past = Timestamp.fromDate(new Date(Date.now() - 3600 * 1000));

const ADMIN = 'admin-uid';
const TEACHER = 'teacher-uid';
const TEACHER2 = 'teacher2-uid';
const STUDENT_UID = 'student-uid-1';
const STUDENT2_UID = 'student-uid-2';
const SID1 = 'sid-1';
const SID2 = 'sid-2';
const CODE = 'ABCD2345';
const CODE2 = 'WXYZ6789';
const LECTURE = 'lecture-1';
const LECTURE2 = 'lecture-2';
const QUIZ = 'quiz-1';
const LECTURE3 = 'lecture-3';
const LECTURE4 = 'lecture-4';

async function seed() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'admin' });
    await setDoc(doc(db, 'users', TEACHER), {
      role: 'teacher',
      name: 'مدرس',
      email: 't@example.com',
    });
    await setDoc(doc(db, 'teachers', TEACHER), {
      name: 'مدرس',
      email: 't@example.com',
      phone: '0100',
      allowedGrades: [3, 4],
      status: 'active',
      studentCount: 0,
    });
    await setDoc(doc(db, 'users', TEACHER2), {
      role: 'teacher',
      name: 'مدرس آخر',
      email: 't2@example.com',
    });
    await setDoc(doc(db, 'teachers', TEACHER2), {
      name: 'مدرس آخر',
      email: 't2@example.com',
      phone: '0101',
      allowedGrades: [3],
      status: 'active',
      studentCount: 0,
    });
    await setDoc(doc(db, 'packages', 'pkg-30'), {
      name: 'باقة',
      codeCount: 50,
      durationDays: 30,
      price: 100,
    });
    await setDoc(doc(db, 'codes', CODE), {
      code: CODE,
      teacherId: TEACHER,
      packageId: 'pkg-30',
      allowedGrades: [3, 4],
      isUsed: false,
      expiresAt: future,
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'codes', CODE2), {
      code: CODE2,
      teacherId: TEACHER2,
      packageId: 'pkg-30',
      allowedGrades: [3],
      isUsed: false,
      expiresAt: future,
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'codes', 'EXPIRED1'), {
      code: 'EXPIRED1',
      teacherId: TEACHER,
      packageId: 'pkg-30',
      allowedGrades: [3],
      isUsed: false,
      expiresAt: past,
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'lectures', LECTURE), {
      title: 'محاضرة',
      teacherId: TEACHER,
      grade: 3,
      sequence: 1,
      previousLectureId: null,
      videoUrl: 'https://example.com/v.mp4',
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'lectures', LECTURE2), {
      title: 'محاضرة أخرى',
      teacherId: TEACHER2,
      grade: 3,
      sequence: 1,
      previousLectureId: null,
      videoUrl: '',
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'quizzes', QUIZ), {
      lectureId: LECTURE,
      teacherId: TEACHER,
      grade: 3,
      title: 'كويز',
      type: 'quiz',
      timeLimitMinutes: 10,
      randomizeQuestions: false,
      totalScore: 5,
      questions: [
        { id: 'q1', text: 'س', type: 'multipleChoice', options: ['أ', 'ب'], points: 3 },
        { id: 'q2', text: 'ص', type: 'shortAnswer', options: [], points: 2 },
      ],
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'quizzes', 'exam-1'), {
      lectureId: LECTURE,
      teacherId: TEACHER,
      grade: 3,
      title: 'امتحان',
      type: 'exam',
      timeLimitMinutes: 30,
      randomizeQuestions: false,
      totalScore: 5,
      questions: [
        { id: 'q1', text: 'س', type: 'multipleChoice', options: ['أ', 'ب'], points: 5 },
      ],
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'quizzes', 'exam-1', 'answerKey', 'q1'), { answer: 'أ' });
    await setDoc(doc(db, 'quizzes', QUIZ, 'answerKey', 'q1'), { answer: 'أ' });
    await setDoc(doc(db, 'quizzes', QUIZ, 'answerKey', 'q2'), { answer: 'نعم' });
    await setDoc(doc(db, 'students', SID1), {
      studentId: SID1,
      authUid: STUDENT_UID,
      name: 'طالب',
      teacherId: TEACHER,
      grade: 3,
      parentPhone: '01000000000',
      status: 'active',
      activationCode: CODE,
      createdAt: Timestamp.now(),
      totalScore: 0,
    });
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب',
      studentId: SID1,
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'students', SID2), {
      studentId: SID2,
      authUid: STUDENT2_UID,
      name: 'طالب ٢',
      teacherId: TEACHER,
      grade: 3,
      parentPhone: '01000000001',
      status: 'active',
      activationCode: CODE,
      createdAt: Timestamp.now(),
      totalScore: 0,
    });
    await setDoc(doc(db, 'users', STUDENT2_UID), {
      role: 'student',
      name: 'طالب ٢',
      studentId: SID2,
      createdAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'submissions', 'sub-1'), {
      quizId: QUIZ,
      lectureId: LECTURE,
      studentId: SID1,
      teacherId: TEACHER,
      answers: { q1: 'أ', q2: 'نعم' },
      totalScore: 5,
      submittedAt: Timestamp.now(),
    });

    // Two lectures the student can reach, one of them already finished, so the
    // XP rules can be tested apart from the lecture rules.
    for (const [id, title] of [
      [LECTURE3, 'محاضرة ثالثة'],
      [LECTURE4, 'محاضرة رابعة'],
    ]) {
      await setDoc(doc(db, 'lectures', id), {
        title,
        teacherId: TEACHER,
        grade: 3,
        sequence: 2,
        previousLectureId: LECTURE,
        videoUrl: '',
        createdAt: Timestamp.now(),
      });
    }
    // Watching is now measured against the clock, so a legitimate ten minutes
    // of watching is written here as a progress document whose last update was
    // ten minutes ago. Only the server may write a past timestamp.
    await setDoc(doc(db, 'students', SID1, 'progress', LECTURE), {
      studentId: SID1,
      lectureId: LECTURE,
      watchedPercent: 0.0,
      lastPositionSeconds: 0,
      durationSeconds: 600,
      completed: false,
      updatedAt: Timestamp.fromDate(new Date(Date.now() - 10 * 60 * 1000)),
    });
    await setDoc(doc(db, 'students', SID1, 'progress', LECTURE3), {
      studentId: SID1,
      lectureId: LECTURE3,
      watchedPercent: 0.9,
      lastPositionSeconds: 540,
      durationSeconds: 600,
      completed: true,
      updatedAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'submissions', 'sub-2'), {
      quizId: QUIZ,
      lectureId: LECTURE,
      studentId: SID2,
      teacherId: TEACHER,
      answers: { q1: 'أ', q2: 'نعم' },
      totalScore: 5,
      submittedAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'submissions', 'sub-exam'), {
      quizId: 'exam-1',
      lectureId: LECTURE,
      studentId: SID1,
      teacherId: TEACHER,
      answers: { q1: 'أ' },
      totalScore: 5,
      submittedAt: Timestamp.now(),
    });
  });
}

const results = [];
// assertSucceeds resolves when the request is allowed; assertFails resolves when
// it is denied with permission-denied. So resolving always means "as expected".
async function check(name, promise, shouldPass) {
  const fn = shouldPass ? assertSucceeds : assertFails;
  try {
    await fn(promise);
    results.push(['PASS', name]);
  } catch (error) {
    results.push(['FAIL', `${name} :: ${String(error.message).slice(0, 300)}`]);
  }
}

await testEnv.clearFirestore();
await seed();

// ---------------------------------------------------------------- registration
const fresh = (uid) => testEnv.authenticatedContext(uid).firestore();
const anon = () => testEnv.unauthenticatedContext().firestore();

// The signup screen checks a code before any account exists.
await check('anon reads unused code to list allowed grades', getDoc(doc(anon(), 'codes', CODE)), true);
await check('anon cannot read an expired code', getDoc(doc(anon(), 'codes', 'EXPIRED1')), false);

const newUid = 'new-student-uid';
const newSid = 'new-sid';
const regDb = fresh(newUid);
const regTx = async (overrides = {}, code = CODE) => {
  const sid = overrides.studentId ?? newSid;
  return runTransaction(regDb, async (tx) => {
    const codeSnap = await tx.get(doc(regDb, 'codes', code));
    if (!codeSnap.exists()) throw new Error('no code');
    const codeData = codeSnap.data();
    tx.set(doc(regDb, 'students', sid), {
      studentId: sid,
      authUid: newUid,
      name: 'طالب جديد',
      teacherId: codeData.teacherId,
      grade: 3,
      parentPhone: '01000000002',
      status: 'active',
      // The phone the code is tied to. The app always sends it; the rules
      // refuse a registration that would start unbound.
      deviceId: 'a'.repeat(32),
      activationCode: code,
      createdAt: serverTimestamp(),
      totalScore: 0,
      ...overrides,
    });
    tx.set(doc(regDb, 'users', newUid), {
      role: 'student',
      name: 'طالب جديد',
      studentId: sid,
      createdAt: serverTimestamp(),
    });
    tx.update(doc(regDb, 'codes', code), {
      isUsed: true,
      studentId: sid,
      usedAt: serverTimestamp(),
    });
  });
};

await check('student self-registration transaction (app flow)', regTx(), true);
// undo the redemption so later cases start clean
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'codes', CODE), {
    code: CODE,
    teacherId: TEACHER,
    packageId: 'pkg-30',
    allowedGrades: [3, 4],
    isUsed: false,
    expiresAt: future,
    createdAt: Timestamp.now(),
  });
  await deleteDoc(doc(db, 'students', newSid));
  await deleteDoc(doc(db, 'users', newUid));
});

await check('registration with grade outside the code', regTx({ grade: 9 }), false);
await check('registration pointing at another teacher', regTx({ teacherId: TEACHER2 }), false);
await check('registration with an expired code', regTx({}, 'EXPIRED1'), false);
await check('registration claiming another authUid', regTx({ authUid: STUDENT2_UID }), false);

// The address a lost activation code is traced through. A registration from the
// previous version has none, and still has to complete.
const resetCode = () => testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'codes', CODE), {
    code: CODE,
    teacherId: TEACHER,
    packageId: 'pkg-30',
    allowedGrades: [3, 4],
    isUsed: false,
    expiresAt: future,
    createdAt: Timestamp.now(),
  });
  await deleteDoc(doc(db, 'students', newSid));
  await deleteDoc(doc(db, 'users', newUid));
});

await check(
  'registration with a recovery email',
  regTx({ recoveryEmail: 'student.parent@example.com' }),
  true,
);
await resetCode();
await check(
  'registration with an address that is not an email',
  regTx({ recoveryEmail: 'student.parent.example.com' }),
  false,
);
await check(
  'registration with an empty recovery email',
  regTx({ recoveryEmail: '' }),
  false,
);
await check(
  'registration from the previous version, with no recovery email',
  regTx(),
  true,
);
await resetCode();

// self-assigned roles
await check(
  'self-created users doc with role admin',
  setDoc(doc(fresh('evil-uid'), 'users', 'evil-uid'), {
    role: 'admin',
    name: 'x',
    createdAt: serverTimestamp(),
  }),
  false,
);
await check(
  'self-created users doc with role teacher',
  setDoc(doc(fresh('evil-uid'), 'users', 'evil-uid'), {
    role: 'teacher',
    name: 'x',
    createdAt: serverTimestamp(),
  }),
  false,
);
await check(
  'student creates a students doc without a code',
  setDoc(doc(fresh('evil-uid'), 'students', 'evil-sid'), {
    studentId: 'evil-sid',
    authUid: 'evil-uid',
    name: 'x',
    teacherId: TEACHER,
    grade: 3,
    parentPhone: '0100',
    status: 'active',
    activationCode: CODE,
    createdAt: serverTimestamp(),
    totalScore: 0,
  }),
  false,
);
await check(
  'student rewrites own users doc (role change)',
  updateDoc(doc(fresh(STUDENT_UID), 'users', STUDENT_UID), { role: 'admin' }),
  false,
);

// --------------------------------------------------------------------- student
const student = fresh(STUDENT_UID);
await check('student reads own users doc', getDoc(doc(student, 'users', STUDENT_UID)), true);
await check('student reads own students doc', getDoc(doc(student, 'students', SID1)), true);
await check('student reads another student doc', getDoc(doc(student, 'students', SID2)), false);
await check(
  'student lecture list query (teacherId + grade)',
  getDocs(query(collection(student, 'lectures'), where('teacherId', '==', TEACHER), where('grade', '==', 3))),
  true,
);
await check('student reads a lecture of another teacher', getDoc(doc(student, 'lectures', LECTURE2)), false);
await check(
  'student quiz list query (lectureId + teacherId + grade)',
  getDocs(
    query(
      collection(student, 'quizzes'),
      where('lectureId', '==', LECTURE),
      where('teacherId', '==', TEACHER),
      where('grade', '==', 3),
    ),
  ),
  true,
);
await check('student reads the quiz document', getDoc(doc(student, 'quizzes', QUIZ)), true);

// The plan: a student document without an end date is paid (the tests above
// prove it), and one that has ended keeps what it already opened.
const student2 = fresh(STUDENT2_UID);
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'students', SID2), {
    studentId: SID2,
    authUid: STUDENT2_UID,
    name: 'طالب ٢',
    teacherId: TEACHER,
    grade: 3,
    parentPhone: '01000000001',
    status: 'active',
    activationCode: CODE,
    createdAt: Timestamp.now(),
    totalScore: 0,
    subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() - 24 * 3600 * 1000)),
  });
});
await check(
  'ended plan: reading a lecture never opened',
  getDoc(doc(student2, 'lectures', LECTURE)),
  false,
);
await check(
  'ended plan: reading the questions of a quiz',
  getDoc(doc(student2, 'quizzes', QUIZ)),
  false,
);
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'students', SID2, 'progress', LECTURE), {
    studentId: SID2,
    lectureId: LECTURE,
    watchedPercent: 0.1,
    lastPositionSeconds: 60,
    durationSeconds: 600,
    completed: false,
    updatedAt: Timestamp.fromDate(new Date(Date.now() - 3600 * 1000)),
  });
});
await check(
  'ended plan: a lecture already opened stays readable',
  getDoc(doc(student2, 'lectures', LECTURE)),
  true,
);
await check('student reads the answer key', getDoc(doc(student, 'quizzes', QUIZ, 'answerKey', 'q1')), false);
await check(
  'student lists the answer key',
  getDocs(collection(student, 'quizzes', QUIZ, 'answerKey')),
  false,
);
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'students', SID1, 'progress', LECTURE), {
    studentId: SID1, lectureId: LECTURE, watchedPercent: 0.85,
    lastPositionSeconds: 510, durationSeconds: 600, completed: true,
    updatedAt: Timestamp.fromDate(new Date(Date.now() - 10 * 60 * 1000)),
  });
});
await check('student reads own submission', getDoc(doc(student, 'submissions', 'sub-1')), true);
await check(
  'student lists every submission',
  getDocs(collection(student, 'submissions')),
  false,
);
await check(
  'student lists own submissions',
  getDocs(query(collection(student, 'submissions'), where('studentId', '==', SID1))),
  true,
);
await check(
  'student hands in a practice quiz with its score',
  addDoc(collection(student, 'submissions'), {
    quizId: QUIZ,
    lectureId: LECTURE,
    studentId: SID1,
    teacherId: TEACHER,
    answers: { q1: 'ب', q2: 'لا' },
    score: 0,
    totalScore: 5,
    submittedAt: serverTimestamp(),
  }),
  true,
);
await check(
  'student hands in a practice quiz with its score (app flow)',
  addDoc(collection(student, 'submissions'), {
    quizId: QUIZ,
    lectureId: LECTURE,
    studentId: SID1,
    teacherId: TEACHER,
    answers: { q1: 'ب' },
    score: 3,
    totalScore: 5,
    submittedAt: serverTimestamp(),
  }),
  true,
);
await check(
  'student claims a practice score above the total',
  addDoc(collection(student, 'submissions'), {
    quizId: QUIZ,
    lectureId: LECTURE,
    studentId: SID1,
    teacherId: TEACHER,
    answers: { q1: 'ب' },
    score: 50,
    totalScore: 5,
    submittedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'student hands in an exam with a score',
  addDoc(collection(student, 'submissions'), {
    quizId: 'exam-1',
    lectureId: LECTURE,
    studentId: SID1,
    teacherId: TEACHER,
    answers: { q1: 'أ' },
    score: 5,
    totalScore: 5,
    submittedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'student hands in an exam and locks it in one batch (app flow)',
  (async () => {
    // The app opens the assessment first, which records the start, then hands
    // in under the id that carries the student and the quiz, and locks the
    // assessment in the same batch so its questions are final for everyone.
    await setDoc(doc(student, 'students', SID1, 'examStarts', 'exam-1'), {
      quizId: 'exam-1',
      teacherId: TEACHER,
      startedAt: serverTimestamp(),
    });
    const batch = writeBatch(student);
    batch.set(doc(student, 'submissions', `${SID1}_exam-1`), {
      quizId: 'exam-1',
      lectureId: LECTURE,
      studentId: SID1,
      teacherId: TEACHER,
      answers: { q1: 'أ' },
      totalScore: 5,
      submittedAt: serverTimestamp(),
    });
    batch.update(doc(student, 'quizzes', 'exam-1'), { locked: true });
    return batch.commit();
  })(),
  true,
);
await check(
  'student reads the exam answer key',
  getDoc(doc(student, 'quizzes', 'exam-1', 'answerKey', 'q1')),
  false,
);
await check(
  'student hands in a submission as someone else',
  addDoc(collection(student, 'submissions'), {
    quizId: QUIZ,
    lectureId: LECTURE,
    studentId: SID2,
    teacherId: TEACHER,
    answers: { q1: 'ب' },
    totalScore: 5,
    submittedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'student inflates totalScore',
  addDoc(collection(student, 'submissions'), {
    quizId: QUIZ,
    lectureId: LECTURE,
    studentId: SID1,
    teacherId: TEACHER,
    answers: { q1: 'ب' },
    totalScore: 500,
    submittedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'student edits a submission afterwards',
  updateDoc(doc(student, 'submissions', 'sub-1'), { score: 5 }),
  false,
);
await check(
  'student writes per-question marks on own submission',
  updateDoc(doc(student, 'submissions', 'sub-1'), { questionScores: { q1: 5 } }),
  false,
);
await check(
  'student rewrites own students doc (grade)',
  updateDoc(doc(student, 'students', SID1), { grade: 4 }),
  false,
);
await check(
  'student advances progress as far as the ten minutes it watched',
  setDoc(
    doc(student, 'students', SID1, 'progress', LECTURE),
    {
      studentId: SID1,
      lectureId: LECTURE,
      watchedPercent: 0.9,
      lastPositionSeconds: 540,
      durationSeconds: 600,
      completed: true,
      updatedAt: serverTimestamp(),
    },
    { merge: true },
  ),
  true,
);
await check(
  'student marks completed without watching',
  setDoc(
    doc(student, 'students', SID1, 'progress', LECTURE),
    {
      studentId: SID1,
      lectureId: LECTURE,
      watchedPercent: 0.9,
      lastPositionSeconds: 540,
      durationSeconds: 600,
      completed: false,
      updatedAt: serverTimestamp(),
    },
    { merge: true },
  ),
  false,
);
await check(
  'student writes progress for another student',
  setDoc(doc(student, 'students', SID2, 'progress', LECTURE), {
    studentId: SID2,
    lectureId: LECTURE,
    watchedPercent: 0.9,
    lastPositionSeconds: 540,
    durationSeconds: 600,
    completed: true,
    updatedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'student reads another student progress',
  getDoc(doc(student, 'students', SID2, 'progress', LECTURE)),
  false,
);
await check(
  'student asks the teacher a question',
  addDoc(collection(student, 'questions'), {
    lectureId: LECTURE,
    studentId: SID1,
    teacherId: TEACHER,
    message: 'سؤال عن المحاضرة',
    status: 'open',
    createdAt: serverTimestamp(),
  }),
  true,
);

// --------------------------------------------------------------------- teacher
const teacher = fresh(TEACHER);
await check('teacher reads own teachers doc', getDoc(doc(teacher, 'teachers', TEACHER)), true);
await check('teacher reads another teachers doc', getDoc(doc(teacher, 'teachers', TEACHER2)), false);
await check(
  'teacher lecture list query (own)',
  getDocs(query(collection(teacher, 'lectures'), where('teacherId', '==', TEACHER))),
  true,
);
await check(
  'teacher creates a first lecture',
  setDoc(doc(teacher, 'lectures', 'new-lecture'), {
    title: 'محاضرة جديدة',
    teacherId: TEACHER,
    grade: 4,
    sequence: 1,
    previousLectureId: null,
    videoUrl: '',
    createdAt: serverTimestamp(),
  }),
  true,
);
await check(
  'teacher saves a video link',
  updateDoc(doc(teacher, 'lectures', LECTURE), {
    videoUrl: 'https://example.com/new.mp4',
    updatedAt: serverTimestamp(),
  }),
  true,
);
await check(
  'teacher marks assessment types on own lecture',
  updateDoc(doc(teacher, 'lectures', LECTURE), {
    hasQuiz: true,
    assessmentTypes: ['quiz', 'homework'],
    updatedAt: serverTimestamp(),
  }),
  true,
);
await check(
  'teacher adds a second assessment type to same lecture',
  updateDoc(doc(teacher, 'lectures', LECTURE), {
    hasQuiz: true,
    assessmentTypes: ['quiz', 'homework', 'exam'],
    lastAssessmentAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }),
  true,
);
await check(
  'teacher cannot invent an assessment type',
  updateDoc(doc(teacher, 'lectures', LECTURE), {
    assessmentTypes: ['quiz', 'bogus'],
    updatedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'teacher edits another teacher lecture',
  updateDoc(doc(teacher, 'lectures', LECTURE2), {
    videoUrl: 'https://example.com/x.mp4',
    updatedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'teacher creates a quiz with its answer key in one batch',
  (async () => {
    const quizRef = doc(collection(teacher, 'quizzes'));
    const batch = writeBatch(teacher);
    batch.set(quizRef, {
      lectureId: LECTURE,
      teacherId: TEACHER,
      grade: 3,
      title: 'كويز جديد',
      type: 'exam',
      timeLimitMinutes: 20,
      randomizeQuestions: true,
      totalScore: 4,
      questions: [
        { id: 'q1', text: 'س', type: 'multipleChoice', options: ['أ', 'ب'], points: 2 },
        { id: 'q2', text: 'ص', type: 'shortAnswer', options: [], points: 2 },
      ],
      createdAt: serverTimestamp(),
    });
    batch.set(doc(collection(quizRef, 'answerKey'), 'q1'), { answer: 'أ' });
    batch.set(doc(collection(quizRef, 'answerKey'), 'q2'), { answer: 'نعم' });
    return batch.commit();
  })(),
  true,
);
await check('teacher reads own quiz answer key', getDoc(doc(teacher, 'quizzes', QUIZ, 'answerKey', 'q1')), true);
await check(
  'teacher lists own quizzes',
  getDocs(query(collection(teacher, 'quizzes'), where('lectureId', '==', LECTURE), where('teacherId', '==', TEACHER))),
  true,
);
await check(
  'teacher lists submissions for a quiz',
  getDocs(query(collection(teacher, 'submissions'), where('teacherId', '==', TEACHER))),
  true,
);
await check(
  'teacher grades a submission',
  updateDoc(doc(teacher, 'submissions', 'sub-1'), { score: 4, gradedAt: serverTimestamp() }),
  true,
);
await check(
  'teacher grades above the total',
  updateDoc(doc(teacher, 'submissions', 'sub-1'), { score: 99, gradedAt: serverTimestamp() }),
  false,
);
await check(
  'teacher rewrites submitted answers',
  updateDoc(doc(teacher, 'submissions', 'sub-1'), { answers: { q1: 'أ' } }),
  false,
);
await check(
  'teacher grades with a per-question breakdown',
  updateDoc(doc(teacher, 'submissions', 'sub-exam'), {
    score: 3,
    gradedAt: serverTimestamp(),
    questionScores: { q1: 3 },
  }),
  true,
);
await check(
  'teacher grades with a breakdown of more than 200 questions',
  updateDoc(doc(teacher, 'submissions', 'sub-exam'), {
    score: 3,
    gradedAt: serverTimestamp(),
    questionScores: Object.fromEntries(
      Array.from({ length: 201 }, (_, index) => [`q${index}`, 0]),
    ),
  }),
  false,
);
await check(
  'teacher grades with a breakdown that is not a map',
  updateDoc(doc(teacher, 'submissions', 'sub-exam'), {
    score: 3,
    gradedAt: serverTimestamp(),
    questionScores: 'q1',
  }),
  false,
);
await check(
  'teacher grades and rewrites the answers in one write',
  updateDoc(doc(teacher, 'submissions', 'sub-exam'), {
    score: 3,
    gradedAt: serverTimestamp(),
    answers: { q1: 'ب' },
  }),
  false,
);
await check(
  'teacher creates a quiz on another teacher lecture',
  setDoc(doc(teacher, 'quizzes', 'quiz-x'), {
    lectureId: LECTURE2,
    teacherId: TEACHER,
    grade: 3,
    title: 'كويز',
    type: 'quiz',
    timeLimitMinutes: 10,
    randomizeQuestions: false,
    totalScore: 2,
    questions: [{ id: 'q1', text: 'س', type: 'shortAnswer', options: [], points: 2 }],
    createdAt: serverTimestamp(),
  }),
  false,
);
await check(
  'teacher writes an answer key for another teacher quiz',
  setDoc(doc(teacher, 'quizzes', 'quiz-of-teacher2', 'answerKey', 'q1'), { answer: 'x' }),
  false,
);
await check(
  'teacher creates a students doc directly',
  setDoc(doc(teacher, 'students', 'teacher-made-sid'), {
    studentId: 'teacher-made-sid',
    authUid: 'someone',
    name: 'x',
    teacherId: TEACHER,
    grade: 3,
    parentPhone: '0100',
    status: 'active',
    activationCode: CODE,
    createdAt: serverTimestamp(),
    totalScore: 0,
  }),
  false,
);
await check(
  'teacher answers a student question',
  (async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'questions', 'q-open'), {
        lectureId: LECTURE,
        studentId: SID1,
        teacherId: TEACHER,
        message: 'سؤال',
        status: 'open',
        createdAt: Timestamp.now(),
      });
    });
    return updateDoc(doc(teacher, 'questions', 'q-open'), {
      answer: 'الجواب',
      status: 'answered',
      answeredAt: serverTimestamp(),
    });
  })(),
  true,
);

const teacher2 = fresh(TEACHER2);
await check('other teacher edits a quiz it does not own', updateDoc(doc(teacher2, 'quizzes', QUIZ), { title: 'x' }), false);
await check('other teacher deletes a quiz it does not own', deleteDoc(doc(teacher2, 'quizzes', QUIZ)), false);
await check('other teacher reads the answer key', getDoc(doc(teacher2, 'quizzes', QUIZ, 'answerKey', 'q1')), false);
await check(
  'other teacher reads submissions of another teacher',
  getDocs(query(collection(teacher2, 'submissions'), where('teacherId', '==', TEACHER))),
  false,
);

// ----------------------------------------------------------------------- admin
const admin = fresh(ADMIN);
await check('admin lists teachers', getDocs(collection(admin, 'teachers')), true);
await check('admin lists students', getDocs(collection(admin, 'students')), true);
await check(
  'admin creates a package',
  addDoc(collection(admin, 'packages'), {
    name: 'باقة',
    codeCount: 10,
    durationDays: 30,
    price: 50,
    createdAt: serverTimestamp(),
    createdBy: ADMIN,
  }),
  true,
);
await check(
  'admin generates activation codes',
  runTransaction(admin, async (tx) => {
    const codes = ['AAAA2222', 'BBBB3333', 'CCCC4444'];
    for (const code of codes) {
      const ref = doc(admin, 'codes', code);
      const snap = await tx.get(ref);
      if (snap.exists()) throw new Error('collision');
    }
    for (const code of codes) {
      tx.set(doc(admin, 'codes', code), {
        code,
        teacherId: TEACHER,
        packageId: 'pkg-30',
        allowedGrades: [3, 4],
        isUsed: false,
        expiresAt: future,
        createdAt: serverTimestamp(),
      });
    }
  }),
  true,
);
await check(
  'admin generates a full batch of 50 codes in one transaction (app flow)',
  runTransaction(admin, async (tx) => {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    const codes = [];
    while (codes.length < 50) {
      let code = '';
      for (let i = 0; i < 8; i++) code += alphabet[Math.floor(Math.random() * alphabet.length)];
      if (!codes.includes(code)) codes.push(code);
    }
    for (const code of codes) {
      const ref = doc(admin, 'codes', code);
      const snap = await tx.get(ref);
      if (snap.exists()) throw new Error('collision');
    }
    for (const code of codes) {
      tx.set(doc(admin, 'codes', code), {
        code,
        teacherId: TEACHER,
        packageId: 'pkg-30',
        allowedGrades: [3, 4],
        isUsed: false,
        expiresAt: future,
        createdAt: serverTimestamp(),
      });
    }
  }),
  true,
);

await check(
  'admin saves a new teacher account',
  (async () => {
    const batch = writeBatch(admin);
    batch.set(doc(admin, 'teachers', 'new-teacher-uid'), {
      name: 'مدرس جديد',
      email: 'new@example.com',
      phone: '0102',
      allowedGrades: [3],
      status: 'active',
      studentCount: 0,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    batch.set(doc(admin, 'users', 'new-teacher-uid'), {
      role: 'teacher',
      name: 'مدرس جديد',
      email: 'new@example.com',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    return batch.commit();
  })(),
  true,
);
await check(
  'admin seeds the demo lecture with its file',
  (async () => {
    const batch = writeBatch(admin);
    batch.set(doc(admin, 'lectures', 'demo-lecture'), {
      title: 'محاضرة تجريبية',
      teacherId: TEACHER,
      grade: 3,
      sequence: 2,
      previousLectureId: LECTURE,
      videoUrl: 'https://example.com/demo.m3u8',
      createdAt: serverTimestamp(),
      demoSeedId: 'phase6-demo',
    });
    // Material is a link now, so the demo lecture carries one: the upload shape
    // is refused by the rules for everyone, the admin included.
    batch.set(doc(admin, 'lectures', 'demo-lecture', 'files', 'demo-pdf'), {
      name: 'ملزمة.pdf',
      url: 'https://drive.google.com/file/d/demo/view',
      createdAt: serverTimestamp(),
    });
    return batch.commit();
  })(),
  true,
);
await check('admin reads any submission', getDoc(doc(admin, 'submissions', 'sub-1')), true);

// ------------------------------------------------------------------ XP awards
// XP is one immutable award document per finished lecture or handed-in
// assessment. A student may create only their own, only for work the app can
// see they really did, and only for the fixed number of points per source.
const award = (db, studentId, awardId, fields) =>
  setDoc(doc(db, 'students', studentId, 'xpAwards', awardId), {
    studentId,
    awardedAt: serverTimestamp(),
    ...fields,
  });

await check(
  'student awards itself 500 XP for a finished lecture',
  award(student, SID1, `lecture_${LECTURE3}`, {
    source: 'lecture',
    sourceId: LECTURE3,
    points: 500,
  }),
  false,
);
await check(
  'student files a lecture award under the wrong id',
  award(student, SID1, `lecture_${LECTURE3}-extra`, {
    source: 'lecture',
    sourceId: LECTURE3,
    points: 10,
  }),
  false,
);
await check(
  'student awards XP for a lecture it finished',
  award(student, SID1, `lecture_${LECTURE3}`, {
    source: 'lecture',
    sourceId: LECTURE3,
    points: 10,
  }),
  true,
);
await check(
  'student awards the same finished lecture twice',
  award(student, SID1, `lecture_${LECTURE3}`, {
    source: 'lecture',
    sourceId: LECTURE3,
    points: 10,
  }),
  false,
);
await check(
  'student awards XP for a lecture with no finished progress',
  award(student, SID1, `lecture_${LECTURE4}`, {
    source: 'lecture',
    sourceId: LECTURE4,
    points: 10,
  }),
  false,
);
await check(
  'student awards XP for a lecture of another teacher',
  award(student, SID1, `lecture_${LECTURE2}`, {
    source: 'lecture',
    sourceId: LECTURE2,
    points: 10,
  }),
  false,
);
await check(
  'student awards itself the exam value for a practice quiz',
  award(student, SID1, 'quiz_sub-1', {
    source: 'quiz',
    sourceId: 'sub-1',
    points: 30,
  }),
  false,
);
// A practice quiz pays nothing: it can be retaken, so points from it would
// raise the standings with no work behind them.
await check(
  'student awards XP for a practice attempt',
  award(student, SID1, 'quiz_sub-1', {
    source: 'quiz',
    sourceId: 'sub-1',
    points: 15,
  }),
  false,
);
await check(
  'student awards a practice attempt worth nothing',
  award(student, SID1, 'quiz_sub-1', {
    source: 'quiz',
    sourceId: 'sub-1',
    points: 0,
  }),
  false,
);
await check(
  'student awards XP for another student submission',
  award(student, SID1, 'quiz_sub-2', {
    source: 'quiz',
    sourceId: 'sub-2',
    points: 20,
  }),
  false,
);
await check(
  'student awards the exam value for its own exam submission',
  award(student, SID1, 'quiz_sub-exam', {
    source: 'quiz',
    sourceId: 'sub-exam',
    points: 30,
  }),
  true,
);
await check(
  'student writes an award for another student',
  award(student, SID2, `lecture_${LECTURE3}`, {
    source: 'lecture',
    sourceId: LECTURE3,
    points: 10,
  }),
  false,
);
await check(
  'student raises its own award afterwards',
  updateDoc(doc(student, 'students', SID1, 'xpAwards', `lecture_${LECTURE3}`), {
    points: 999,
  }),
  false,
);
await check(
  'student deletes its own award',
  deleteDoc(doc(student, 'students', SID1, 'xpAwards', `lecture_${LECTURE3}`)),
  false,
);
await check(
  'student reads its own awards',
  getDocs(collection(student, 'students', SID1, 'xpAwards')),
  true,
);
await check(
  'student reads another student awards',
  getDocs(collection(student, 'students', SID2, 'xpAwards')),
  false,
);
await check(
  'teacher reads the awards of their student',
  getDocs(collection(teacher, 'students', SID1, 'xpAwards')),
  true,
);
await check(
  'admin reads any awards',
  getDocs(collection(admin, 'students', SID1, 'xpAwards')),
  true,
);

// ----------------------------------------------------------------- exam exits
// Leaving an exam is appended once per exit, and the student may only create
// it: an exit that was recorded must survive the student who left.
const exitDoc = (db, studentId, quizId, n, extra = {}) =>
  setDoc(doc(db, 'students', studentId, 'examExits', `${quizId}_${n}`), {
    quizId,
    exitNumber: n,
    teacherId: TEACHER,
    exitedAt: serverTimestamp(),
    ...extra,
  });

await check(
  'student records leaving an exam',
  exitDoc(student, SID1, QUIZ, 1),
  true,
);
await check(
  'student records a second exit',
  exitDoc(student, SID1, QUIZ, 2),
  true,
);
await check(
  'student rewrites a recorded exit',
  exitDoc(student, SID1, QUIZ, 1),
  false,
);
await check(
  'student records an exit for another student',
  exitDoc(student, SID2, QUIZ, 1),
  false,
);
await check(
  'student records exit number 0',
  exitDoc(student, SID1, QUIZ, 0),
  false,
);
await check(
  'student records exit number 51',
  exitDoc(student, SID1, QUIZ, 51),
  false,
);
await check(
  'student files the exit under an id that does not match',
  setDoc(doc(student, 'students', SID1, 'examExits', `${QUIZ}_9`), {
    quizId: QUIZ,
    exitNumber: 1,
    teacherId: TEACHER,
    exitedAt: serverTimestamp(),
  }),
  false,
);
await check(
  'student names a teacher that is not theirs',
  exitDoc(student, SID1, QUIZ, 3, { teacherId: TEACHER2 }),
  false,
);
await check(
  'student deletes a recorded exit',
  deleteDoc(doc(student, 'students', SID1, 'examExits', `${QUIZ}_1`)),
  false,
);
await check(
  'teacher reads the exits of their student',
  getDocs(collection(teacher, 'students', SID1, 'examExits')),
  true,
);
await check(
  'another student reads them',
  getDocs(
    collection(
      testEnv.authenticatedContext(STUDENT2_UID).firestore(),
      'students',
      SID1,
      'examExits',
    ),
  ),
  false,
);


// ------------------------------------------------------------ support reports
// The support chat files a problem for the team instead of pretending to fix
// it. The student a report is about is the caller's own, and a filed report
// can be moved between states but never rewritten or deleted.
const reportFields = (extra = {}) => ({
  summary: 'الطالب لا يستطيع فتح المحاضرة',
  transcript: [{ fromUser: true, text: 'المحاضرة لا تفتح' }],
  status: 'new',
  studentId: SID1,
  studentName: 'طالب',
  teacherId: TEACHER,
  raisedByUid: STUDENT_UID,
  raisedByName: 'طالب',
  createdAt: serverTimestamp(),
  ...extra,
});

await check(
  'student files a report about themselves',
  setDoc(doc(collection(student, 'supportReports')), reportFields()),
  true,
);
await check(
  'student files a report about another student',
  setDoc(doc(collection(student, 'supportReports')), reportFields({ studentId: SID2 })),
  false,
);
await check(
  'student files a report already marked open',
  setDoc(doc(collection(student, 'supportReports')), reportFields({ status: 'open' })),
  false,
);
await check(
  'student files a report in someone else\'s name',
  setDoc(doc(collection(student, 'supportReports')), reportFields({ raisedByUid: STUDENT2_UID })),
  false,
);
await check(
  'student files a report naming a teacher that is not theirs',
  setDoc(doc(collection(student, 'supportReports')), reportFields({ teacherId: TEACHER2 })),
  false,
);
await check(
  'student files a general report with no student attached',
  setDoc(doc(collection(student, 'supportReports')),
    reportFields({ studentId: null, studentName: '', teacherId: null })),
  true,
);
await check(
  'signed-out visitor files a report',
  setDoc(doc(collection(anon(), 'supportReports')), reportFields()),
  false,
);

const REPORT_ID = 'report-seeded';
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), 'supportReports', REPORT_ID), reportFields());
});

await check(
  'teacher reads a report about their student',
  getDoc(doc(teacher, 'supportReports', REPORT_ID)),
  true,
);
await check(
  'another teacher reads it',
  getDoc(doc(testEnv.authenticatedContext(TEACHER2).firestore(), 'supportReports', REPORT_ID)),
  false,
);
await check(
  'student reads the report they filed',
  getDoc(doc(student, 'supportReports', REPORT_ID)),
  true,
);
await check('admin reads any report', getDoc(doc(admin, 'supportReports', REPORT_ID)), true);
await check(
  'teacher moves the report to closed',
  updateDoc(doc(teacher, 'supportReports', REPORT_ID), { status: 'closed' }),
  true,
);
await check(
  'teacher rewrites the summary',
  updateDoc(doc(teacher, 'supportReports', REPORT_ID), { summary: 'شيء آخر' }),
  false,
);
await check(
  'student deletes the report they filed',
  deleteDoc(doc(student, 'supportReports', REPORT_ID)),
  false,
);

// ---------------------------------------------------------- account deletion
// Play requires deleting an account from inside the app. The account holder's
// own records may go: their sign-in profile and their student record. Nothing
// else opens up: work the classroom keeps (submissions, points, progress, exam
// exits) stays exactly as locked as before, and becomes unreachable once the
// student record that every read rule resolves through is gone.
const DEL_UID = 'del-student-uid';
const DEL_SID = 'del-sid';
const DEL_TEACHER_UID = 'del-teacher-uid';
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', DEL_UID), {
    role: 'student',
    name: 'طالب يحذف حسابه',
    studentId: DEL_SID,
    createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'students', DEL_SID), {
    studentId: DEL_SID,
    authUid: DEL_UID,
    name: 'طالب يحذف حسابه',
    teacherId: TEACHER,
    grade: 3,
    parentPhone: '01000000002',
    status: 'active',
    activationCode: CODE,
    createdAt: Timestamp.now(),
    totalScore: 0,
  });
  await setDoc(doc(db, 'users', DEL_TEACHER_UID), {
    role: 'teacher',
    name: 'مدرس يحذف حسابه',
    email: 'del-t@example.com',
  });
});
const delStudent = fresh(DEL_UID);
const delTeacher = fresh(DEL_TEACHER_UID);

await check(
  'student deletes their own student record',
  deleteDoc(doc(delStudent, 'students', DEL_SID)),
  true,
);
await check(
  'student deletes another student\'s record',
  deleteDoc(doc(delStudent, 'students', SID2)),
  false,
);
await check(
  'student deletes their own sign-in profile',
  deleteDoc(doc(delStudent, 'users', DEL_UID)),
  true,
);
await check(
  'student deletes another user\'s profile',
  deleteDoc(doc(delStudent, 'users', STUDENT2_UID)),
  false,
);
await check(
  'teacher deletes their own sign-in profile',
  deleteDoc(doc(delTeacher, 'users', DEL_TEACHER_UID)),
  true,
);
await check(
  'a signed-out delete of a profile is refused',
  deleteDoc(doc(anon(), 'users', STUDENT2_UID)),
  false,
);
// The work the classroom keeps does not open up: a recorded exit still cannot
// be deleted by the student who left it, even while deleting their account.
await check(
  'student still cannot delete a recorded exam exit',
  deleteDoc(doc(student, 'students', SID1, 'examExits', `${QUIZ}_2`)),
  false,
);
await check(
  'student still cannot delete their own submission',
  deleteDoc(doc(student, 'submissions', 'sub-1')),
  false,
);


// ---------------------------------------------------------------- limited admins
// The owner is 'admin' exactly as before; a limited admin is the separate
// 'limitedAdmin' role. These cases pin both halves: what a limited admin
// may do (teachers, packages, full code batches, renewal by code) and
// what the rules refuse them (student data, single codes, minting admins),
// plus a suspended admin refused everywhere.
const LIMITED = 'limited-uid';
const SUSPENDED = 'suspended-uid';
const dayMs = 24 * 3600 * 1000;
const inDays = (days) => Timestamp.fromDate(new Date(Date.now() + days * dayMs));

await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', LIMITED), {
    role: 'limitedAdmin', name: 'مساعد', status: 'active',
    createdAt: Timestamp.now(), createdBy: ADMIN,
  });
  await setDoc(doc(db, 'users', SUSPENDED), {
    role: 'limitedAdmin', name: 'موقوف', status: 'suspended',
    createdAt: Timestamp.now(), createdBy: ADMIN,
  });
  await setDoc(doc(db, 'adminCodes', 'ADMN2345'), {
    adminId: LIMITED, loginEmail: 'limited_seed@madarek.com',
    createdAt: Timestamp.now(), createdBy: ADMIN,
  });
  // A used student code whose plan ends in ten days.
  await setDoc(doc(db, 'students', 'sid-lim'), {
    studentId: 'sid-lim', authUid: 'student-lim-uid', name: 'طالب محدود',
    teacherId: TEACHER, grade: 3, parentPhone: '01000000002',
    status: 'active', activationCode: 'USED2345',
    subscriptionEndsAt: inDays(10), createdAt: Timestamp.now(), totalScore: 0,
  });
  await setDoc(doc(db, 'students', 'sid-lim', 'private', 'contact'), {
    studentId: 'sid-lim', authUid: 'student-lim-uid',
    email: 'lim@example.com', studentPhone: '+201000000002',
    recoveryEmail: 'lim@example.com', recoveryEmailVerified: false,
    createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'codes', 'USED2345'), {
    code: 'USED2345', teacherId: TEACHER, packageId: 'pkg-30',
    allowedGrades: [3, 4], isUsed: true, studentId: 'sid-lim',
    usedAt: Timestamp.now(), expiresAt: inDays(17), createdAt: Timestamp.now(),
  });
  // An archived student and a legacy student with no end date.
  await setDoc(doc(db, 'students', 'sid-arch'), {
    studentId: 'sid-arch', authUid: 'student-arch-uid', name: 'مؤرشف',
    teacherId: TEACHER, grade: 3, parentPhone: '01000000003',
    status: 'archived', activationCode: 'ARCH2345',
    subscriptionEndsAt: inDays(10), createdAt: Timestamp.now(), totalScore: 0,
  });
  await setDoc(doc(db, 'codes', 'ARCH2345'), {
    code: 'ARCH2345', teacherId: TEACHER, packageId: 'pkg-30',
    allowedGrades: [3, 4], isUsed: true, studentId: 'sid-arch',
    usedAt: Timestamp.now(), expiresAt: inDays(17), createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'students', 'sid-legacy'), {
    studentId: 'sid-legacy', authUid: 'student-legacy-uid', name: 'قديم',
    teacherId: TEACHER, grade: 3, parentPhone: '01000000004',
    status: 'active', activationCode: 'LEGACY23',
    createdAt: Timestamp.now(), totalScore: 0,
  });
  await setDoc(doc(db, 'codes', 'LEGACY23'), {
    code: 'LEGACY23', teacherId: TEACHER, packageId: 'pkg-30',
    allowedGrades: [3, 4], isUsed: true, studentId: 'sid-legacy',
    usedAt: Timestamp.now(), expiresAt: inDays(17), createdAt: Timestamp.now(),
  });
  // Unused codes from a teacher's batch: one live, one lapsed.
  await setDoc(doc(db, 'codes', 'UNUSED23'), {
    code: 'UNUSED23', teacherId: TEACHER, packageId: 'pkg-30',
    allowedGrades: [3, 4], isUsed: false,
    expiresAt: inDays(5), activationExpiresAt: inDays(2),
    durationDays: 30, createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'codes', 'EXPRD234'), {
    code: 'EXPRD234', teacherId: TEACHER, packageId: 'pkg-30',
    allowedGrades: [3, 4], isUsed: false,
    expiresAt: inDays(-3), activationExpiresAt: inDays(-10),
    durationDays: 30, createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'supportReports', 'report-lim'), {
    summary: 'مشكلة', transcript: [], status: 'new', studentId: null,
    studentName: '', teacherId: TEACHER, raisedByUid: STUDENT_UID,
    raisedByName: 'طالب', createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'attendance', 'sid-lim_lecture-1'), {
    studentId: 'sid-lim', lectureId: LECTURE, teacherId: TEACHER,
    studentName: 'طالب محدود', grade: 3, centerName: 'سنتر',
    createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'studentEnrollments', 'student-lim-uid_teacher-uid'), {
    authUid: 'student-lim-uid', studentId: 'sid-lim', teacherId: TEACHER,
    activationCode: 'USED2345', createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'questions', 'question-lim'), {
    lectureId: LECTURE, studentId: 'sid-lim', teacherId: TEACHER,
    message: 'سؤال', status: 'open', createdAt: Timestamp.now(),
  });
});

const limited = fresh(LIMITED);
const suspended = fresh(SUSPENDED);
const owner = fresh(ADMIN);

// --- what a limited admin may do
await check('limited reads a teacher', getDoc(doc(limited, 'teachers', TEACHER)), true);
await check('limited lists teachers', getDocs(collection(limited, 'teachers')), true);
await check('limited lists packages', getDocs(collection(limited, 'packages')), true);
await check('limited reads own profile', getDoc(doc(limited, 'users', LIMITED)), true);
await check('limited gets a code by exact value to renew it', getDoc(doc(limited, 'codes', 'USED2345')), true);

const newTeacherBatch = writeBatch(limited);
newTeacherBatch.set(doc(limited, 'teachers', 'teacher-by-limited'), {
  name: 'مدرس جديد', email: 'new-teacher@example.com', phone: '0102',
  subject: 'فيزياء', allowedGrades: [3], status: 'active', studentCount: 0,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
});
newTeacherBatch.set(doc(limited, 'users', 'teacher-by-limited'), {
  role: 'teacher', name: 'مدرس جديد', email: 'new-teacher@example.com',
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
});
await check('limited adds a teacher (teacher + teacher profile)', newTeacherBatch.commit(), true);

await check('limited archives a teacher', updateDoc(doc(limited, 'teachers', 'teacher-by-limited'), {
  status: 'archived', archivedAt: serverTimestamp(), archivedBy: LIMITED,
  updatedAt: serverTimestamp(),
}), true);
await check('limited restores an archived teacher', updateDoc(doc(limited, 'teachers', 'teacher-by-limited'), {
  status: 'active', archivedAt: null, archivedBy: null,
  updatedAt: serverTimestamp(),
}), true);

await check('limited creates a package', addDoc(collection(limited, 'packages'), {
  name: 'باقة المساعد', codeCount: 50, durationDays: 30, price: 100,
  createdAt: serverTimestamp(), createdBy: LIMITED,
}), true);

const generatedCode = (code, batchId) => ({
  code, ...(batchId ? { batchId } : {}), teacherId: TEACHER,
  teacherName: 'مدرس', packageId: 'pkg-30', allowedGrades: [3, 4],
  isUsed: false, expiresAt: inDays(37), activationExpiresAt: inDays(7),
  durationDays: 30, createdAt: serverTimestamp(),
});
const batchOf = (db, batchId, codes, createdBy = LIMITED) => {
  const batch = writeBatch(db);
  batch.set(doc(db, 'codeBatches', batchId), {
    createdBy, teacherId: TEACHER, packageId: 'pkg-30',
    count: codes.length, codes, createdAt: serverTimestamp(),
  });
  for (const code of codes) batch.set(doc(db, 'codes', code), generatedCode(code, batchId));
  return batch.commit();
};
await check('limited generates a full batch of codes', batchOf(limited, 'batch-lim-1', ['BATCH234', 'BATCH235']), true);
await check('limited reads own batch manifest', getDoc(doc(limited, 'codeBatches', 'batch-lim-1')), true);

// Renewal by code: an unused teacher code, then a lapsed one.
await check('limited renews an unused teacher code by a month', updateDoc(doc(limited, 'codes', 'UNUSED23'), {
  expiresAt: inDays(35), activationExpiresAt: inDays(32),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
}), true);
await check('limited renews a lapsed teacher code by a month', updateDoc(doc(limited, 'codes', 'EXPRD234'), {
  expiresAt: inDays(30), activationExpiresAt: inDays(30),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
}), true);
// Renewal by code: a used student code moves only the plan end date,
// without the limited admin ever reading the student record.
await check('limited renews a student by code, blind', updateDoc(doc(limited, 'students', 'sid-lim'), {
  subscriptionEndsAt: inDays(40),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
  lastLimitedRenewalCode: 'USED2345',
}), true);

// --- student data stays closed
await check('limited cannot read a student', getDoc(doc(limited, 'students', 'sid-lim')), false);
await check('limited cannot list students', getDocs(collection(limited, 'students')), false);
await check('limited cannot read private contact', getDoc(doc(limited, 'students', 'sid-lim', 'private', 'contact')), false);
await check('limited cannot read progress', getDoc(doc(limited, 'students', SID1, 'progress', LECTURE3)), false);
await check('limited cannot read a submission', getDoc(doc(limited, 'submissions', 'sub-1')), false);
await check('limited cannot list submissions', getDocs(collection(limited, 'submissions')), false);
await check('limited cannot read attendance', getDoc(doc(limited, 'attendance', 'sid-lim_lecture-1')), false);
await check('limited cannot list attendance', getDocs(collection(limited, 'attendance')), false);
await check('limited cannot read support reports', getDoc(doc(limited, 'supportReports', 'report-lim')), false);
await check('limited cannot list support reports', getDocs(collection(limited, 'supportReports')), false);
await check('limited cannot read enrollments', getDoc(doc(limited, 'studentEnrollments', 'student-lim-uid_teacher-uid')), false);
await check('limited cannot read student questions', getDoc(doc(limited, 'questions', 'question-lim')), false);
await check('limited cannot read lectures', getDoc(doc(limited, 'lectures', LECTURE)), false);
await check('limited cannot read quizzes', getDoc(doc(limited, 'quizzes', QUIZ)), false);
await check('limited cannot list codes (used codes are sign-in secrets)', getDocs(collection(limited, 'codes')), false);
await check('limited cannot list user profiles', getDocs(collection(limited, 'users')), false);
await check('limited cannot list admin codes', getDocs(collection(limited, 'adminCodes')), false);
await check('limited cannot list batch manifests', getDocs(collection(limited, 'codeBatches')), false);

// --- no single code, however it is dressed up
await check('limited cannot generate a single code', setDoc(doc(limited, 'codes', 'SINGLE23'), generatedCode('SINGLE23')), false);
await check('limited cannot declare a batch of one', batchOf(limited, 'batch-lim-single', ['SNGL2345']), false);
const fakeSecond = writeBatch(limited);
fakeSecond.set(doc(limited, 'codeBatches', 'batch-lim-fake'), {
  createdBy: LIMITED, teacherId: TEACHER, packageId: 'pkg-30',
  count: 2, codes: ['FAKE2345', 'FAKE2346'], createdAt: serverTimestamp(),
});
fakeSecond.set(doc(limited, 'codes', 'FAKE2345'), generatedCode('FAKE2345', 'batch-lim-fake'));
await check('limited cannot declare a second code that is never created', fakeSecond.commit(), false);
const oldSecond = writeBatch(limited);
oldSecond.set(doc(limited, 'codeBatches', 'batch-lim-old'), {
  createdBy: LIMITED, teacherId: TEACHER, packageId: 'pkg-30',
  count: 2, codes: ['NEWCD234', 'BATCH234'], createdAt: serverTimestamp(),
});
oldSecond.set(doc(limited, 'codes', 'NEWCD234'), generatedCode('NEWCD234', 'batch-lim-old'));
await check('limited cannot borrow an earlier code as the second of a batch', oldSecond.commit(), false);
await check('limited cannot set a teacher default package (single-code path)',
  updateDoc(doc(limited, 'teachers', TEACHER), { defaultPackageId: 'pkg-30' }), false);
// A generated code colliding with an admin login code is refused by the
// generation client (and the reverse direction by validAdminCodeCreate
// below); a per-code exists() here would blow the rules access budget on
// a 200-code chunk, so there is deliberately no such rule check.

// --- no admin minting, no self-service
await check('limited cannot create an admin profile',
  setDoc(doc(limited, 'users', 'evil-admin'), { role: 'admin', name: 'شرير' }), false);
await check('limited cannot create a limited admin profile',
  setDoc(doc(limited, 'users', 'evil-limited'), { role: 'limitedAdmin', name: 'شرير', status: 'active' }), false);
await check('limited cannot create an admin login code',
  setDoc(doc(limited, 'adminCodes', 'EVIL2345'), {
    adminId: 'evil-limited', loginEmail: 'limited_evil@madarek.com',
    createdAt: serverTimestamp(), createdBy: LIMITED,
  }), false);
await check('limited cannot suspend another admin',
  updateDoc(doc(limited, 'users', SUSPENDED), { status: 'active' }), false);
await check('limited cannot change own status',
  updateDoc(doc(limited, 'users', LIMITED), { status: 'active', name: 'أنا الأونر' }), false);
await check('limited cannot delete own profile',
  deleteDoc(doc(limited, 'users', LIMITED)), false);
const smuggledTeacher = writeBatch(limited);
smuggledTeacher.set(doc(limited, 'teachers', 'teacher-smuggled'), {
  name: 'مدرس', email: 'smuggled@example.com', phone: '0103', subject: '',
  allowedGrades: [3], status: 'active', studentCount: 0,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
});
smuggledTeacher.set(doc(limited, 'users', 'teacher-smuggled'), {
  role: 'limitedAdmin', name: 'مدرس', email: 'smuggled@example.com',
  status: 'active', createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
});
await check('limited cannot smuggle an admin role in with a teacher', smuggledTeacher.commit(), false);

// --- teacher/package edits stay with the owner
await check('limited cannot edit a teacher',
  updateDoc(doc(limited, 'teachers', TEACHER), { name: 'اسم جديد' }), false);
await check('limited cannot delete a teacher',
  deleteDoc(doc(limited, 'teachers', TEACHER2)), false);
await check('limited cannot delete a package',
  deleteDoc(doc(limited, 'packages', 'pkg-30')), false);
await check('limited cannot edit a package',
  updateDoc(doc(limited, 'packages', 'pkg-30'), { price: 1 }), false);

// --- renewal cannot be abused
await check('limited renewal cannot shorten a plan', updateDoc(doc(limited, 'students', 'sid-lim'), {
  subscriptionEndsAt: inDays(20),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
  lastLimitedRenewalCode: 'USED2345',
}), false);
await check('limited renewal cannot stretch a plan by more than a month', updateDoc(doc(limited, 'students', 'sid-lim'), {
  subscriptionEndsAt: inDays(200),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
  lastLimitedRenewalCode: 'USED2345',
}), false);
await check('limited renewal needs the student\'s own code', updateDoc(doc(limited, 'students', 'sid-lim'), {
  subscriptionEndsAt: inDays(70),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
  lastLimitedRenewalCode: 'ARCH2345',
}), false);
await check('limited cannot renew an archived student', updateDoc(doc(limited, 'students', 'sid-arch'), {
  subscriptionEndsAt: inDays(40),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
  lastLimitedRenewalCode: 'ARCH2345',
}), false);
await check('limited cannot stamp an end date on a legacy student', updateDoc(doc(limited, 'students', 'sid-legacy'), {
  subscriptionEndsAt: inDays(30),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
  lastLimitedRenewalCode: 'LEGACY23',
}), false);
await check('limited cannot touch any other student field', updateDoc(doc(limited, 'students', 'sid-lim'), {
  name: 'اسم جديد',
}), false);
await check('limited cannot renew a used code as a teacher code', updateDoc(doc(limited, 'codes', 'USED2345'), {
  expiresAt: inDays(60),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
}), false);
await check('limited code renewal cannot move the teacher', updateDoc(doc(limited, 'codes', 'UNUSED23'), {
  expiresAt: inDays(65), activationExpiresAt: inDays(62), teacherId: TEACHER2,
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
}), false);
await check('limited code renewal cannot stretch by more than a month', updateDoc(doc(limited, 'codes', 'UNUSED23'), {
  expiresAt: inDays(200), activationExpiresAt: inDays(200),
  lastLimitedRenewalBy: LIMITED, lastLimitedRenewalAt: serverTimestamp(),
}), false);

// --- a suspended admin is refused everywhere
await check('suspended cannot read teachers', getDoc(doc(suspended, 'teachers', TEACHER)), false);
await check('suspended cannot list packages', getDocs(collection(suspended, 'packages')), false);
await check('suspended cannot create a package', addDoc(collection(suspended, 'packages'), {
  name: 'باقة موقوف', codeCount: 10, durationDays: 30, price: 10,
  createdAt: serverTimestamp(), createdBy: SUSPENDED,
}), false);
await check('suspended cannot generate a batch', batchOf(suspended, 'batch-suspended', ['SUSP2345', 'SUSP2346'], SUSPENDED), false);
await check('suspended cannot archive a teacher', updateDoc(doc(suspended, 'teachers', TEACHER), {
  status: 'archived', archivedAt: serverTimestamp(), archivedBy: SUSPENDED,
  updatedAt: serverTimestamp(),
}), false);
await check('suspended cannot renew a student by code', updateDoc(doc(suspended, 'students', 'sid-lim'), {
  subscriptionEndsAt: inDays(70),
  lastLimitedRenewalBy: SUSPENDED, lastLimitedRenewalAt: serverTimestamp(),
  lastLimitedRenewalCode: 'USED2345',
}), false);
await check('suspended cannot renew a teacher code', updateDoc(doc(suspended, 'codes', 'UNUSED23'), {
  expiresAt: inDays(65), activationExpiresAt: inDays(62),
  lastLimitedRenewalBy: SUSPENDED, lastLimitedRenewalAt: serverTimestamp(),
}), false);
await check('suspended cannot file a support report', addDoc(collection(suspended, 'supportReports'), {
  summary: 'أنا موقوف', transcript: [], status: 'new', studentId: null,
  studentName: '', teacherId: TEACHER, raisedByUid: SUSPENDED,
  raisedByName: 'موقوف', createdAt: serverTimestamp(),
}), false);
await check('suspended cannot un-suspend themselves',
  updateDoc(doc(suspended, 'users', SUSPENDED), { status: 'active' }), false);

// --- the owner keeps everything, and creates/suspends limited admins
await check('owner still reads a student', getDoc(doc(owner, 'students', 'sid-lim')), true);
await check('owner still generates a single code',
  setDoc(doc(owner, 'codes', 'ZQXW2345'), generatedCode('ZQXW2345')), true);
const ownerAdminBatch = writeBatch(owner);
ownerAdminBatch.set(doc(owner, 'users', 'limited-by-owner'), {
  role: 'limitedAdmin', name: 'مساعد جديد', status: 'active',
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(), createdBy: ADMIN,
});
ownerAdminBatch.set(doc(owner, 'adminCodes', 'NEWADMN2'), {
  adminId: 'limited-by-owner', loginEmail: 'limited_new@madarek.com',
  createdAt: serverTimestamp(), createdBy: ADMIN,
});
await check('owner creates a limited admin by name and code', ownerAdminBatch.commit(), true);
await check('anon resolves an admin login code by exact value',
  getDoc(doc(anon(), 'adminCodes', 'NEWADMN2')), true);
await check('anon cannot list admin codes',
  getDocs(collection(anon(), 'adminCodes')), false);
await check('owner lists user profiles to see limited admins',
  getDocs(query(collection(owner, 'users'), where('role', '==', 'limitedAdmin'))), true);
await check('owner suspends a limited admin',
  updateDoc(doc(owner, 'users', 'limited-by-owner'), {
    status: 'suspended', suspendedAt: serverTimestamp(), suspendedBy: ADMIN,
    updatedAt: serverTimestamp(),
  }), true);
await check('a freshly suspended admin is refused at once',
  getDoc(doc(fresh('limited-by-owner'), 'teachers', TEACHER)), false);
await check('owner restores a limited admin',
  updateDoc(doc(owner, 'users', 'limited-by-owner'), {
    status: 'active', suspendedAt: null, suspendedBy: null,
    updatedAt: serverTimestamp(),
  }), true);
await check('a restored admin works again',
  getDoc(doc(fresh('limited-by-owner'), 'teachers', TEACHER)), true);
const collidingAdminCode = writeBatch(owner);
collidingAdminCode.set(doc(owner, 'users', 'limited-collide'), {
  role: 'limitedAdmin', name: 'متصادم', status: 'active',
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(), createdBy: ADMIN,
});
collidingAdminCode.set(doc(owner, 'adminCodes', 'USED2345'), {
  adminId: 'limited-collide', loginEmail: 'limited_collide@madarek.com',
  createdAt: serverTimestamp(), createdBy: ADMIN,
});
await check('owner cannot create an admin code colliding with a student code',
  collidingAdminCode.commit(), false);
// Permissions are fixed in the rules, never stored on the account: no
// permissions field may be created or added later, even by the owner.
await check('owner cannot create a limited admin with a permissions field',
  setDoc(doc(owner, 'users', 'limited-with-perms'), {
    role: 'limitedAdmin', name: 'بصلاحيات', status: 'active',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    createdBy: ADMIN, permissions: { students: true },
  }), false);
await check('owner cannot add a permissions field to a limited admin',
  updateDoc(doc(owner, 'users', 'limited-by-owner'), {
    permissions: { students: true }, updatedAt: serverTimestamp(),
  }), false);
await check('owner cannot rename a limited admin (suspend/restore only)',
  updateDoc(doc(owner, 'users', 'limited-by-owner'), {
    name: 'اسم تاني', updatedAt: serverTimestamp(),
  }), false);
await check('teacher cannot create a limited admin',
  setDoc(doc(fresh(TEACHER), 'users', 'evil-by-teacher'), {
    role: 'limitedAdmin', name: 'شرير', status: 'active',
  }), false);
await check('student cannot create an admin login code',
  setDoc(doc(fresh(STUDENT_UID), 'adminCodes', 'EVIL2346'), {
    adminId: STUDENT_UID, loginEmail: 'limited_evil@madarek.com',
    createdAt: serverTimestamp(), createdBy: STUDENT_UID,
  }), false);

// ---------------------------------------------------------------------- report
const failures = results.filter(([status]) => status === 'FAIL');
for (const [status, name] of results) console.log(`${status}  ${name}`);
console.log(`\n${results.length - failures.length}/${results.length} passed`);
await testEnv.cleanup();
process.exit(failures.length ? 1 : 0);
