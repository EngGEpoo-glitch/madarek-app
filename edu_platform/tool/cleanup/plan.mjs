// How many code documents still carry the address, and nothing else.
//
// The document id of a code document IS the activation code, so it is a
// credential: printing one puts a student's way into the app in a log, a
// terminal or a message. Nothing here returns an id, a field or a document —
// only counts — so there is nothing that could leak by accident.
//
// Kept apart from the script that writes: this has no dependencies, so it can be
// tested on a machine that has never installed firebase-admin.
const FIELD = 'loginEmail';

/// Whether one document still carries the address.
export function carriesField(data) {
  return Object.prototype.hasOwnProperty.call(data ?? {}, FIELD);
}

/// How many of these documents carry it.
export function countWithField(documents) {
  return documents.reduce(
    (total, document) => total + (carriesField(document.data) ? 1 : 0),
    0,
  );
}

/// The only two lines the script ever prints about what it found.
export function summaryLines({ scanned, withField }) {
  return [
    `scanned        : ${scanned} documents in codes`,
    `with ${FIELD}: ${withField}`,
  ];
}
