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

// ---------------------------------------------------------------------- report
const failures = results.filter(([status]) => status === 'FAIL');
for (const [status, name] of results) console.log(`${status}  ${name}`);
console.log(`\n${results.length - failures.length}/${results.length} passed`);
await testEnv.cleanup();
process.exit(failures.length ? 1 : 0);
