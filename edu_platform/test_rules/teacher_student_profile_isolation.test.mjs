// The teacher's student profile and lecture tracking read: the student
// document (name, grade, parent phone), the progress and XP subcollections,
// the student's submissions and attendance, the teacher's own lectures and
// quizzes for the student's grade, and one lecture's quizzes and hand-ins.
// This file proves
// the rules already isolate those reads: the student's own teacher (and the
// admin) can read them, another teacher, another student and a signed-out
// caller cannot. No rules change ships with the profile screen; this test is
// the evidence that none is needed.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  where,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});
const TEACHER = 'teacher-a-uid';
const OTHER_TEACHER = 'teacher-b-uid';
const ADMIN = 'admin-uid';
const STUDENT = 'student-a-uid';
const OTHER_STUDENT = 'student-b-uid';
const SID = 'sid-profile-1';
const OTHER_SID = 'sid-profile-2';
const LECTURE = 'lecture-profile-1';
const SUBMISSION = 'submission-profile-1';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', TEACHER), { role: 'teacher' });
  await setDoc(doc(db, 'users', OTHER_TEACHER), { role: 'teacher' });
  await setDoc(doc(db, 'users', ADMIN), { role: 'admin' });
  await setDoc(doc(db, 'users', STUDENT), { role: 'student', studentId: SID });
  await setDoc(doc(db, 'users', OTHER_STUDENT), { role: 'student', studentId: OTHER_SID });
  await setDoc(doc(db, 'teachers', TEACHER), { name: 'مدرس أ', allowedGrades: [3], status: 'active' });
  await setDoc(doc(db, 'teachers', OTHER_TEACHER), { name: 'مدرس ب', allowedGrades: [3], status: 'active' });
  await setDoc(doc(db, 'students', SID), {
    studentId: SID, authUid: STUDENT, name: 'طالب', teacherId: TEACHER,
    grade: 3, parentPhone: '01001234567', status: 'active',
    activationCode: 'CODE1234', totalScore: 0,
  });
  await setDoc(doc(db, 'students', OTHER_SID), {
    studentId: OTHER_SID, authUid: OTHER_STUDENT, name: 'طالب آخر', teacherId: OTHER_TEACHER,
    grade: 3, parentPhone: '01007654321', status: 'active',
    activationCode: 'CODE5678', totalScore: 0,
  });
  await setDoc(doc(db, 'lectures', LECTURE), {
    title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1,
    previousLectureId: null, videoUrl: '', hasQuiz: true,
  });
  await setDoc(doc(db, 'students', SID, 'progress', LECTURE), {
    studentId: SID, lectureId: LECTURE, watchedPercent: 0.95,
    lastPositionSeconds: 570, durationSeconds: 600, completed: true,
  });
  await setDoc(doc(db, 'students', SID, 'xpAwards', `lecture_${LECTURE}`), {
    studentId: SID, source: 'lecture', sourceId: LECTURE, points: 10,
  });
  await setDoc(doc(db, 'submissions', SUBMISSION), {
    quizId: 'quiz-profile-1', lectureId: LECTURE, studentId: SID,
    teacherId: TEACHER, answers: { q1: 'أ' }, totalScore: 10, score: 8,
  });
  await setDoc(doc(db, 'quizzes', 'quiz-profile-1'), {
    lectureId: LECTURE, teacherId: TEACHER, grade: 3, title: 'كويز',
    type: 'quiz', totalScore: 10, questions: [],
  });
  await setDoc(doc(db, 'attendance', `${SID}_${LECTURE}`), {
    studentId: SID, lectureId: LECTURE, teacherId: TEACHER,
    studentName: 'طالب', grade: 3, centerName: 'سنتر النور',
  });
});

let failed = false;
async function check(name, promise, allowed) {
  try {
    await (allowed ? assertSucceeds : assertFails)(promise);
    console.log(`OK          ${name}`);
  } catch (error) {
    failed = true;
    console.log(`BROKEN      ${name} :: ${String(error?.message ?? error).slice(0, 200)}`);
  }
}

