-- services of config.json: programs that run in the background while Nexus is open
local DIR, R = ...
local env = _ENV or getfenv()
local G = env._G or _G
local t = assert(loadfile(DIR .. "/i18n.lua", nil, env))(DIR).t
R = R or assert(loadfile(DIR .. "/js/init.lua", nil, env))(DIR .. "/js")
local co, unpack = coroutine, table.unpack or unpack
local FILE, LOGS = DIR .. "/config.json", DIR .. "/logs"
local RESTART = {no = true, ["on-failure"] = true, always = true}
local CAP = 8192 -- bytes of each log
local TRIES, STABLE = 5, 30000 -- quick restarts before giving up; a run this long (ms) starts counting again
local M = {SLICE = 50, BUDGET = 5000} -- ms: between yields, and of CPU for each entry into the script
-- keyboard, mouse and Ctrl+T belong to the browser
local INPUT = {char = true, key = true, key_up = true, paste = true, mouse_click = true, mouse_up = true, mouse_drag = true,
  mouse_scroll = true, monitor_touch = true, file_transfer = true, terminate = true}

local function read(path)
  local f = fs.open(path, "rb")
  if not f then return nil end
  local s = f.readAll() or ""
  f.close()
  return s
end
local function write(path, data, mode)
  local f, why = fs.open(path, mode or "wb")
  if not f then error(why, 0) end
  local ok, e = pcall(f.write, data)
  pcall(f.close)
  if not ok then error(e, 0) end
end

---------------------------------------------------------------- config.json
local function json(method, ...)
  local JSON = R.G(R.global, "JSON")
  return R.call(R.G(JSON, method), JSON, ...)
end
local function isObject(v) return type(v) == "table" and v ~= R.NULL and not getmetatable(v).arr end

-- JavaScript value -> Lua: data only
local function lua(v)
  if v == R.NULL then return nil end
  if type(v) ~= "table" then return v end
  local out = {}
  if getmetatable(v).arr then
    for i = 1, R.G(v, "length") do out[i] = lua(R.G(v, i - 1)) end
  else
    for _, k in ipairs(R.ownKeys(v)) do
      if type(k) == "string" then out[k] = lua(R.G(v, k)) end
    end
  end
  return out
end

local function strings(v, list)
  if type(v) ~= "table" then return false end
  for k, x in pairs(v) do
    if type(x) ~= "string" or type(k) ~= (list and "number" or "string") then return false end
  end
  return true
end

-- the entry with its defaults, or nil and the field that is wrong
local function entry(name, e)
  if #name > 32 or not name:match("^[%w_%-]+$") then return nil, "name" end
  if type(e) ~= "table" then return nil, "run" end
  local out = {name = name, run = e.run, args = e.args or {}, env = e.env or {}, restart = e.restart or "on-failure", enabled = e.enabled}
  if out.enabled == nil then out.enabled = true end
  if type(out.run) ~= "string" or out.run == "" then return nil, "run" end
  if not strings(out.args, true) then return nil, "args" end
  if not strings(out.env) then return nil, "env" end
  if not RESTART[out.restart] then return nil, "restart" end
  if type(out.enabled) ~= "boolean" then return nil, "enabled" end
  return out
end

-- the file as a JavaScript object (what add and remove change) and its "services"; an error if it is not JSON
local function document()
  local text = read(FILE)
  local ok, doc = true, R.OBJ()
  if text then ok, doc = pcall(json, "parse", R.bytes.text(text)) end
  local list = ok and isObject(doc) and R.G(doc, "services")
  if ok and isObject(doc) and list == nil then
    list = R.OBJ()
    R.S(doc, "services", list)
  end
  if not (ok and isObject(list)) then error(t("services.invalid_file"), 0) end
  return doc, list
end

