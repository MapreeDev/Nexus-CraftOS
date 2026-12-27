'use strict';
const util = require('util');
class AssertionError extends Error {
  constructor(o) {
    super(o.message || util.inspect(o.actual) + ' ' + o.operator + ' ' + util.inspect(o.expected));
    this.name = 'AssertionError';
    this.code = 'ERR_ASSERTION';
    this.actual = o.actual;
    this.expected = o.expected;
    this.operator = o.operator;
    this.generatedMessage = !o.message;
  }
}
function fail(actual, expected, message, operator) {
  if (message instanceof Error) throw message;
  throw new AssertionError({ actual, expected, message, operator });
}
function ok(v, message) {
  if (!v) fail(v, true, message || (arguments.length ? 'The expression evaluated to a falsy value' : 'No value argument passed to `assert.ok()`'), '==');
}
const assert = function (v, message) { ok(...arguments); };
const compare = (operator, good) => (a, b, message) => { if (!good(a, b)) fail(a, b, message, operator); };
assert.ok = ok;
assert.equal = compare('==', (a, b) => a == b || (a !== a && b !== b));
assert.notEqual = compare('!=', (a, b) => a != b);
assert.strictEqual = compare('strictEqual', Object.is);
assert.notStrictEqual = compare('notStrictEqual', (a, b) => !Object.is(a, b));
assert.deepEqual = compare('deepEqual', (a, b) => util._equal(a, b, false));
assert.deepStrictEqual = compare('deepStrictEqual', util.isDeepStrictEqual);
assert.notDeepStrictEqual = compare('notDeepStrictEqual', (a, b) => !util.isDeepStrictEqual(a, b));
assert.fail = function (message) {
  fail(undefined, undefined, arguments.length ? message : 'Failed', 'fail');
};
function matches(e, expected, message, operator) {
  if (expected === undefined) return true;
  if (expected instanceof RegExp) {
    if (!expected.test(String(e))) fail(e, expected, message, operator);
  } else if (typeof expected === 'function') {
    if (expected.prototype !== undefined && e instanceof expected) return;
    if (Error.isPrototypeOf(expected) || expected === Error || expected.call({}, e) !== true) throw e;
  } else {
    for (const k of Object.keys(expected)) {
      const want = expected[k];
      if (!(want instanceof RegExp ? want.test(e[k]) : util.isDeepStrictEqual(e[k], want))) fail(e, expected, message, operator);
    }
  }
}
function thrown(run) {
  try { run(); } catch (e) { return [e]; }
}
function expectThrow(got, expected, message, operator, what) {
  if (typeof expected === 'string') { message = expected; expected = undefined; }
  if (!got) fail(undefined, expected, message || 'Missing expected ' + what + '.', operator);
  matches(got[0], expected, message, operator);
}
assert.throws = (run, expected, message) => expectThrow(thrown(run), expected, message, 'throws', 'exception');
assert.rejects = async (p, expected, message) => {
  let got;
  try { await (typeof p === 'function' ? p() : p); } catch (e) { got = [e]; }
  expectThrow(got, expected, message, 'rejects', 'rejection');
};
assert.doesNotThrow = run => {
  const got = thrown(run);
  if (got) fail(got[0], undefined, 'Got unwanted exception.\nActual message: "' + got[0].message + '"', 'doesNotThrow');
};
assert.ifError = e => { if (e !== null && e !== undefined) throw e; };
assert.AssertionError = AssertionError;
assert.strict = Object.assign(function (v, m) { ok(...arguments); }, assert, {
  equal: assert.strictEqual, notEqual: assert.notStrictEqual, deepEqual: assert.deepStrictEqual,
});
assert.strict.strict = assert.strict;
module.exports = assert;
