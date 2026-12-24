// Watching is measured against the clock. This file proves the two halves of
// that in isolation, with its own documents, so a refusal cannot come from some
// other rule: ten minutes of a ten-minute lecture may be claimed, and claiming
// the rest of it one second later may not.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, serverTimestamp, Timestamp } from 'firebase/firestore';

const testEnv = await initializeTestEnvironment({
  projectId: 'madarek-rules-test',
  firestore: { rules: readFileSync(process.env.RULES_FILE ?? 'firestore.rules', 'utf8') },
});

const TEACHER = 'teacher-uid';
const STUDENT = 'student-uid';
const SID = 'sid-1';
const LECTURE = 'lecture-1';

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
  for (const id of [LECTURE, 'lecture-2']) {
    await setDoc(doc(db, 'lectures', id), {
      title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1, videoUrl: '',
    });
  }
  // A lecture that carries its own length, which is the state the backfill
  // leaves it in.
  await setDoc(doc(db, 'lectures', 'lecture-3'), {
    title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1, videoUrl: '',
    durationSeconds: 600,
  });
  await setDoc(doc(db, 'students', SID, 'progress', 'lecture-3'), {
    studentId: SID, lectureId: 'lecture-3', watchedPercent: 0.0,
    lastPositionSeconds: 0, durationSeconds: 600, completed: false,
    updatedAt: Timestamp.fromDate(new Date(Date.now() - 10 * 60 * 1000)),
  });
  // A lecture whose length nobody verified, with a write two seconds old: the
  // one-second lie is the only thing left to try.
  await setDoc(doc(db, 'lectures', 'lecture-4'), {
    title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1, videoUrl: '',
  });
  await setDoc(doc(db, 'students', SID, 'progress', 'lecture-4'), {
    studentId: SID, lectureId: 'lecture-4', watchedPercent: 0.0,
    lastPositionSeconds: 0, durationSeconds: 600, completed: false,
    updatedAt: Timestamp.fromDate(new Date(Date.now() - 2 * 1000)),
  });
  // A lecture whose length an administrator verified against the video.
  await setDoc(doc(db, 'lectures', 'lecture-5'), {
    title: 'محاضرة', teacherId: TEACHER, grade: 3, sequence: 1, videoUrl: '',
    durationSeconds: 600, durationVerified: true,
  });
  await setDoc(doc(db, 'students', SID, 'progress', 'lecture-5'), {
    studentId: SID, lectureId: 'lecture-5', watchedPercent: 0.0,
    lastPositionSeconds: 0, durationSeconds: 600, completed: false,
    updatedAt: Timestamp.fromDate(new Date(Date.now() - 10 * 60 * 1000)),
  });
  // Ten minutes of watching, written by the server because only the server may
  // write a past timestamp.
  await setDoc(doc(db, 'students', SID, 'progress', LECTURE), {
    studentId: SID, lectureId: LECTURE, watchedPercent: 0.0,
    lastPositionSeconds: 0, durationSeconds: 600, completed: false,
    updatedAt: Timestamp.fromDate(new Date(Date.now() - 10 * 60 * 1000)),
  });
});

const db = testEnv.authenticatedContext(STUDENT).firestore();
const progress = (percent) => ({
  studentId: SID,
  lectureId: LECTURE,
  watchedPercent: percent,
  lastPositionSeconds: Math.round(600 * percent),
  durationSeconds: 600,
  completed: percent >= 0.8,
  updatedAt: serverTimestamp(),
});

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
          ? `BROKEN      ${name} :: ${message.slice(0, 200)}`
          : `VULNERABLE  ${name} (the rules allowed it)`,
    );
  }
}

await check(
  'ten minutes watched of a ten-minute lecture may be claimed',
  () => setDoc(doc(db, 'students', SID, 'progress', LECTURE), progress(0.9), { merge: true }),
  true,
);

await check(
  'attack: the rest of the lecture one second later',
  () => setDoc(doc(db, 'students', SID, 'progress', LECTURE), progress(1.0), { merge: true }),
  false,
);

// The first progress document has no previous write to measure against, so it
// may not arrive finished: a fresh document is "just started", and every claim
// past the finish line has to be an update, which the clock bounds.
await check(
  'attack: a first progress document that arrives finished',
  () =>
    setDoc(doc(db, 'students', SID, 'progress', 'lecture-2'), {
      ...progress(0.9),
      lectureId: 'lecture-2',
    }),
  false,
);

