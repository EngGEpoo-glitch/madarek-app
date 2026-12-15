// Regression test for the watch-time bypass: the clock is measured with a
// durationSeconds the client sends, so shrinking it collapses the check.
// Run inside edu_platform/test_rules with the Firestore emulator:
//   npx firebase emulators:exec --only firestore --project madarek-rules-test 'node progress_duration_bypass.test.mjs'
// Expected after the fix: every line says "OK (denied)". Today: two say VULNERABLE.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, serverTimestamp, Timestamp } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid', STUDENT = 'student-uid', SID = 'sid-1';
const L1 = 'lecture-1', L3 = 'lecture-3', L4 = 'lecture-4';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', TEACHER), { role: 'teacher' });
  await setDoc(doc(db, 'teachers', TEACHER), { name: 'مدرس', allowedGrades: [3], status: 'active' });
  await setDoc(doc(db, 'users', STUDENT), { role: 'student', studentId: SID });
  await setDoc(doc(db, 'students', SID), {
    studentId: SID, authUid: STUDENT, name: 'طالب', teacherId: TEACHER,
    grade: 3, parentPhone: '0100000000', status: 'active',
    activationCode: 'CODE1234', totalScore: 0,
  });
  for (const [id, seq, prev] of [[L1, 1, null], [L3, 1, null], [L4, 1, null]]) {
    await setDoc(doc(db, 'lectures', id), {
      title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: seq,
      ...(prev ? { previousLectureId: prev } : {}), videoUrl: '',
    });
  }
  // One real minute of watching on L1, written by the server.
  await setDoc(doc(db, 'students', SID, 'progress', L1), {
    studentId: SID, lectureId: L1, watchedPercent: 0.0, lastPositionSeconds: 0,
    durationSeconds: 600, completed: false,
    updatedAt: Timestamp.fromDate(new Date(Date.now() - 60 * 1000)),
  });
});

const db = testEnv.authenticatedContext(STUDENT).firestore();
const out = [];
async function probe(name, fn) {
  try { await fn(); out.push(`VULNERABLE  ${name}`); }
  catch (e) {
    const denied = /PERMISSION_DENIED|permission-denied/i.test(String(e?.message ?? e));
    out.push(`${denied ? 'OK (denied)' : 'BROKEN'}  ${name}`);
  }
}

await probe('create a fresh progress doc that claims a 1-second lecture is fully watched', () =>
  setDoc(doc(db, 'students', SID, 'progress', L3), {
    studentId: SID, lectureId: L3, watchedPercent: 1.0, lastPositionSeconds: 1,
    durationSeconds: 1, completed: true, updatedAt: serverTimestamp(),
  }));

await probe('update a 600-second doc to 100% by shrinking duration to 1 second', () =>
  setDoc(doc(db, 'students', SID, 'progress', L1), {
    studentId: SID, lectureId: L1, watchedPercent: 1.0, lastPositionSeconds: 1,
    durationSeconds: 1, completed: true, updatedAt: serverTimestamp(),
  }));

await probe('control: same claim with an honest 600-second duration must stay refused', () =>
  setDoc(doc(db, 'students', SID, 'progress', L4), {
    studentId: SID, lectureId: L4, watchedPercent: 1.0, lastPositionSeconds: 600,
    durationSeconds: 600, completed: true, updatedAt: serverTimestamp(),
  }));

console.log(out.join('\n'));
await testEnv.cleanup();
