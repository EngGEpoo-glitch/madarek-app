// Which code documents still carry the address, and nothing else.
//
// Kept apart from the script that writes: the decision has no dependencies, so
// it can be tested on a machine that has never installed firebase-admin.
const FIELD = 'loginEmail';

export function planCleanup(documents) {
  return documents
    .filter((document) => Object.prototype.hasOwnProperty.call(document.data ?? {}, FIELD))
    .map((document) => document.id);
}
