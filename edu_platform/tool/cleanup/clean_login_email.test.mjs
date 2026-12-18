// The decision half of the cleanup: which documents still carry the address.
// The writing half needs admin credentials, so it is not tested here - but what
// it is allowed to touch is decided by this function and nothing else.
import assert from 'node:assert/strict';
import { planCleanup } from './plan.mjs';

const documents = [
  { id: 'code-1', data: { code: 'AAA', loginEmail: 'student@example.com' } },
  { id: 'code-2', data: { code: 'BBB' } },
  { id: 'code-3', data: { code: 'CCC', loginEmail: '' } },
  { id: 'code-4', data: {} },
];

assert.deepEqual(planCleanup(documents), ['code-1', 'code-3']);
assert.deepEqual(planCleanup([]), []);
assert.deepEqual(planCleanup([{ id: 'x', data: null }]), []);

console.log('OK          only the documents that still carry loginEmail are planned');
console.log('OK          an empty field still counts, so it is cleaned too');
console.log('OK          documents without the field are left alone');
console.log('\nRESULT: PASSED.');
