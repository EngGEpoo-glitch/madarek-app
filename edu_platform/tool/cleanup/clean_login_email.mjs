// Removes the personal address that older registrations wrote onto the
// activation code document.
//
// The code document is readable by whoever holds the code, so an address on it
// travels with the code. The app no longer writes it and the rules now refuse
// it, but documents written before that still carry it, and a client cannot
// clean them: the rules forbid the field entirely. This runs as an admin,
// touches one field on one collection, and nothing else.
//
// A code document's id IS the activation code, so it is a credential. This
// script never prints an id, a field value or a document: every line it writes
// is a count. That is true in the dry run and in the run that writes.
//
//   cd edu_platform/tool/cleanup && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/service-account.json \
//     node clean_login_email.mjs --project madarek-app-abc43            # count only
//   ... --apply                                                          # writes
//
// It starts in dry-run mode on purpose: without --apply nothing is written.
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';

import { carriesField, countWithField, summaryLines } from './plan.mjs';

const COLLECTION = 'codes';
const FIELD = 'loginEmail';
const PAGE = 200;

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

// Only the field that matters is fetched: the rest of a code document has no
// business in this process's memory.
function pageQuery(db, cursor) {
  let query = db.collection(COLLECTION).select(FIELD).orderBy('__name__').limit(PAGE);
  if (cursor) query = query.startAfter(cursor);
  return query;
}

async function countOnly(db) {
  let scanned = 0;
  let withField = 0;
  let cursor = null;
  for (;;) {
    const snapshot = await pageQuery(db, cursor).get();
    scanned += snapshot.size;
    withField += countWithField(snapshot.docs.map((document) => ({ data: document.data() })));
    if (snapshot.size < PAGE) break;
    cursor = snapshot.docs[snapshot.docs.length - 1];
  }
  return { scanned, withField };
}

async function removeFromAll(db) {
  let touched = 0;
  let scanned = 0;
  for (;;) {
    // No cursor: the field is the filter, so each pass picks up whatever is
    // still carrying it and the loop ends when a pass finds nothing.
    const snapshot = await db
      .collection(COLLECTION)
      .where(FIELD, '>=', '')
      .select(FIELD)
      .limit(PAGE)
      .get();
    if (snapshot.size === 0) break;
    for (const document of snapshot.docs) {
      if (!carriesField(document.data())) continue;
      await document.ref.update({ [FIELD]: FieldValue.delete() });
      touched += 1;
    }
    scanned += snapshot.size;
    if (snapshot.size < PAGE) break;
  }
  return { scanned, touched };
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.project) {
    console.error('usage: node clean_login_email.mjs --project <id> [--apply]');
    process.exit(2);
  }
  initializeApp({ credential: applicationDefault(), projectId: args.project });
  const db = getFirestore();

  const found = await countOnly(db);
  for (const line of summaryLines(found)) console.log(line);

  if (found.withField === 0) {
    console.log('\nnothing to clean.');
    return;
  }
  if (!args.apply) {
    console.log('\ndry run: nothing was written. Re-run with --apply to remove the field.');
    return;
  }

  const { touched } = await removeFromAll(db);
  console.log(`removed ${FIELD} from ${touched} documents`);

  const after = await countOnly(db);
  console.log(after.withField === 0
    ? 'verified: the field is gone from every document that had it.'
    : `WARNING: the field is still on ${after.withField} documents.`);
  if (after.withField !== 0) process.exit(1);
}

const invokedDirectly = process.argv[1] && import.meta.url.endsWith(process.argv[1].split('/').pop());
if (invokedDirectly) {
  main().catch((error) => {
    // The message of a Firestore error can carry a document path, and a path
    // here is a code. Only the error's code is printed.
    console.error(`cleanup failed: ${error?.code ?? 'unknown error'}`);
    process.exit(1);
  });
}