await check(
  'a first progress document that says the student just started',
  () =>
    setDoc(doc(db, 'students', SID, 'progress', 'lecture-2'), {
      ...progress(0.05),
      lectureId: 'lecture-2',
    }),
  true,
);

// Real-watched intervals ride along with the percent, and the resume
// point may move backwards (the student rewound) while the percent —
// the number the gates read — stays where the clock put it.
await check(
  'intervals accepted, resume point rewound, percent unchanged',
  () =>
    setDoc(
      doc(db, 'students', SID, 'progress', 'lecture-2'),
      {
        ...progress(0.05),
        lectureId: 'lecture-2',
        lastPositionSeconds: 10,
        watchedIntervals: [0, 30],
      },
      { merge: true },
    ),
  true,
);

await check(
  'attack: oversized watchedIntervals document bloat',
  () =>
    setDoc(
      doc(db, 'students', SID, 'progress', 'lecture-2'),
      {
        ...progress(0.05),
        lectureId: 'lecture-2',
        watchedIntervals: Array.from({ length: 122 }, (_, i) => i),
      },
      { merge: true },
    ),
  false,
);

await check(
  'attack: odd-length watchedIntervals',
  () =>
    setDoc(
      doc(db, 'students', SID, 'progress', 'lecture-2'),
      {
        ...progress(0.05),
        lectureId: 'lecture-2',
        watchedIntervals: [0, 30, 40],
      },
      { merge: true },
    ),
  false,
);

await check(
  'attack: intervals do not buy percent past the clock',
  () =>
    setDoc(
      doc(db, 'students', SID, 'progress', 'lecture-2'),
      {
        ...progress(0.95),
        lectureId: 'lecture-2',
        watchedIntervals: [0, 570],
      },
      { merge: true },
    ),
  false,
);

await check(
  'attack: a lecture shorter than a minute, half watched',
  () =>
    setDoc(doc(db, 'students', SID, 'progress', 'lecture-3'), {
      studentId: SID,
      lectureId: 'lecture-3',
      watchedPercent: 0.5,
      lastPositionSeconds: 30,
      durationSeconds: 59,
      completed: false,
      updatedAt: serverTimestamp(),
    }),
  false,
);

const claim = (lectureId, percent, durationSeconds) => ({
  studentId: SID,
  lectureId,
  watchedPercent: percent,
  lastPositionSeconds: Math.round(durationSeconds * percent),
  durationSeconds,
  completed: percent >= 0.8,
  updatedAt: serverTimestamp(),
});

await check(
  'ten minutes of a lecture that carries an unverified length may be claimed',
  () => setDoc(doc(db, 'students', SID, 'progress', 'lecture-3'), claim('lecture-3', 0.9, 600), { merge: true }),
  true,
);

await check(
  'attack: call an unverified lecture one second long and finish it at once',
  () => setDoc(doc(db, 'students', SID, 'progress', 'lecture-4'), claim('lecture-4', 1.0, 1), { merge: true }),
  false,
);

await check(
  'an unverified lecture is not treated as a one-second one',
  () => setDoc(doc(db, 'students', SID, 'progress', 'lecture-4'), claim('lecture-4', 0.02, 600), { merge: true }),
  true,
);

await check(
  'ten minutes of a verified lecture may be claimed',
  () => setDoc(doc(db, 'students', SID, 'progress', 'lecture-5'), claim('lecture-5', 0.9, 600), { merge: true }),
  true,
);

await check(
  'attack: claim a length a verified lecture does not have',
  () => setDoc(doc(db, 'students', SID, 'progress', 'lecture-5'), claim('lecture-5', 0.95, 599), { merge: true }),
  false,
);

await testEnv.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), 'lectures', 'lecture-6'), {
    title: 'محاضرة قصيرة', teacherId: TEACHER, grade: 3, sequence: 1, videoUrl: '',
  });
});

await check(
  'a lecture shorter than a minute still gets its baseline document',
  () => setDoc(doc(db, 'students', SID, 'progress', 'lecture-6'), claim('lecture-6', 0.02, 45)),
  true,
);

await check(
  'attack: finish that short lecture in the same breath',
  () => setDoc(doc(db, 'students', SID, 'progress', 'lecture-6'), claim('lecture-6', 1.0, 45), { merge: true }),
  false,
);

console.log(lines.join('\n'));
console.log(
  failed
    ? '\nRESULT: FAILED. See the VULNERABLE / BROKEN lines above.'
    : '\nRESULT: PASSED. Progress follows the clock.',
);
await testEnv.cleanup();
process.exit(failed ? 1 : 0);
