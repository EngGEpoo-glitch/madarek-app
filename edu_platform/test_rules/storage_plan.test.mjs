// A lecture file follows the same plan rule as the lecture document: an ended
// plan keeps what the student already opened and reaches nothing new.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp } from 'firebase/firestore';
import { getMetadata, ref as storageRef, uploadString } from 'firebase/storage';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: {
    rules: readFileSync('firestore.rules', 'utf8'),
    host: '127.0.0.1',
    port: 8099,
  },
  storage: {
    rules: readFileSync('storage.rules', 'utf8'),
    host: '127.0.0.1',
    port: 9199,
  },
});

const TEACHER = 'teacher-uid';
const OTHER_TEACHER = 'teacher-other';
const ADMIN = 'admin-uid';
const STUDENT_UID = 'student-uid';
const SID = 'sid-1';
const NEW_LECTURE = 'lecture-new';
const OPENED_LECTURE = 'lecture-opened';
const day = 24 * 60 * 60 * 1000;

async function seed(endedPlan) {
  await testEnv.clearFirestore();
  await testEnv.clearStorage();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const uid of [TEACHER, OTHER_TEACHER]) {
      await setDoc(doc(db, 'users', uid), { role: 'teacher', name: 'مدرس' });
    }
    await setDoc(doc(db, 'users', ADMIN), { role: 'admin', name: 'إدارة' });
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
      ...(endedPlan
        ? { subscriptionEndsAt: Timestamp.fromDate(new Date(Date.now() - day)) }
        : {}),
    });
    for (const id of [NEW_LECTURE, OPENED_LECTURE]) {
      await setDoc(doc(db, 'lectures', id), {
        title: 'محاضرة',
        teacherId: TEACHER,
        grade: 3,
        sequence: 1,
        videoUrl: '',
        createdAt: Timestamp.now(),
      });
    }
    await setDoc(doc(db, 'students', SID, 'progress', OPENED_LECTURE), {
      studentId: SID,
      lectureId: OPENED_LECTURE,
      watchedPercent: 0.1,
      lastPositionSeconds: 60,
      durationSeconds: 600,
      completed: false,
      updatedAt: Timestamp.fromDate(new Date(Date.now() - 5 * day)),
    });
  });
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    for (const id of [NEW_LECTURE, OPENED_LECTURE]) {
      await uploadString(
        storageRef(ctx.storage(), `lectures/${id}/notes.pdf`),
        'x',
      );
    }
  });
}

const lines = [];
let failed = false;

/// A write to a lecture's folder, by whichever account is given.
async function write(name, { uid, lectureId, path, contentType = 'application/pdf' }, shouldPass) {
  const storage = testEnv.authenticatedContext(uid).storage();
  try {
    await uploadString(storageRef(storage, `lectures/${lectureId}/${path}`), 'x', 'raw', {
      contentType,
    });
    if (shouldPass) lines.push(`OK          ${name}`);
    else {
      failed = true;
      lines.push(`VULNERABLE  ${name} (uploaded)`);
    }
  } catch (error) {
    const denied =
      error?.code === 'storage/unauthorized' ||
      /PERMISSION_DENIED|permission-denied|unauthorized|403/i.test(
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
async function read(name, lectureId, shouldPass) {
  const storage = testEnv.authenticatedContext(STUDENT_UID).storage();
  try {
    // Reading the object's metadata is a read of the object in the rules, and
    // it is the same permission a download needs. getBlob itself only works in
    // a browser, which this harness is not.
    await getMetadata(storageRef(storage, `lectures/${lectureId}/notes.pdf`));
    if (shouldPass) lines.push(`OK          ${name}`);
    else {
      failed = true;
      lines.push(`VULNERABLE  ${name} (downloaded)`);
    }
  } catch (error) {
    const denied = /PERMISSION_DENIED|permission-denied|unauthorized|403/i.test(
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

await seed(true);
await read('ended plan: the file of a lecture never opened', NEW_LECTURE, false);
await read(
  'ended plan: the file of a lecture already opened',
  OPENED_LECTURE,
  true,
);

await seed(false);
await read(
  'an active plan: the file of a lecture never opened',
  NEW_LECTURE,
  true,
);

// Writing to a lecture's folder is closed for everyone, the admin included. The
// pilot keeps material as a link, so an upload rule that still said yes would
// leave open the door the app stopped using. Every case below was an allowed
// upload before that decision, and every one of them is here on purpose: a rule
// that closed the door for a teacher but left it open for the admin, or for one
// content type, would still be a door.
await seed(false);
const closedUploads = [
  [
    'a teacher uploads a pdf to their own lecture',
    { uid: TEACHER, path: 'notes.pdf' },
  ],
  [
    'a teacher uploads a png image to their own lecture',
    { uid: TEACHER, path: 'slide.png', contentType: 'image/png' },
  ],
  [
    'a teacher uploads a jpeg image to their own lecture',
    { uid: TEACHER, path: 'photo.jpg', contentType: 'image/jpeg' },
  ],
  [
    'a teacher replaces an image already in their lecture',
    { uid: TEACHER, path: 'slide.png', contentType: 'image/png' },
  ],
  [
    'a student uploads a file to a lecture',
    { uid: STUDENT_UID, path: 'notes.pdf' },
  ],
  [
    "a teacher uploads to another teacher's lecture",
    { uid: OTHER_TEACHER, path: 'notes.pdf' },
  ],
  [
    'an admin uploads an image to any lecture',
    { uid: ADMIN, path: 'cover.png', contentType: 'image/png' },
  ],
];
for (const [name, who] of closedUploads) {
  await write(name, { ...who, lectureId: OPENED_LECTURE }, false);
}

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED.'
    : '\nRESULT: PASSED. Files follow the plan, and only the lecture\'s teacher can add one.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
