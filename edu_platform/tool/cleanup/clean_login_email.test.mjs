// The decision half of the cleanup: how many code documents still carry the
// address. The writing half needs admin credentials, so it is not tested here -
// but what it prints, and what it is allowed to touch, is decided by this file.
//
// A code document's id is the activation code itself, so a student's way into
// the app. These tests exist to keep ids out of the output, not just out of the
// happy path: the report is two counts and nothing that came from a document.
import assert from 'node:assert/strict';
import { carriesField, countWithField, summaryLines } from './plan.mjs';

const documents = [
  { id: 'THE-CODE-1', data: { code: 'AAA', loginEmail: 'student@example.com' } },
  { id: 'THE-CODE-2', data: { code: 'BBB' } },
  { id: 'THE-CODE-3', data: { code: 'CCC', loginEmail: '' } },
  { id: 'THE-CODE-4', data: {} },
];

assert.equal(carriesField(documents[0].data), true);
assert.equal(carriesField(documents[1].data), false);
assert.equal(carriesField(null), false);

assert.equal(countWithField(documents), 2);
assert.equal(countWithField([]), 0);
assert.equal(countWithField([{ id: 'x', data: null }]), 0);

const lines = summaryLines({ scanned: documents.length, withField: countWithField(documents) });
assert.equal(lines.length, 2);
const printed = lines.join('\n');
assert.ok(!printed.includes('THE-CODE'), 'no document id may be printed');
assert.ok(!printed.includes('student@example.com'), 'no address may be printed');
assert.ok(!printed.includes('AAA'), 'no field value may be printed');
assert.ok(printed.includes('with loginEmail: 2'), 'the count is what is printed');

console.log('OK          only documents that still carry loginEmail are counted');
console.log('OK          an empty field still counts, so it is cleaned too');
console.log('OK          documents without the field are left alone');
console.log('OK          the report is counts only: no id, no address, no field value');
console.log('\nRESULT: PASSED.');