// Every read the profile screen performs, as one caller.
function profileReads(db) {
  return [
    ['student document', () => getDoc(doc(db, 'students', SID))],
    ['progress document', () => getDoc(doc(db, 'students', SID, 'progress', LECTURE))],
    ['progress list', () => getDocs(collection(db, 'students', SID, 'progress'))],
    ['xp awards list', () => getDocs(collection(db, 'students', SID, 'xpAwards'))],
    ['submission document', () => getDoc(doc(db, 'submissions', SUBMISSION))],
    [
      'submissions by student',
      () => getDocs(query(collection(db, 'submissions'), where('studentId', '==', SID), where('teacherId', '==', TEACHER))),
    ],
    [
      'teacher quizzes for the grade',
      () => getDocs(
        query(
          collection(db, 'quizzes'),
          where('teacherId', '==', TEACHER),
          where('grade', '==', 3),
        ),
      ),
    ],
    [
      'lecture quizzes for tracking',
      () => getDocs(
        query(
          collection(db, 'quizzes'),
          where('lectureId', '==', LECTURE),
          where('teacherId', '==', TEACHER),
        ),
      ),
    ],
    [
      'lecture submissions for tracking',
      () => getDocs(
        query(
          collection(db, 'submissions'),
          where('teacherId', '==', TEACHER),
          where('lectureId', '==', LECTURE),
        ),
      ),
    ],
    [
      'student attendance',
      () => getDocs(
        query(
          collection(db, 'attendance'),
          where('teacherId', '==', TEACHER),
          where('studentId', '==', SID),
        ),
      ),
    ],
    [
      'lecture attendance for tracking',
      () => getDocs(
        query(
          collection(db, 'attendance'),
          where('teacherId', '==', TEACHER),
          where('lectureId', '==', LECTURE),
        ),
      ),
    ],
    [
      'teacher lectures for the grade',
      () => getDocs(
        query(
          collection(db, 'lectures'),
          where('teacherId', '==', TEACHER),
          where('grade', '==', 3),
        ),
      ),
    ],
  ];
}

const ownTeacher = testEnv.authenticatedContext(TEACHER).firestore();
for (const [name, read] of profileReads(ownTeacher)) {
  await check(`own teacher reads ${name}`, read(), true);
}

// A submissions query constrained by student alone cannot prove every
// matching document belongs to this teacher, so the rules refuse it even
// for the student's own teacher. That is why the app query also carries
// teacherId.
await check(
  'own teacher submissions query without teacher constraint is refused',
  getDocs(query(collection(ownTeacher, 'submissions'), where('studentId', '==', SID))),
  false,
);

const admin = testEnv.authenticatedContext(ADMIN).firestore();
for (const [name, read] of profileReads(admin)) {
  await check(`admin reads ${name}`, read(), true);
}

// Another teacher gets nothing of this student, including through the list
// queries the profile uses, and cannot list the first teacher's students.
const otherTeacher = testEnv.authenticatedContext(OTHER_TEACHER).firestore();
for (const [name, read] of profileReads(otherTeacher)) {
  await check(`other teacher cannot read ${name}`, read(), false);
}
await check(
  "other teacher cannot list the first teacher's students",
  getDocs(query(collection(otherTeacher, 'students'), where('teacherId', '==', TEACHER))),
  false,
);
await check(
  'other teacher can still list their own students',
  getDocs(query(collection(otherTeacher, 'students'), where('teacherId', '==', OTHER_TEACHER))),
  true,
);

// Another student and a signed-out caller get nothing either.
const otherStudent = testEnv.authenticatedContext(OTHER_STUDENT).firestore();
for (const [name, read] of profileReads(otherStudent)) {
  await check(`other student cannot read ${name}`, read(), false);
}
const signedOut = testEnv.unauthenticatedContext().firestore();
for (const [name, read] of profileReads(signedOut)) {
  await check(`signed-out caller cannot read ${name}`, read(), false);
}

await testEnv.cleanup();
if (failed) process.exit(1);
