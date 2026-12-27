-- command line: errors with file:line, process.exit, REPL, keyboard, Ctrl+T and a sync loop
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local unpack = table.unpack or unpack
local function run(args, files, events, o)
  local W = S.world()
  local C = W.computer(1, {files = files})
  C.node(unpack(args))
  W.run(100)
  for _, e in ipairs(events or {}) do C.push(unpack(e)) W.run(50) end
  W.run(30000)
  return C
end
local function typed(s)
  local out = {}
  for c in s:gmatch(".") do out[#out + 1] = {"char", c} end
  out[#out + 1] = {"key", "enter"}
  return out
end
local function cat(...) local out = {} for _, l in ipairs{...} do for _, e in ipairs(l) do out[#out + 1] = e end end return out end
local function text(args, files, events) local C = run(args, files, events) return C.text(), C end

local out, C = text({"/a.js"}, {["/a.js"] = "console.log('antes')\nfunction f(x) {\n  return x.y\n}\nf(null)\nconsole.log('depois')"})
S.eq(out, "antes\nTypeError: Cannot read properties of null (reading 'y') (/a.js:3:12)\n", "synchronous error with file and line")
S.eq(C.code, 1, "error exit code")
S.eq(C.colors[#C.colors][1], 16384, "error in red")

out = text({"/a.js"}, {["/a.js"] = "setTimeout(() => {\n  throw new Error('no timer')\n}, 5)\nsetTimeout(() => console.log('nunca'), 100)"})
S.has(out, "Error: no timer (/a.js:2:", "error in a timer")
S.eq(out:find("nunca"), nil, "the error ends the program")

out, C = text({"/a.js"}, {["/a.js"] = "async function f() {\n  await 1\n  throw new TypeError('na promise')\n}\nf()"})
S.has(out, "TypeError: na promise", "rejected promise")
S.has(out, "/a.js:3", "rejection line")
S.eq(C.code, 1, "rejection ends with 1")

out = text({"-e", "process.on('uncaughtException', e => console.log('peguei', e.message)); setTimeout(() => console.log('segue'), 10); throw new Error('x')"})
S.eq(out, "peguei x\nsegue\n", "uncaughtException")

out, C = text({"-e", "process.on('exit', c => console.log('saiu', c)); console.log(process.argv.slice(1)); setInterval(() => {}, 10); setTimeout(() => process.exit(3), 30)", "um", "dois"})
S.eq(out, "[ 'um', 'dois' ]\nsaiu 3\n", "process.exit and argv")
S.eq(C.code, 3, "exit code")

out = text({"/a.js"}, {["/a.js"] = "require('./b')", ["/b.js"] = "const x = {\nfoo("})
S.has(out, "SyntaxError", "syntax error")
S.has(out, "/b.js", "syntax error file")

out, C = text({}, nil, cat(typed("const a = 2"), typed("a * 21"), typed("({k: [a]})"), typed("require('path').join('x', 'y')"), typed("nada"), typed("setTimeout(() => console.log('depois'), 10); 0"),
  typed(".exit")))
S.has(out, "> const a = 2\nundefined\n> a * 21\n42\n", "REPL keeps variables")
S.has(out, "{ k: [ 2 ] }\n", "REPL object")
S.has(out, "'x/y'\n", "REPL require")
S.has(out, "Uncaught ReferenceError: nada is not defined", "REPL shows the error and continues")
S.has(out, "depois\n", "REPL with timer")
S.eq(C.alive(), false, ".exit quits")

out, C = text({"-e", "process.stdin.on('data', d => { console.log('li', JSON.stringify(d)); if (d === 'fim\\n') process.exit() })"}, nil,
  cat({{"char", "o"}, {"char", "x"}, {"key", "backspace"}, {"char", "i"}, {"key", "enter"}}, typed("fim")))
S.has(out, "li \"oi\\n\"\n", "keyboard by line")
S.eq(C.alive(), false, "exit with keyboard open")

C = run({"-e", "setInterval(() => {}, 1000); console.log('vivo')"}, nil, {{"terminate"}})
S.eq(C.alive(), false, "Ctrl+T ends it")
S.eq(C.text(), "vivo\n", "no error message on Ctrl+T")

-- a long loop yields so the game does not kill the program
local W = S.world()
C = W.computer(1)
local yields = 0
local queue = C.env.os.queueEvent
C.env.os.queueEvent = function(name, ...) if name == "node_yield" then yields = yields + 1 end return queue(name, ...) end
local epoch = C.env.os.epoch
local fake = 0
C.env.os.epoch = function() fake = fake + 1 return epoch() + fake end
C.node("-e", "let n = 0; for (let i = 0; i < 300000; i++) n += 1; console.log(n)")
W.run(30000)
S.eq(C.text(), "300000\n", "loop finished")
S.eq(yields > 0, true, "yielded midway")
-- disk full: every write becomes an ENOSPC error that the program handles, and nothing brings down Node
local W = S.world()
C = W.computer(1, {files = {["/velho.txt"] = "velho"}})
local open = C.env.fs.open
C.env.fs.open = function(p, mode)
  local f, why = open(p, mode)
  if f and not mode:find("r") then f.write = function() error("Out of space", 0) end f.close = function() error("Out of space", 0) end end
  return f, why
end
C.env.fs.makeDir = function() error("/d: Out of space", 0) end
C.env.fs.copy = function() error("Out of space", 0) end
C.node("-e", [[const fs = require('fs');
for (const f of [() => fs.writeFileSync('/a', 'x'), () => fs.appendFileSync('/velho.txt', 'x'), () => fs.mkdirSync('/d'),
  () => fs.mkdirSync('/d/e', {recursive: true}), () => fs.copyFileSync('/velho.txt', '/c')]) {
  try { f(); console.log('written') } catch (e) { console.log(e.code) }
}
fs.writeFile('/a', 'x', e => console.log('callback', e.code));]])
local ok, err = pcall(W.run)
S.eq(C.text(), "ENOSPC\nENOSPC\nENOSPC\nENOSPC\nENOSPC\ncallback ENOSPC\n", "disk full " .. tostring(err))
S.done("CLI")