-- name -> valid entry, the names in order, and what is wrong
local function config()
  local ok, _, list = pcall(document)
  if not ok then return {}, {}, {t("services.invalid_file")} end
  local out, names, problems = {}, {}, {}
  for _, name in ipairs(R.ownKeys(list)) do
    local e, field = entry(name, lua(R.G(list, name)))
    if e then out[name], names[#names + 1] = e, name
    else problems[#problems + 1] = t("services.invalid_entry", {name = name, field = field}) end
  end
  table.sort(names)
  table.sort(problems)
  return out, names, problems
end

local function save(doc)
  write(FILE .. ".new", R.bytes.utf8(json("stringify", doc, nil, 2)))
  fs.delete(FILE)
  fs.move(FILE .. ".new", FILE)
end

local function array(list) return R.newarr({unpack(list)}, #list) end
local function object(map, order)
  local o = R.OBJ()
  for _, k in ipairs(order) do
    if map[k] ~= nil then R.S(o, k, map[k]) end
  end
  return o
end
local function keys(map)
  local out = {}
  for k in pairs(map) do out[#out + 1] = k end
  table.sort(out)
  return out
end

---------------------------------------------------------------- commands (any program of this computer)
-- G.__nexus_services = {queue, states} exists while Nexus is open; its event makes the manager look at the queue
local function ask(op, name)
  local shared = G.__nexus_services
  if not shared then error(t("services.no_nexus"), 0) end
  shared.queue[#shared.queue + 1] = {op, name}
  shared.states[name] = op == "stop" and "stopped" or "running"
  os.queueEvent("nexus_services")
end
local function known(name)
  if not config()[name] then error(t("services.unknown", {name = name}), 0) end
end

function M.running() return G.__nexus_services ~= nil end
function M.start(name) known(name) ask("start", name) end
function M.restart(name) known(name) ask("restart", name) end
function M.stop(name)
  if not (G.__nexus_services and G.__nexus_services.states[name]) then known(name) end
  ask("stop", name)
end

-- options: a Lua table or a JavaScript object; replaces the entry of the same name
function M.add(name, options)
  if type(options) == "table" and getmetatable(options) then options = lua(options) end
  local e, field = entry(name, options)
  if not e then error(t("services.invalid_entry", {name = name, field = field}), 0) end
  local doc, list = document()
  local given = {run = e.run, restart = options.restart, enabled = options.enabled}
  if options.args then given.args = array(e.args) end
  if options.env then given.env = object(e.env, keys(e.env)) end
  R.S(list, name, object(given, {"run", "args", "env", "restart", "enabled"}))
  save(doc)
end

function M.remove(name)
  local doc, list = document()
  if not R.HAS(list, name) then error(t("services.unknown", {name = name}), 0) end
  R.DEL(list, name)
  save(doc)
  if G.__nexus_services and G.__nexus_services.states[name] then ask("stop", name) end
end

-- JavaScript array of the valid entries, each with its state
function M.list()
  local entries, names = config()
  local states = G.__nexus_services and G.__nexus_services.states or {}
  local out = {}
  for i, name in ipairs(names) do
    local e = entries[name]
    e.args, e.env, e.state = array(e.args), object(e.env, keys(e.env)), states[name] or "stopped"
    out[i] = object(e, {"name", "run", "args", "env", "restart", "enabled", "state"})
  end
  return array(out)
end

---------------------------------------------------------------- the manager (a coroutine of the browser)
local function logger(name)
  local path, size = LOGS .. "/" .. name .. ".log", nil
  -- a full disk loses the text, never the service
  return function(s)
    pcall(function()
      size = size or (fs.exists(path) and fs.getSize(path) or 0)
      if size + #s <= CAP then
        fs.makeDir(LOGS)
        write(path, s, "ab")
        size = size + #s
      else
        local tail = ((read(path) or "") .. s):sub(-CAP / 2)
        write(path, tail)
        size = #tail
      end
    end)
  end
end

-- the globals of one service: it sees the computer, but what it prints goes to its log
local function sandbox(log, folder)
  local own = setmetatable({}, {__index = env})
  own._ENV = own
  local function say(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    log(table.concat(parts, " ") .. "\n")
  end
  own.write = function(s) log(tostring(s)) end
  own.print, own.printError = say, say
  local screen
  local function none() end
  local function one() return 1 end
  screen = {write = function(s) log(tostring(s)) end, blit = function(s) log(tostring(s)) end,
    clear = none, clearLine = none, scroll = none, setCursorPos = none, setCursorBlink = none, setTextColor = none,
    setBackgroundColor = none, setPaletteColour = none, getTextColor = one, getBackgroundColor = one,
    isColor = function() return false end, getSize = function() return 51, 19 end, getCursorPos = function() return 1, 1 end,
    current = function() return screen end, native = function() return screen end, redirect = function() return screen end}
  own.term = screen
  own.shell = {dir = function() return folder end, getRunningProgram = function() return "node.lua" end}
  return own
end

-- runs the manager until Nexus closes (M.halt); say shows one line to the player,
-- notify one that only who is at the computer may read (nil takes it away)
function M.run(say, notify)
  local shared = G.__nexus_services
  local running, waiting, fails = {}, {}, {}
  local own = logger("services")
  local note -- timer that takes the player's line away
  local function tell(text)
    if note then os.cancelTimer(note) end
    note = os.startTimer(120)
    notify(text)
  end
  -- with its count: an event may have nil in the middle
  local function event(...) return {n = select("#", ...), ...} end

  local function state(name, value) shared.states[name] = value end

  local start, finished
  local function resume(name, task, ...)
    local ok, result = co.resume(task.co, ...)
    if ok and co.status(task.co) ~= "dead" then task.filter = result
    else
      if not ok then task.log(tostring(result) .. "\n") end
      finished(name, task, ok and result or 1)
    end
  end

  finished = function(name, task, code)
    if running[name] ~= task then return end
    running[name] = nil
    if task.stopped then return state(name, "stopped") end
    task.log(t("services.exited", {name = name, code = code}) .. "\n")
    if task.restart == "no" or task.restart == "on-failure" and code == 0 then
      return state(name, code == 0 and "stopped" or "failed")
    end
    if os.epoch("utc") - task.since >= STABLE then fails[name] = 0 end
    fails[name] = (fails[name] or 0) + 1
    if fails[name] > TRIES then
      state(name, "failed")
      return say(t("services.gave_up", {name = name}))
    end
    state(name, "waiting")
    waiting[name] = os.startTimer(math.min(2 ^ (fails[name] - 1), 30))
  end

  start = function(name)
    local e = config()[name]
    if running[name] or not e then return end
    local path = e.run:sub(1, 1) == "/" and e.run or "/" .. fs.combine(DIR, e.run)
    local task = {restart = e.restart, since = os.epoch("utc"), log = logger(name)}
    task.co = co.create(function()
      local scope = sandbox(task.log, fs.getDir(path))
      local node = assert(loadfile(DIR .. "/node/init.lua", nil, scope))(DIR, {env = e.env, slice = M.SLICE, budget = M.BUDGET, notify = tell})
      return node({path, unpack(e.args)})
    end)
    running[name] = task
    state(name, "running")
    resume(name, task)
  end

  local function stop(name)
    if waiting[name] then os.cancelTimer(waiting[name]) end
    waiting[name] = nil
    local task = running[name]
    if not task then return state(name, "stopped") end
    task.stopped = true
    resume(name, task, "terminate")
    -- its exit handlers may take some slices (node_yield, node/init.lua); after that it is left behind
    for _ = 1, 100 do
      if running[name] ~= task then return end
      resume(name, task, "node_yield")
    end
    finished(name, task, 130)
  end

  local function commands()
    while shared.queue[1] do
      local op, name = unpack(table.remove(shared.queue, 1))
      fails[name] = 0
      if op ~= "start" then stop(name) end
      if op ~= "stop" then start(name) end
    end
  end

  function M.halt()
    for _, name in ipairs(keys(running)) do stop(name) end
  end

  -- after the first screen is drawn
  local boot = os.startTimer(0.5)
  while true do
    local e = event(os.pullEventRaw())
    if e[1] == "nexus_services" then commands()
    elseif e[1] == "timer" and e[2] == note then
      note = nil
      notify()
    elseif e[1] == "timer" and e[2] == boot then
      local entries, names, problems = config()
      for _, problem in ipairs(problems) do own(problem .. "\n") end
      if problems[1] then say(problems[1]) end
      for _, name in ipairs(names) do
        if entries[name].enabled then start(name) end
      end
    end
    for name, timer in pairs(waiting) do
      if e[1] == "timer" and e[2] == timer then
        waiting[name] = nil
        start(name)
        break
      end
    end
    if not INPUT[e[1]] then
      for _, name in ipairs(keys(running)) do
        local task = running[name]
        if task and (not task.filter or task.filter == e[1]) then resume(name, task, unpack(e, 1, e.n)) end
      end
    end
  end
end

return M
