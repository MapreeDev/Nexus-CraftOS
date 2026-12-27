function f() { try { return "try"; } finally { console.log("finally"); } }
console.log(f());
function g() { try { throw new Error("boom"); } catch (e) { return "caught " + e.message; } finally { console.log("fin g"); } }
console.log(g());
function h() { try { try { throw new TypeError("inner"); } finally { console.log("h fin"); } } catch (e) { return e.name + ":" + (e instanceof TypeError) + ":" + (e instanceof Error); } }
console.log(h());
function l() { for (let i = 0; i < 3; i++) { try { if (i == 0) continue; if (i == 1) break; } finally { console.log("l", i); } } return "done"; }
console.log(l());
function o() { try { return 1; } finally { return 2; } }
console.log(o());
try { null.x; } catch (e) { console.log(e.constructor.name, e instanceof TypeError); }
try { undefined.foo(); } catch (e) { console.log(e.name); }
try { let q = {}; q.nope(); } catch (e) { console.log(e.name); }
try { undeclared + 1; } catch (e) { console.log(e.name, e.message); }
try { throw "str"; } catch (e) { console.log(typeof e, e); }
try { throw {code: 3}; } catch ({code}) { console.log(code); }
try { throw undefined; } catch (e) { console.log(e); }
try { throw null; } catch { console.log("nobind"); }
class MyError extends Error { constructor(m) { super(m); this.name = "MyError"; this.extra = 1; } }
try { throw new MyError("custom"); } catch (e) { console.log(e.name, e.message, e instanceof MyError, e instanceof Error, e.extra, String(e)); }
const er = new RangeError("r", {cause: "c"}); console.log(er.toString(), er.cause, typeof er.stack);
function rec(n) { return rec(n + 1) + 1; }
try { rec(0); } catch (e) { console.log(e.name); }
console.log(typeof notDefined);
try { const c = 1; c = 2; } catch (e) { console.log(e.name); }
