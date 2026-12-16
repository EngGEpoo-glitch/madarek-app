// A lecture's material can be a file the teacher uploaded, or a link to a file
// they already keep elsewhere. The link form exists so a pilot needs no Storage
// at all; it must never become a way to attach something else to the record.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, serverTimestamp, setDoc, Timestamp } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: {
    rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8'),
  },
});

const TEACHER = 'teacher-uid';
const OTHER = 'teacher-other';
const STUDENT_UID = 'student-uid';
const SID = 'sid-1';
const LECTURE = 'lecture-1';

async function seed() {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const uid of [TEACHER, OTHER]) {
      await setDoc(doc(db, 'users', uid), { role: 'teacher', name: 'مدرس' });
      await setDoc(doc(db, 'teachers', uid), {
        name: 'مدرس',
        allowedGrades: [3],
        status: 'active',
      });
    }
    await setDoc(doc(db, 'users', STUDENT_UID), {
      role: 'student',
      name: 'طالب',
      studentId: SID,
    });
    await setDoc(doc(db, 'students', SID), {
      studentId: SID,
      authUid: STUDENT_UID,
      name: 'طالب',
      teacherId: TEACHER,
      grade: 3,
      parentPhone: '0100000000',
      status: 'active',
      activationCode: 'CODE1234',
      createdAt: Timestamp.now(),
      totalScore: 0,
    });
    await setDoc(doc(db, 'lectures', LECTURE), {
      title: 'محاضرة',
      teacherId: TEACHER,
      grade: 3,
      sequence: 1,
      videoUrl: '',
      createdAt: Timestamp.now(),
    });
  });
}

const lines = [];
let failed = false;
async function check(name, uid, payload, shouldPass) {
  await seed();
  const db = testEnv.authenticatedContext(uid).firestore();
  try {
    await setDoc(doc(db, 'lectures', LECTURE, 'files', 'file-1'), payload);
    if (shouldPass) lines.push(`OK          ${name}`);
    else {
      failed = true;
      lines.push(`VULNERABLE  ${name} (the rules allowed it)`);
    }
  } catch (error) {
    const denied = /PERMISSION_DENIED|permission-denied|insufficient/i.test(
      String(error?.message ?? error),
    );
    if (!shouldPass && denied) lines.push(`OK          ${name} (refused)`);
    else {
      failed = true;
      lines.push(
        `BROKEN      ${name} :: ${String(error?.message ?? error).slice(0, 160)}`,
      );
    }
  }
}

const link = (url = 'https://drive.google.com/file/d/abc/view') => ({
  name: 'ملزمة.pdf',
  url,
  createdAt: serverTimestamp(),
});

const upload = () => ({
  name: 'ملزمة.pdf',
  size: 1024,
  storagePath: `lectures/${LECTURE}/notes.pdf`,
  createdAt: serverTimestamp(),
});

await check('a teacher adds a Drive link to their lecture', TEACHER, link(), true);
await check('a teacher still adds an uploaded file', TEACHER, upload(), true);

await check(
  'a link that is not https',
  TEACHER,
  link('http://drive.google.com/file/d/abc/view'),
  false,
);
await check(
  'a link carrying a storagePath as well',
  TEACHER,
  { ...link(), storagePath: `lectures/${LECTURE}/notes.pdf` },
  false,
);
await check(
  'a link with an extra field riding along',
  TEACHER,
  { ...link(), studentId: SID },
  false,
);
await check(
  'an empty link',
  TEACHER,
  { name: 'ملزمة.pdf', url: '', createdAt: serverTimestamp() },
  false,
);
await check('another teacher adding a link', OTHER, link(), false);
await check('a student adding a link', STUDENT_UID, link(), false);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. Material is either an uploaded file or a plain https link.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
