// A lecture's material is a link to a file the teacher already keeps elsewhere,
// so a pilot needs no Storage at all. Only the hosts the share buttons produce
// are accepted, and the record must never become a way to attach something else
// to the lecture.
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
// The pilot keeps material as a link, so the upload shape is gone from the
// rules as well as from the app: a modified client must not be able to write a
// file document the app no longer offers to create.
await check('an uploaded file document, which the pilot no longer takes', TEACHER, upload(), false);

// The hosts the share buttons actually produce.
for (const url of [
  'https://drive.google.com/file/d/abc/view?usp=sharing',
  'https://docs.google.com/document/d/abc/edit',
  'https://youtu.be/abc',
  'https://www.youtube.com/watch?v=abc',
  'https://m.youtube.com/watch?v=abc',
  'https://youtube.com/watch?v=abc',
]) {
  await check(`a link to ${url.split('/')[2]}`, TEACHER, link(url), true);
}

// Anything else is not lecture material, and a lookalike host is not a host.
for (const url of [
  'https://evil.example/file/d/abc/view',
  'https://drive.google.com.evil.example/file/d/abc/view',
  'https://evil.example/redirect?to=https://drive.google.com/x',
  'https://youtu.be.evil.example/abc',
]) {
  await check(`a link to ${url.split('/')[2]}`, TEACHER, link(url), false);
}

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
    : '\nRESULT: PASSED. Material is a link to one of the allowed hosts, and nothing else.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
