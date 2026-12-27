-- services of config.json: the JS API, the supervisor inside the real browser, and Zap as the first one
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local CONFIG = "/nexus/config.json"

local function script(W, C, code, ms)
  local from = #C.out
  local proc = C.node("-e", code)
  W.run(ms or 500)
  return table.concat(C.out, "", from + 1), proc
end
local function close(W, C)
  C.push("terminate")
  local ok, why = pcall(W.run, 3000)
  assert(ok or tostring(why):find("Terminated"), why)
end
local function lines(C, path) return select(2, (C.files[path] or ""):gsub("\n", "")) end

---------------------------------------------------------------- the API without Nexus
do
  local W = S.world()
  local C = W.computer(1, {})
  local out = script(W, C, [==[
    const { services } = require('craftos')
    async function main() {
      console.log('empty', (await services.list()).length)
      await services.add('web', { run: '/srv/web.js', args: ['80'], env: { NAME: 'x' }, restart: 'always' })
      await services.add('off', { run: '/srv/off.js', enabled: false })
      console.log(JSON.stringify(await services.list()))
      for (const [name, options] of [['a b', { run: '/x.js' }], ['x', {}], ['x', { run: '/x.js', restart: 'often' }], ['x', { run: '/x.js', args: 'a' }]]) {
        await services.add(name, options).then(() => console.log('accepted'), e => console.log('refused', e.message))
      }
      await services.start('web').catch(e => console.log('start', e.message))
      await services.stop('web').catch(e => console.log('stop', e.message))
      await services.remove('off')
      await services.remove('nothing').catch(e => console.log('remove', e.message))
      console.log('left', (await services.list()).map(s => s.name).join())
    }
    main()
  ]==])
  S.has(out, "empty 0\n", "no file, no services")
  S.has(out, '[{"name":"off","run":"/srv/off.js","args":[],"env":{},"restart":"on-failure","enabled":false,"state":"stopped"},'
    .. '{"name":"web","run":"/srv/web.js","args":["80"],"env":{"NAME":"x"},"restart":"always","enabled":true,"state":"stopped"}]', "list")
  S.eq(select(2, out:gsub("refused ", "")), 4, "bad name, run, restart and args are refused: " .. out)
  S.has(out, "start O Nexus n\227o est\225 aberto", "start without Nexus")
  S.has(out, "stop O Nexus n\227o est\225 aberto", "stop without Nexus")
  S.has(out, "remove N\227o h\225 servi\231o", "removing what does not exist")
  S.has(out, "left web\n", "remove writes the file")
  S.has(C.files[CONFIG], '"services"', "config.json")
  S.has(C.files[CONFIG], '"/srv/web.js"', "config.json keeps the entry")

  C.files[CONFIG] = "{ broken"
  out = script(W, C, "require('craftos').services.add('a', { run: '/a.js' }).catch(e => console.log('no', e.message))")
  S.has(out, "no config.json inv\225lido", "a broken file is not overwritten")
  S.eq(C.files[CONFIG], "{ broken", "file untouched")
end

