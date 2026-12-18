// Removes the personal address that older registrations wrote onto the
// activation code document.
//
// The code document is readable by whoever holds the code, so an address on it
// travels with the code. The app no longer writes it and the rules now refuse
// it, but documents written before that still carry it, and a client cannot
// clean them: the rules forbid the field entirely. This runs as an admin,
// touches one field on one collection, and nothing else.
//
//   cd edu_platform/tool/cleanup && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/service-account.json \
//     node clean_login_email.mjs --project madarek-app-abc43            # dry run
//   ... --apply                                                          # writes
//
// It starts in dry-run mode on purpose: without --apply nothing is written.
// Every document it plans to touch is printed with its id, and after an apply
// run it reads each one back and reports whether the field is really gone.
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';

import { planCleanup } from './plan.mjs';

const COLLECTION = 'codes';
const FIELD = 'loginEmail';

function parseArgs(argv) {
  const args = { apply: false, project: '' };
  for (let i = 0; i < argv.length; i += 1) {
    if (argv[i] === '--apply') args.apply = true;
    else if (argv[i] === '--project') {
      args.project = argv[i + 1] ?? '';
      i += 1;
    }
  }
  return args;
}

async function readAll(db) {
  const documents = [];
  let cursor = null;
  for (;;) {
    let query = db.collection(COLLECTION).orderBy('__name__').limit(200);
    if (cursor) query = query.startAfter(cursor);
    const snapshot = await query.get();
    for (const document of snapshot.docs) {
      documents.push({ id: document.id, data: document.data() });
    }
    if (snapshot.size < 200) break;
    cursor = snapshot.docs[snapshot.docs.length - 1];
  }
  return documents;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.project) {
    console.error('usage: node clean_login_email.mjs --project <id> [--apply]');
    process.exit(2);
  }
  initializeApp({ credential: applicationDefault(), projectId: args.project });
  const db = getFirestore();

  const documents = await readAll(db);
  const targets = planCleanup(documents);

  console.log(`scanned   : ${documents.length} documents in ${COLLECTION}`);
  console.log(`with ${FIELD}: ${targets.length}`);
  for (const id of targets) console.log(`  ${id}`);

  if (targets.length === 0) {
    console.log('\nnothing to clean.');
    return;
  }
  if (!args.apply) {
    console.log('\ndry run: nothing was written. Re-run with --apply to remove the field.');
    return;
  }

  let touched = 0;
  for (const id of targets) {
    await db.collection(COLLECTION).doc(id).update({ [FIELD]: FieldValue.delete() });
    touched += 1;
  }
  console.log(`\nremoved ${FIELD} from ${touched} documents`);

  let left = 0;
  for (const id of targets) {
    const after = await db.collection(COLLECTION).doc(id).get();
    if (Object.prototype.hasOwnProperty.call(after.data() ?? {}, FIELD)) left += 1;
  }
  console.log(left === 0
    ? 'verified: the field is gone from every document that had it.'
    : `WARNING: the field is still on ${left} documents.`);
  if (left !== 0) process.exit(1);
}

const invokedDirectly = process.argv[1] && import.meta.url.endsWith(process.argv[1].split('/').pop());
if (invokedDirectly) {
  main().catch((error) => {
    console.error(error);
    process.exit(1);
  });
}
