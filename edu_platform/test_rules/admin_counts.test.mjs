// The admin dashboard shows how many students each teacher has. The number is
// counted from the students themselves, so the query has to be allowed for the
// admin and refused for anyone counting somebody else's students.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc,
  setDoc,
  collection,
  query,
  where,
  getCountFromServer,
} from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const ADMIN = 'admin-uid';
const TEACHER = 'teacher-uid';
const TEACHER2 = 'teacher2-uid';

await testEnv.clearFirestore();
await testEnv.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'admin' });
  for (const [uid, name] of [[TEACHER, 'مدرس'], [TEACHER2, 'مدرس ٢']]) {
    await setDoc(doc(db, 'users', uid), { role: 'teacher', name });
    await setDoc(doc(db, 'teachers', uid), { name, allowedGrades: [3], status: 'active' });
  }
  for (const [sid, teacher] of [
    ['sid-1', TEACHER],
    ['sid-2', TEACHER],
    ['sid-3', TEACHER2],
  ]) {
    await setDoc(doc(db, 'students', sid), {
      studentId: sid, authUid: `uid-${sid}`, name: 'طالب', teacherId: teacher,
      grade: 3, parentPhone: '0100', status: 'active',
      activationCode: 'CODE1234', totalScore: 0,
    });
  }
});

const count = (db, teacherId) =>
  getCountFromServer(
    query(collection(db, 'students'), where('teacherId', '==', teacherId)),
  );

const lines = [];
let failed = false;
async function check(name, makePromise, expected) {
  try {
    const snapshot = await makePromise();
    const got = snapshot.data().count;
    if (got === expected) lines.push(`OK          ${name} (${got})`);
    else {
      failed = true;
      lines.push(`WRONG       ${name}: counted ${got}, expected ${expected}`);
    }
  } catch (error) {
    const message = String(error?.message ?? error);
    if (expected === null) {
      lines.push(`OK          ${name} (refused)`);
      return;
    }
    failed = true;
    const refused = /PERMISSION_DENIED|permission-denied|insufficient/i.test(message);
    lines.push(
      refused
        ? `VULNERABLE  ${name} (the rules refused a legitimate count)`
        : `BROKEN      ${name} :: ${message.slice(0, 140)}`,
    );
  }
}

await check(
  'the admin counts a teacher students',
  () => count(testEnv.authenticatedContext(ADMIN).firestore(), TEACHER),
  2,
);
await check(
  'a teacher counts their own students',
  () => count(testEnv.authenticatedContext(TEACHER).firestore(), TEACHER),
  2,
);
await check(
  'another teacher cannot count them',
  () => count(testEnv.authenticatedContext(TEACHER2).firestore(), TEACHER),
  null,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the lines above.'
    : '\nRESULT: PASSED. The count follows the same permission as the records.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