---------------------------------------------------------------- inside the browser
do
  local W = S.world()
  local C = W.computer(1, {files = {
    [CONFIG] = [[{"services": {
      "one": {"run": "/srv/one.js", "args": ["a", "b"], "env": {"NAME": "first"}},
      "two": {"run": "/srv/two.js"},
      "bad": {"args": []},
      "off": {"run": "/srv/one.js", "enabled": false},
      "crash": {"run": "/srv/crash.js"},
      "done": {"run": "/srv/done.js"},
      "noretry": {"run": "/srv/crash2.js", "restart": "no"},
      "missing": {"run": "/srv/nothing.js", "restart": "no"}
    }}]],
    ["/srv/one.js"] = [[
      const fs = require('fs')
      globalThis.shared = 'one'
      console.log('hello from one', process.argv.slice(2).join(), process.env.NAME, process.cwd())
      require('craftos').term.write('on the screen?')
      process.stdin.on('data', d => fs.appendFileSync('/seen', 'stdin ' + d))
      for (const name of ['char', 'key', 'mouse_click', 'paste']) require('craftos').on(name, () => fs.appendFileSync('/seen', name + '\n'))
      require('craftos').on('ping', () => console.log('pong', globalThis.shared))
      setInterval(() => console.log('x'.repeat(500)), 1000)
      process.on('exit', () => fs.writeFileSync('/closed', 'one'))
    ]],
    ["/srv/two.js"] = [[
      require('craftos').on('ping', () => require('fs').writeFileSync('/two', String(globalThis.shared)))
      globalThis.shared = globalThis.shared || 'two'
    ]],
    ["/srv/crash.js"] = "require('fs').appendFileSync('/crashes', 'x\\n'); throw new Error('boom')",
    ["/srv/crash2.js"] = "require('fs').appendFileSync('/crashes2', 'x\\n'); process.exit(2)",
    ["/srv/done.js"] = "require('fs').appendFileSync('/done', 'x\\n')",
  }})
  C.browser("local/home")
  W.run(700)
  S.has(C.screen(), "config.json: bad: run inv", "one clear message about the bad entry")
  S.has(C.screen(), "Arquivos", "the browser opens")
  C.push("char", "q") C.push("key", "a") C.push("paste", "p") C.push("ping")
  W.run(200)
  S.eq(C.files["/seen"], nil, "services get no keyboard or mouse")
  S.eq(C.files["/two"], "two", "each service has its own globals")
  local log = C.files["/nexus/logs/one.log"] or ""
  S.has(log, "hello from one a,b first /srv\n", "argv, env and cwd; output goes to the log")
  S.has(log, "on the screen?", "term writes go to the log")
  S.has(log, "pong one", "events other than input arrive")
  S.eq(C.screen():find("hello from", 1, true), nil, "nothing on screen")
  S.has(C.files["/nexus/logs/missing.log"], "nothing.js", "a missing script is in the log")

  W.run(100000)
  S.eq(lines(C, "/crashes"), 6, "restarts after failures, then gives up")
  S.eq(lines(C, "/crashes2"), 1, "restart no")
  S.eq(lines(C, "/done"), 1, "a clean exit is not a failure")
  S.has(C.screen(), "nexus/logs/crash.log", "says where to look")
  S.has(C.files["/nexus/logs/crash.log"], "boom", "the error is in the log")
  S.eq(#C.files["/nexus/logs/one.log"] <= 8192, true, "log is capped: " .. #C.files["/nexus/logs/one.log"])

  -- the API, from another program on the same computer
  local out = script(W, C, [[
    const { services } = require('craftos')
    const state = async () => (await services.list()).filter(s => ['one', 'crash', 'off'].includes(s.name)).map(s => s.name + '=' + s.state).join(' ')
    async function main() {
      console.log(await state())
      await services.stop('one')
      console.log(await state())
      await services.start('off')
      await services.start('nope').catch(e => console.log('refused', e.message))
    }
    main()
  ]])
  S.has(out, "crash=failed off=stopped one=running\n", "states")
  S.has(out, "crash=failed off=stopped one=stopped\n", "stop")
  S.has(out, "refused N\227o h\225 servi\231o", "unknown name")
  S.eq(C.files["/closed"], "one", "stop runs the exit handlers")
  S.has(C.files["/nexus/logs/off.log"], "hello from one", "start")

  C.files["/closed"] = nil
  script(W, C, "require('craftos').services.restart('one')")
  script(W, C, "require('craftos').services.add('late', { run: '/srv/done.js' }).then(() => require('craftos').services.start('late'))")
  S.eq(lines(C, "/done"), 2, "an added service starts without reopening Nexus")
  script(W, C, "require('craftos').services.remove('off')")
  S.eq(C.files["/closed"], "one", "remove stops it")
  C.files["/closed"] = nil
  close(W, C)
  S.eq(C.files["/closed"], "one", "closing Nexus stops the services")
  S.eq(C.env.__nexus_services, nil, "and Nexus is no longer there for them")
end

---------------------------------------------------------------- always, and a loop that never ends
do
  local W = S.world()
  local C = W.computer(1, {files = {
    [CONFIG] = [[{"services": {"loop": {"run": "/loop.js", "restart": "no"}, "again": {"run": "/done.js", "restart": "always"}}}]],
    ["/loop.js"] = "require('fs').writeFileSync('/looping', 'x'); while (true) {}",
    ["/done.js"] = "require('fs').appendFileSync('/done', 'x\\n')",
  }})
  -- here CPU time counts: the engine measures its slices with these clocks
  local real = os.clock
  C.env.os.epoch = function() return W.now + real() * 1000 end
  C.env.os.clock = function() return W.now / 1000 + real() end
  C.browser("local/home")
  local steps = 0
  while not C.files["/looping"] and steps < 500 do W.tick(W.now + 2000) steps = steps + 1 end
  S.eq(C.files["/looping"], "x", "the loop is running")
  for _, ch in ipairs{"z", "z", "q"} do C.push("char", ch) end
  local started = real()
  while not C.screen():find("zzq", 1, true) and real() - started < 3 do W.tick() end
  S.has(C.screen(), "zzq", "the browser answers while a service loops")
  W.run(60000)
  S.has(C.files["/nexus/logs/loop.log"], "took too long", "the loop is stopped")
  S.eq(lines(C, "/done"), 6, "always restarts even after a clean exit, with a limit")
  close(W, C)
end

---------------------------------------------------------------- a line for the player
do
  local W = S.world()
  local C = W.computer(1, {files = {
    [CONFIG] = '{"services": {"bell": {"run": "/bell.js"}}}',
    ["/bell.js"] = "require('craftos').notify('code 123456')",
  }})
  local monitor = {}
  local function row(s) monitor[#monitor + 1] = s end
  local function none() end
  local p = {getSize = function() return 60, 20 end, write = row, blit = row, getPaletteColour = function() return 0, 0, 0 end}
  for _, k in ipairs{"setTextScale", "setCursorPos", "setCursorBlink", "setTextColor", "setBackgroundColor", "setPaletteColour", "clear", "clearLine", "scroll"} do p[k] = none end
  C.browser("local/home")
  local P = C.env.peripheral
  local names, has, wrap = P.getNames, P.hasType, P.wrap
  P.getNames = function() local l = names() l[#l + 1] = "top" return l end
  P.hasType = function(n, t) if n == "top" then return t == "monitor" end return has(n, t) end
  P.wrap = function(n) if n == "top" then return p end return wrap(n) end
  W.run(3000)
  S.has(C.screen(), "code 123456", "notify shows on the computer's own screen")
  S.eq(#monitor > 0, true, "the monitor is drawn")
  S.eq(table.concat(monitor):find("123456", 1, true), nil, "but others looking at the monitor do not see it")
  S.eq((C.files["/nexus/logs/bell.log"] or ""):find("123456", 1, true), nil, "nor does the log keep it")
  W.run(125000)
  S.eq(C.screen():find("123456", 1, true), nil, "it goes away")
  close(W, C)
  S.has(script(W, C, "require('craftos').notify('hi there')"), "hi there\n", "outside a service it is a normal line")
end

---------------------------------------------------------------- nothing registered
do
  local W = S.world()
  local C = W.computer(1, {})
  local loaded = {}
  C.browser("local/home")
  local lf = C.env.loadfile
  C.env.loadfile = function(p, ...) loaded[#loaded + 1] = p return lf(p, ...) end
  W.run(3000)
  for _, p in ipairs(loaded) do S.eq(p:find("node/", 1, true), nil, "nothing of Node is loaded: " .. p) end
  S.eq(next(C.env.__nexus_ports or {}), nil, "no server starts")
  close(W, C)
end

---------------------------------------------------------------- Zap, the first service
do
  local W = S.world()
  local server, client = W.computer(1, {}), W.computer(2, {})
  local function zap(C, ...)
    local args = {...}
    local from = #C.out
    local proc = C.spawn(function() assert(C.env.loadfile("src/zap.lua"))((table.unpack or unpack)(args)) end)
    W.run(3000)
    return function() return table.concat(C.out, "", from + 1) end, proc
  end
  local function answers()
    local out = script(W, client, [[
      require('http').get('http://zap.local/', r => { let d = ''; r.on('data', c => d += c); r.on('end', () => console.log(r.statusCode, d.includes('Zap'))) })
        .on('error', e => console.log(e.code))
    ]], 15000)
    return out
  end

  local first = zap(server)
  S.has(first(), "Zap em http://localhost:80", "zap still runs in the foreground")
  S.has(server.files[CONFIG], '"zap/server.js"', "and registers itself")
  local second = zap(server)
  S.has(second(), "porta 80 j\225 est\225 em uso", "a second Zap on the same computer says why")
  S.has(answers(), "200 true", "one server answers")
  server.push("terminate")
  assert(pcall(W.run, 3000))
  S.eq(server.alive(), false, "closed")

  server.browser("local/home")
  W.run(3000)
  S.has(answers(), "200 true", "opening Nexus starts Zap and zap.local answers")
  S.eq(server.env.fs.isDir("/zap/dados"), true, "same data as in the foreground")

  local running = zap(server, "8080")
  S.has(running(), "nexus/logs/zap.log", "with Nexus open, zap leaves it in the background")
  S.has(server.files["/nexus/logs/zap.log"], "Zap em http://localhost:8080", "restarted on the new port")

  local off = zap(server, "off")
  S.has(off(), "Zap n\227o abre mais", "zap off")
  S.eq(server.files[CONFIG]:find("zap", 1, true), nil, "removed from the file")
  S.eq(next(server.env.__nexus_ports), nil, "and stopped")
  close(W, server)
end

S.done("SERVICES")
