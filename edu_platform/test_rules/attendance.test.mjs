// Attendance rules: a student records themselves present only after
// really watching 90% of the lecture (stored real watchedPercent >=
// 0.90, the practical 100%), with name, grade and center name. The
// teacher reads their own students' attendance and nobody else's.
// Local emulator only; never the real project.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc,
  setDoc,
  getDoc,
  deleteDoc,
  collection,
  query,
  where,
  getDocs,
  serverTimestamp,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const TEACHER2 = 'teacher2-uid';
const LECTURE = 'lecture-1';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  for (const [uid, name] of [[TEACHER, 'مدرس'], [TEACHER2, 'مدرس آخر']]) {
    await setDoc(doc(db, 'users', uid), { role: 'teacher', name });
    await setDoc(doc(db, 'teachers', uid), {
      name,
      allowedGrades: [3],
      status: 'active',
    });
  }
  await setDoc(doc(db, 'lectures', LECTURE), {
    title: 'محاضرة',
    teacherId: TEACHER,
    grade: 3,
    sequence: 1,
    videoUrl: '',
  });
  // sid-1 really watched 92%; sid-2 stopped at 89% (quiz open, attendance
  // not); sid-3 is exactly at the 90% line.
  for (const [uid, sid, watched] of [
    ['uid-1', 'sid-1', 0.92],
    ['uid-2', 'sid-2', 0.89],
    ['uid-3', 'sid-3', 0.9],
  ]) {
    await setDoc(doc(db, 'users', uid), { role: 'student', studentId: sid, name: 'طالب' });
    await setDoc(doc(db, 'students', sid), {
      studentId: sid,
      authUid: uid,
      name: 'طالب',
      teacherId: TEACHER,
      grade: 3,
      parentPhone: '0100000000',
      status: 'active',
    });
    await setDoc(doc(db, 'students', sid, 'progress', LECTURE), {
      studentId: sid,
      lectureId: LECTURE,
      watchedPercent: watched,
      lastPositionSeconds: Math.round(watched * 100),
      durationSeconds: 100,
      completed: watched >= 0.8,
    });
  }
});

const record = (sid) => ({
  studentId: sid,
  lectureId: LECTURE,
  teacherId: TEACHER,
  studentName: 'أحمد محمد',
  grade: 3,
  centerName: 'سنتر النور',
  createdAt: serverTimestamp(),
});

let failures = 0;
async function check(label, promise) {
  try {
    await promise;
    console.log(`OK ${label}`);
  } catch (error) {
    failures++;
    console.log(`FAIL ${label}: ${error.message}`);
  }
}

const student1 = testEnv.authenticatedContext('uid-1').firestore();
const student2 = testEnv.authenticatedContext('uid-2').firestore();
const teacher = testEnv.authenticatedContext(TEACHER).firestore();
const teacher2 = testEnv.authenticatedContext(TEACHER2).firestore();

// Past 90% really watched: recording attendance succeeds.
await check(
  'student at 92% records attendance',
  assertSucceeds(setDoc(doc(student1, 'attendance', `sid-1_${LECTURE}`), record('sid-1'))),
);
// Correcting the same record (same document) also succeeds.
await check(
  'student corrects their own record',
  assertSucceeds(
    setDoc(doc(student1, 'attendance', `sid-1_${LECTURE}`), {
      ...record('sid-1'),
      centerName: 'سنتر تاني',
    }),
  ),
);
// Exactly 90% is the line: attendance opens.
const student3 = testEnv.authenticatedContext('uid-3').firestore();
await check(
  'student at exactly 90% records attendance',
  assertSucceeds(setDoc(doc(student3, 'attendance', `sid-3_${LECTURE}`), record('sid-3'))),
);
// Stopped at 89%: the form may be hidden, but the rules refuse anyway.
await check(
  'student at 89% cannot record attendance',
  assertFails(setDoc(doc(student2, 'attendance', `sid-2_${LECTURE}`), record('sid-2'))),
);
// Nobody records attendance for someone else.
await check(
  'student cannot record for another student',
  assertFails(setDoc(doc(student2, 'attendance', `sid-1_${LECTURE}`), record('sid-1'))),
);
// The teacher reads their students' attendance; another teacher cannot.
await check(
  'teacher lists attendance for their lecture',
  assertSucceeds(
    getDocs(
      query(
        collection(teacher, 'attendance'),
        where('teacherId', '==', TEACHER),
        where('lectureId', '==', LECTURE),
      ),
    ),
  ),
);
await check(
  'other teacher cannot read the record',
  assertFails(getDoc(doc(teacher2, 'attendance', `sid-1_${LECTURE}`))),
);
// Attendance is never deleted by the student or the teacher.
await check(
  'student cannot delete attendance',
  assertFails(deleteDoc(doc(student1, 'attendance', `sid-1_${LECTURE}`))),
);
await check(
  'teacher cannot delete attendance',
  assertFails(deleteDoc(doc(teacher, 'attendance', `sid-1_${LECTURE}`))),
);

await testEnv.cleanup();
if (failures > 0) {
  console.log(`${failures} attendance rules checks failed`);
  process.exit(1);
}
console.log('All attendance rules checks passed');
