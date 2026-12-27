-- NexusNet: central server that exchanges data between computers (CC: Tweaked).
-- One computer is the LAB; the others find it on their own over the modem.
-- From programs: local net = require("/nexusnet").connect()

-- Raise it on every release: computers only exchange with a higher number.
-- The "list" and "program" operations must not change, or old versions
-- (version 2 fetches the code over the modem) can no longer update.
local VERSION = 5
local URL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/nexusnet.lua"
local UPDATE_EVERY = 300            -- seconds between checks for a new version
local HOME = "/server/nexusnet.lua" -- where the installer puts the program

local PROTO = "nexusnet"
local CFG = "/nexusnet.cfg"
local DB = "/nexusnet.db"
local SHARED = "/shared"
local SHARE_ID = "/nexusnet.share"  -- server: identity of the shared folder
local BASE = "/nexusnet.sync"       -- client: state of the last sync
local LOG = "/nexusnet.log"
local STATUS = "/nexusnet.status"   -- read by the NexusNet page in the browser
local LAB = "lab"                   -- network used when nobody picks another
local SYNC_EVERY = 2                -- seconds between syncs
local TIMEOUT = 3       -- seconds to wait for a reply
local HEARTBEAT = 30    -- interval of the "I am online" notice
local ONLINE = 90       -- after this long without a signal, counts as offline

-- Texts shown on screen: Portuguese, unless the setting nexus.lang is "en"
local TEXTS = {
    corrupt_file = { en = "Corrupt file: {path}", pt = "Arquivo corrompido: {path}" },
    invalid_path = { en = "invalid path", pt = "caminho inv\225lido" },
    write_failed = { en = "could not write", pt = "n\227o consegui gravar" },
    disk_full = { en = "out of disk space", pt = "sem espa\231o em disco" },
    folder_exists = { en = "a folder with this name already exists", pt = "j\225 existe uma pasta com esse nome" },
    incomplete_file = { en = "incomplete file", pt = "arquivo incompleto" },
    no_modem = { en = "No modem found. Attach a modem to this computer.", pt = "Nenhum modem encontrado. Encoste um modem no computador." },
    same_credentials_hint = { en = "Use the SAME network and password on every computer.", pt = "Use a MESMA rede e senha em todos os computadores." },
    ask_network = { en = "Network name", pt = "Nome da rede" },
    ask_computer_name = { en = "Name of this computer", pt = "Nome deste computador" },
    ask_password = { en = "Password (empty = no password)", pt = "Senha (vazio = sem senha)" },
    saved_to = { en = "Saved to {path}", pt = "Salvo em {path}" },
    lab_not_found = { en = "LAB not found (network '{network}')", pt = "LAB n\227o encontrado (rede '{network}')" },
    lab_no_reply = { en = "LAB did not reply", pt = "LAB n\227o respondeu" },
    gone_from_server = { en = "gone from the server", pt = "sumiu do servidor" },
    conflict_copy = { en = "conflict: your version was kept in {path}", pt = "conflito: sua vers\227o ficou em {path}" },
    received = { en = "received {path}", pt = "recebido {path}" },
    deleted_here = { en = "deleted here {path}", pt = "apagado aqui {path}" },
    sent = { en = "sent {path}", pt = "enviado {path}" },
    deleted_on_server = { en = "deleted on the server {path}", pt = "apagado no servidor {path}" },
    sync_error = { en = "ERROR {path}: {err}", pt = "ERRO {path}: {err}" },
    searching_lab = { en = "Searching for the LAB...", pt = "Procurando o LAB..." },
    connected_lab = { en = "Connected to the LAB (ID {id})", pt = "Conectado ao LAB (ID {id})" },
    status_error = { en = "Error: {err}", pt = "Erro: {err}" },
    no_lab = { en = "No LAB: {err}", pt = "Sem LAB: {err}" },
    lab_ready_empty = { en = "LAB on, no PC connected yet", pt = "LAB ligado, nenhum PC conectado ainda" },
    lab_ready = { en = "LAB on. PCs: {names}", pt = "LAB ligado. PCs: {names}" },
    not_saved = { en = "not saved: {err}", pt = "n\227o gravou: {err}" },
    invalid_key = { en = "invalid key", pt = "chave inv\225lida" },
    changed_retrying = { en = "changed on the server, trying again", pt = "mudou no servidor, tentando de novo" },
    file_missing = { en = "file does not exist", pt = "arquivo n\227o existe" },
    invalid_content = { en = "invalid content", pt = "conte\250do inv\225lido" },
    empty_value = { en = "empty value", pt = "valor vazio" },
    empty_message = { en = "empty message", pt = "mensagem vazia" },
    nobody_listening = { en = "nobody is listening (nexusnet listen) as '{name}'", pt = "ningu\233m ouvindo (nexusnet listen) com o nome '{name}'" },
    server_up = { en = "NexusNet: version {version}, network '{network}' up (ID {id})", pt = "NexusNet: vers\227o {version}, rede '{network}' no ar (ID {id})" },
    no_password_warning = { en = "Warning: no password, anyone can use it.", pt = "Aviso: sem senha, qualquer um pode usar." },
    shared_folder = { en = "Shared folder: {path}", pt = "Pasta compartilhada: {path}" },
    ctrl_t_stop = { en = "Ctrl+T to stop.", pt = "Ctrl+T para parar." },
    wrong_password = { en = "wrong password", pt = "senha errada" },
    invalid_request = { en = "invalid request", pt = "pedido inv\225lido" },
    startup_kept = { en = "Your startup was kept in {path}", pt = "Seu startup foi mantido em {path}" },
    install_usage = { en = "Use: nexusnet install lab  or  nexusnet install pc", pt = "Use: nexusnet install lab  ou  nexusnet install pc" },
    lab_exists = { en = "Computer ID {id} is already the LAB. Change it to a normal PC first.", pt = "O computador ID {id} j\225 \233 o LAB. Mude ele para PC comum antes." },
    disk_startup_warning = { en = "WARNING: the disk {path} has a startup.lua and runs instead of NexusNet. Remove it from the drive.", pt = "AVISO: o disquete {path} tem startup.lua e roda no lugar do NexusNet. Tire-o do drive." },
    installed_as = { en = "Installed as {role}. Folder: {path}", pt = "Instalado como {role}. Pasta: {path}" },
    install_first = { en = "Install this computer first.", pt = "Instale este computador primeiro." },
    insert_floppy = { en = "Put a disk in an adjacent drive.", pt = "Coloque um disquete num drive encostado." },
    floppy_has_startup = { en = "The disk {path} already has your own startup.lua. Use another one.", pt = "O disquete {path} j\225 tem um startup.lua seu. Use outro." },
    floppy_ready = { en = "Done: put {path} in the drive of each PC and restart the PC.", pt = "Pronto: coloque {path} no drive de cada PC e reinicie o PC." },
    floppy_has_password = { en = "The network password is stored on it.", pt = "A senha da rede est\225 gravada nele." },
    run_install = { en = "Run: nexusnet install", pt = "Rode: nexusnet install" },
    help_version = { en = "NexusNet version {version}", pt = "NexusNet vers\227o {version}" },
    help_install = { en = "installs and starts by itself", pt = "instala e liga sozinho" },
    help_disk = { en = "writes an installer disk", pt = "grava disquete instalador" },
    help_server = { en = "starts the LAB on screen", pt = "liga o LAB na tela" },
    help_config = { en = "own network and password", pt = "rede pr\243pria e senha" },
    help_share = { en = "links the /shared folder", pt = "liga a pasta /shared" },
    help_sync = { en = "syncs once", pt = "sincroniza uma vez" },
    help_keys = { en = "lists the keys", pt = "lista as chaves" },
    help_devices = { en = "lists computers", pt = "lista computadores" },
    help_listen = { en = "shows messages", pt = "mostra mensagens" },
    restarting = { en = "Restarting...", pt = "Reiniciando..." },
    folder_synced = { en = "Folder {path} is up to date.", pt = "Pasta {path} em dia." },
    retrying_warning = { en = "Warning: {err}. I will keep trying.", pt = "Aviso: {err}. Vou continuar tentando." },
    listening = { en = "Listening as '{name}'. Ctrl+T to stop.", pt = "Ouvindo como '{name}'. Ctrl+T para parar." },
    not_found_value = { en = "(does not exist)", pt = "(n\227o existe)" },
    sent_to = { en = "Sent to {target}", pt = "Enviado para {target}" },
}

-- The language is read when the text is shown, so a change of nexus.lang applies at once
local function t(key, args)
    local lang = settings.get("nexus.lang") == "en" and "en" or "pt"
    return (TEXTS[key][lang]:gsub("{(%w+)}", function(name) return tostring(args[name]) end))
end

local function readTable(path)
    -- Powered off mid-write: the new copy was left in the .tmp file
    if not fs.exists(path) and fs.exists(path .. ".tmp") then
        fs.move(path .. ".tmp", path)
    end
    if not fs.exists(path) then return nil end
    local f = assert(fs.open(path, "r"))
    local text = f.readAll()
    f.close()
    local t = textutils.unserialize(text)
    if type(t) ~= "table" then
        error(t("corrupt_file", { path = path }), 0)
    end
    return t
end

-------------------------------------------------------- shared folder

-- Only accepts a normal relative path that stays inside the folder
local function sharedPath(path)
    if type(path) ~= "string" or path == "" or path:sub(1, 2) == ".."
        or fs.combine("", path) ~= path then
        error(t("invalid_path"), 0)
    end
    return SHARED .. "/" .. path
end

local function readFile(full)
    local f = assert(fs.open(full, "rb"))
    local data = f.readAll() or ""
    f.close()
    return data
end

-- Write beside the file and swap at the end: a full disk does not damage the old file
local function writeFile(full, data, tmp, mode)
    tmp = tmp or "/nexusnet.part"
    local f, err = fs.open(tmp, mode or "wb")
    if not f then error(err or t("write_failed"), 0) end
    local ok, werr = pcall(f.write, data)
    local closed = pcall(f.close)
    if not (ok and closed) or fs.getSize(tmp) < #data then
        fs.delete(tmp)
        error(t("disk_full") .. (werr and " (" .. tostring(werr) .. ")" or ""), 0)
    end
    if fs.isDir(full) then
        fs.delete(tmp)
        error(t("folder_exists"), 0)
    end
    if fs.exists(full) then fs.delete(full) end
    fs.move(tmp, full)
end

local function writeTable(path, t)
    writeFile(path, textutils.serialize(t), path .. ".tmp", "w")
end

local function hashOf(data)
    local h = 7
    for i = 1, #data do h = (h * 65599 + data:byte(i)) % 2147483629 end
    return #data .. ":" .. string.format("%d", h)
end

local hashCache = {}
local function hashFile(full)
    if not fs.exists(full) or fs.isDir(full) then return nil end
    local a = fs.attributes and fs.attributes(full)
    local stamp = a and (tostring(a.modified) .. "/" .. tostring(a.size))
    local c = hashCache[full]
    if stamp and c and c.stamp == stamp then return c.hash end
    local hash = hashOf(readFile(full))
    hashCache[full] = { stamp = stamp, hash = hash }
    return hash
end

-- relative path -> hash, for every file in the folder
local function scan()
    local out = {}
    local function walk(rel)
        for _, name in ipairs(fs.list(SHARED .. "/" .. rel)) do
            local path = rel == "" and name or rel .. "/" .. name
            if fs.isDir(SHARED .. "/" .. path) then walk(path)
            else out[path] = hashFile(SHARED .. "/" .. path) end
        end
    end
    walk("")
    return out
end

local function logLine(text)
    if fs.exists(LOG) and fs.getSize(LOG) > 10000 then fs.delete(LOG) end
    local f = fs.open(LOG, "a")
    if f then
        pcall(f.write, text .. "\n") -- logging must never crash its caller
        pcall(f.close)
    end
end

local lastStatus
local function setStatus(text)
    if text == lastStatus then return end
    lastStatus = text
    pcall(writeTable, STATUS, { text = text })
end

------------------------------------------------------------- update

local function versionOf(text)
    return tonumber(text:match("\nlocal VERSION = (%d+)")) or 0
end

-- Loads the code without running it. A cut or broken file raises an error.
local function loadModule(text)
    local fn, err = load(text, "@nexusnet.lua", "t", _ENV)
    if not fn then error(err, 0) end
    local mod = fn("nexusnet", "nexusnet.lua")
    if type(mod) ~= "table" or not mod.runServer or not mod.runClient then
        error(t("incomplete_file"), 0)
    end
    return mod
end

local rejected = {}
local function wanted(version)
    return version > VERSION and not rejected[version]
end

-- Swaps the program and keeps running the new version, without a reboot.
-- Returns only if it fails; the current version is then written back to disk.
local function upgrade(text, entry, cfg, opts)
    local version = versionOf(text)
    local old = readFile(opts.self)
    local ok, err = pcall(function()
        local mod = loadModule(text)
        writeFile(opts.self, text)
        logLine("updated to version " .. version)
        mod[entry](cfg, { self = opts.self, quiet = opts.quiet, trial = true })
    end)
    if not ok and err == "Terminated" then error(err, 0) end
    rejected[version] = true
    logLine("version " .. version .. " failed, back to " .. VERSION .. ": " .. tostring(err))
    pcall(writeFile, opts.self, old)
end

-- Published code, if newer. It always comes from the internet, never from the LAB:
-- a stranger pretending to be the LAB cannot push a program.
local function fetchUpdate()
    if not http then return nil end
    local ok, res = pcall(http.get, URL)
    if not ok or not res then return nil end
    local text = res.readAll() or ""
    res.close()
    return wanted(versionOf(text)) and text or nil
end

local function waitForUpdate()
    while true do
        local text = fetchUpdate()
        if text then return text end
        sleep(UPDATE_EVERY)
    end
end

-- Counts consecutive errors; a freshly installed version that keeps failing gives up
local function failureCounter(opts)
    local count = 0
    return function(err)
        if err == nil then count = 0 return end
        if err == "Terminated" then return end
        count = count + 1
        if opts.trial and count >= 5 then error(err, 0) end
    end
end

local function openModems()
    local found = false
    for _, name in ipairs(peripheral.getNames()) do
        if peripheral.getType(name) == "modem" then
            rednet.open(name)
            found = true
        end
    end
    if not found then
        error(t("no_modem"), 0)
    end
end

local function ask(label, default, mask)
    write(label .. (default and default ~= "" and " [" .. default .. "]" or "") .. ": ")
    local v = read(mask)
    if v == "" then return default or "" end
    return v
end

local function autoConfig(role)
    return {
        network = LAB, pass = "", role = role,
        name = os.getComputerLabel() or ("pc" .. os.getComputerID()),
    }
end

-- Only for those who want their own network or password
local function configure()
    local old = readTable(CFG) or {}
    print(t("same_credentials_hint"))
    local cfg = {
        network = ask(t("ask_network"), old.network or LAB),
        name = ask(t("ask_computer_name"), old.name or os.getComputerLabel() or ("pc" .. os.getComputerID())),
        pass = ask(t("ask_password"), nil, "*"),
        role = old.role,
    }
    writeTable(CFG, cfg)
    print(t("saved_to", { path = CFG }))
    return cfg
end

------------------------------------------------------------------ client

local Client = {}
Client.__index = Client

local function connect(cfg)
    cfg = cfg or readTable(CFG)
    cfg = cfg or autoConfig("client")
    openModems()
    return setmetatable({ cfg = cfg, seq = math.random(1, 1000000000), inbox = {} }, Client)
end

function Client:find()
    if not self.server then
        self.server = rednet.lookup(PROTO, self.cfg.network)
    end
    return self.server
end

-- Returns true and data, or nil and an error
function Client:request(op, fields)
    if not self:find() then
        return nil, t("lab_not_found", { network = self.cfg.network })
    end
    self.seq = self.seq + 1
    local req = fields or {}
    req.kind, req.op, req.seq = "req", op, self.seq
    req.name, req.pass = self.cfg.name, self.cfg.pass
    rednet.send(self.server, req, PROTO)

    local limit = os.clock() + TIMEOUT
    while true do
        local left = limit - os.clock()
        if left <= 0 then break end
        local id, msg = rednet.receive(PROTO, left)
        if id == self.server and type(msg) == "table" then
            if msg.kind == "res" and msg.seq == self.seq then
                if msg.ok then return true, msg.data end
                return nil, msg.err
            elseif msg.kind == "msg" then
                self.inbox[#self.inbox + 1] = msg
            end
        end
    end
    self.server = nil -- look it up again next time
    return nil, t("lab_no_reply")
end

function Client:set(key, value) return self:request("set", { key = key, value = value }) end
function Client:delete(key) return self:request("del", { key = key }) end
function Client:send(to, data) return self:request("send", { to = to, data = data }) end

-- Return the data (get: nil if it does not exist), or nil and the error on failure
function Client:query(op, fields)
    local ok, data = self:request(op, fields)
    if ok then return data end
    return nil, data
end
function Client:get(key) return self:query("get", { key = key }) end
function Client:keys() return self:query("keys") end
function Client:devices() return self:query("devices") end

-- Waits for a message. Returns sender and data (nil if the time runs out)
function Client:receive(timeout)
    local limit = timeout and os.clock() + timeout
    self:request("hello")
    local nextHello = os.clock() + HEARTBEAT
    while true do
        if #self.inbox > 0 then
            local m = table.remove(self.inbox, 1)
            return m.from, m.data
        end
        local now = os.clock()
        if limit and now >= limit then return nil end
        if now >= nextHello then
            self:request("hello")
            nextHello = os.clock() + HEARTBEAT
        else
            local wait = nextHello - now
            if limit then wait = math.min(wait, limit - now) end
            local id, msg = rednet.receive(PROTO, wait)
            if id and id == self.server and type(msg) == "table" and msg.kind == "msg" then
                return msg.from, msg.data
            end
        end
    end
end

-- One sync round. Returns the list of changes, or nil and the error.
-- Compares three versions: local, server, and the last round.
local function syncOnce(net)
    local remote, err = net:query("list")
    if not remote then return nil, err end

    local state = readTable(BASE)
    -- New server or recreated local folder: merge everything instead of deleting
    if not state or state.id ~= remote.id or not fs.isDir(SHARED) then
        state = { id = remote.id, files = {} }
        writeTable(BASE, state)
    end
    fs.makeDir(SHARED)
    local base, here, there = state.files, scan(), remote.files
    local log, dirty = {}, false
    local function note(text) log[#log + 1] = text end
    local function settle(path, hash)
        if base[path] ~= hash then base[path] = hash dirty = true end
    end

    local function pull(path)
        local full = sharedPath(path)
        local data
        if there[path] then
            local got, rerr = net:query("read", { path = path })
            if not got then error(rerr or t("gone_from_server"), 0) end
            data = got
        end
        -- Changed here while downloading: leave it for the next round
        if hashFile(full) ~= here[path] then return end
        if data then
            if here[path] and here[path] ~= base[path] then
                local who = net.cfg.name:gsub("[^%w_-]", "_")
                local copy, n = full .. "." .. who .. ".conflito", 1
                while fs.exists(copy) do
                    n = n + 1
                    copy = full .. "." .. who .. ".conflito" .. n
                end
                fs.copy(full, copy)
                note(t("conflict_copy", { path = copy }))
            end
            writeFile(full, data)
            settle(path, hashOf(data))
            note(t("received", { path = path }))
        else
            fs.delete(full)
            settle(path, nil)
            note(t("deleted_here", { path = path }))
        end
    end

    local function push(path)
        local fields = { path = path, base = there[path] }
        local hash
        if here[path] then
            fields.data = readFile(sharedPath(path))
            hash = hashOf(fields.data)
        end
        local ok, perr = net:request(here[path] and "write" or "remove", fields)
        if not ok then error(perr, 0) end
        settle(path, hash)
        note(hash and t("sent", { path = path }) or t("deleted_on_server", { path = path }))
    end

    local paths = {}
    for _, set in ipairs({ here, there, base }) do
        for path in pairs(set) do paths[path] = true end
    end
    for path in pairs(paths) do
        local l, r, b = here[path], there[path], base[path]
        if l == r then
            settle(path, l)
        else
            -- An edit beats a delete; two different edits become a conflict
            local action = (r == b or r == nil) and l ~= b and push or pull
            if l == nil and r ~= b then action = pull end
            local ok, e = pcall(action, path)
            if not ok then
                if e == "Terminated" then error(e, 0) end
                note(t("sync_error", { path = path, err = tostring(e) }))
            end
        end
    end
    if dirty then writeTable(BASE, state) end
    net.inbox = {}
    return log, nil, remote.version
end

-- Syncs forever, without writing to the screen. A Ctrl+T sent to the program in
-- front also reaches here, and must not stop the loop.
local function runClient(cfg, opts)
    local net = connect(cfg)
    local failed = failureCounter(opts)
    local last
    local nextFetch = 0
    setStatus(t("searching_lab"))
    while true do
        local ok, log, err, version = pcall(syncOnce, net)
        if ok and log then
            setStatus(t("connected_lab", { id = tostring(net.server) }))
        elseif not ok and log ~= "Terminated" then
            setStatus(t("status_error", { err = tostring(log) }))
        elseif ok then
            setStatus(t("no_lab", { err = tostring(err) }))
        end
        local text = not ok and "ERROR " .. tostring(log)
            or not log and "ERROR " .. tostring(err)
            or table.concat(log, "\n")
        if text ~= "" and text ~= last then logLine(text) end
        last = text
        if ok then failed(nil) else failed(log) end

        -- The LAB only announces that a new version exists
        if ok and version and wanted(version) and os.clock() >= nextFetch then
            nextFetch = os.clock() + 60
            local got, program = pcall(fetchUpdate)
            if got and program then upgrade(program, "runClient", cfg, opts) end
        end
        pcall(sleep, SYNC_EVERY)
    end
end

----------------------------------------------------------------- server

local function serve(cfg, opts)
    local say = opts.quiet and logLine or print
    openModems()
    local db = readTable(DB) or {}
    local devices = {}

    local function showDevices()
        local names = {}
        for _, d in pairs(devices) do names[#names + 1] = d.name end
        table.sort(names)
        setStatus(#names == 0 and t("lab_ready_empty")
            or t("lab_ready", { names = table.concat(names, ", ") }))
    end

    local function online(d) return os.clock() - d.seen < ONLINE end

    -- Writes before confirming; if it fails, undoes it in memory
    local function store(key, value)
        local old = db[key]
        db[key] = value
        local ok, err = pcall(writeTable, DB, db)
        if not ok then
            db[key] = old
            error(t("not_saved", { err = tostring(err) }), 0)
        end
    end

    local function needKey(m)
        if type(m.key) ~= "string" or m.key == "" then error(t("invalid_key"), 0) end
        return m.key
    end

    -- A new (or fully deleted) folder gets a new identity, so the clients
    -- merge their files instead of deleting them
    local share = readTable(SHARE_ID)
    local function checkShare()
        if share and fs.isDir(SHARED) then return end
        share = { id = os.getComputerID() .. "-" .. math.random(1, 1000000000) }
        fs.makeDir(SHARED)
        writeTable(SHARE_ID, share)
    end
    checkShare()
    showDevices()

    -- Only changes a file if the client knows its current version
    local function current(m)
        local full = sharedPath(m.path)
        if hashFile(full) ~= m.base then error(t("changed_retrying"), 0) end
        return full
    end

    local quiet = { hello = true, list = true, read = true }
    local ops = {}
    function ops.list()
        checkShare()
        return { id = share.id, files = scan(), version = VERSION }
    end
    function ops.program() return readFile(opts.self) end
    function ops.read(m)
        local full = sharedPath(m.path)
        if not hashFile(full) then error(t("file_missing"), 0) end
        return readFile(full)
    end
    function ops.write(m)
        if type(m.data) ~= "string" then error(t("invalid_content"), 0) end
        writeFile(current(m), m.data)
    end
    function ops.remove(m)
        local full = current(m)
        if fs.exists(full) then fs.delete(full) end
    end
    function ops.hello() return cfg.network end
    function ops.get(m) return db[needKey(m)] end
    function ops.set(m)
        local key = needKey(m)
        if m.value == nil then error(t("empty_value"), 0) end
        store(key, m.value)
    end
    function ops.del(m) store(needKey(m), nil) end
    function ops.keys()
        local list = {}
        for k in pairs(db) do list[#list + 1] = k end
        table.sort(list)
        return list
    end
    function ops.devices()
        local list = {}
        for id, d in pairs(devices) do
            list[#list + 1] = { id = id, name = d.name, online = online(d) }
        end
        table.sort(list, function(a, b) return a.id < b.id end)
        return list
    end
    function ops.send(m, from)
        if m.data == nil then error(t("empty_message"), 0) end
        local count = 0
        for id, d in pairs(devices) do
            local match = d.name == m.to or tostring(id) == tostring(m.to)
            if m.to == "todos" then match = id ~= from end
            if match and d.listen and os.clock() - d.listen < ONLINE then
                rednet.send(id, { kind = "msg", from = m.name, data = m.data }, PROTO)
                count = count + 1
            end
        end
        if count == 0 then error(t("nobody_listening", { name = tostring(m.to) }), 0) end
        return count
    end

    rednet.unhost(PROTO)
    rednet.host(PROTO, cfg.network)
    say(t("server_up", { version = VERSION, network = cfg.network, id = os.getComputerID() }))
    if cfg.pass == "" then say(t("no_password_warning")) end
    say(t("shared_folder", { path = SHARED }))
    if not opts.quiet then print(t("ctrl_t_stop")) end

    while true do
        local id, m = rednet.receive(PROTO)
        if type(m) == "table" and m.kind == "req" then
            local ok, data
            if m.pass ~= cfg.pass then
                ok, data = false, t("wrong_password")
            elseif type(m.name) ~= "string" or #m.name > 64 or type(m.op) ~= "string" or not ops[m.op] then
                ok, data = false, t("invalid_request")
            else
                local d = devices[id] or {}
                devices[id] = d
                local new = d.name ~= m.name
                d.name, d.seen = m.name, os.clock()
                if new then showDevices() end
                if m.op == "hello" then d.listen = d.seen end
                ok, data = pcall(ops[m.op], m, id)
            end
            local res = { kind = "res", seq = m.seq, ok = ok }
            if ok then res.data = data else res.err = tostring(data) end
            rednet.send(id, res, PROTO)
            if not quiet[m.op] or not ok then
                -- cut short: name and key come from outside and would fill the LAB's disk through the log
                say((("#%d %s %s %s"):format(id, tostring(m.name), tostring(m.op),
                    ok and tostring(m.path or m.key or m.to or "") or "ERROR: " .. tostring(data))):sub(1, 160))
            end
        end
    end
end

-- Server plus the update check
local function runServer(cfg, opts)
    local failed = failureCounter(opts)
    while true do
        local text
        local started = os.clock()
        local ok, err = pcall(parallel.waitForAny,
            function() serve(cfg, opts) end,
            function() text = waitForUpdate() end)
        if not ok then
            if not opts.quiet then error(err, 0) end
            if os.clock() - started > 60 then failed(nil) end
            if err ~= "Terminated" then logLine("ERROR server: " .. tostring(err)) end
            failed(err)
            pcall(sleep, 1)
        elseif text then
            upgrade(text, "runServer", cfg, opts)
        end
    end
end

-------------------------------------------------------------- installation

local OLD_STARTUP = "/startup-antigo.lua"

-- Keeps what the user already started, minus the old NexusNet calls
local function keepStartup()
    if not fs.exists("/startup.lua") then return end
    local text = readFile("/startup.lua")
    if text:find("NEXUSNET-AUTO", 1, true) then return end
    if not fs.exists("/startup.bak") then fs.copy("/startup.lua", "/startup.bak") end
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        if line:find("nexusnet", 1, true) then
            local program = line:match("nexusnet%S* share ([^\"']+)")
            line = program and ('shell.run("' .. program .. '")') or ("-- " .. line)
        end
        out[#out + 1] = line
    end
    writeFile(OLD_STARTUP, table.concat(out, "\n"))
    print(t("startup_kept", { path = OLD_STARTUP }))
end

local function drives()
    local list = {}
    for _, name in ipairs(peripheral.getNames()) do
        if peripheral.getType(name) == "drive" then
            local path = peripheral.call(name, "getMountPath")
            if path then list[#list + 1] = "/" .. path end
        end
    end
    return list
end

local function isOurs(path)
    return readFile(path):find("NEXUSNET-AUTO", 1, true) ~= nil
end

-- disk: configuration read from the floppy, if any
-- role: "lab" or "pc" (chosen now), or nil (keeps the current one; new = pc)
local function install(self, role, disk)
    if role and role ~= "lab" and role ~= "pc" then
        error(t("install_usage"), 0)
    end
    openModems()
    if role == "lab" then
        local other = rednet.lookup(PROTO, LAB)
        if other and other ~= os.getComputerID() then
            error(t("lab_exists", { id = other }), 0)
        end
    end
    local cfg = readTable(CFG)
    if role then cfg = autoConfig(role == "lab" and "server" or "client") end
    if not cfg and disk then
        cfg = {
            network = disk.network, pass = disk.pass,
            name = os.getComputerLabel() or ("pc" .. os.getComputerID()),
        }
    end
    cfg = cfg or autoConfig("client")
    cfg.role = cfg.role or "client"
    writeTable(CFG, cfg)

    local program = readFile(self)
    if self ~= HOME and (not fs.exists(HOME) or versionOf(readFile(HOME)) < versionOf(program)) then
        fs.makeDir(fs.getDir(HOME))
        writeFile(HOME, program)
    end
    keepStartup()
    writeFile("/startup.lua", '-- NEXUSNET-AUTO\nshell.run("' .. HOME .. '", "boot")\n')

    fs.makeDir(SHARED)
    if cfg.role == "server" and not fs.exists(SHARED .. "/funcionou.txt") then
        writeFile(SHARED .. "/funcionou.txt", "funcionou")
    end
    for _, path in ipairs(drives()) do
        if fs.exists(path .. "/startup.lua") and not isOurs(path .. "/startup.lua") then
            print(t("disk_startup_warning", { path = path }))
        end
    end
    print(t("installed_as", { role = cfg.role == "server" and "LAB" or "PC '" .. cfg.name .. "'", path = SHARED }))
end

local function makeDisk(self)
    local cfg = readTable(CFG)
    if not cfg then error(t("install_first"), 0) end
    local path = drives()[1]
    if not path then error(t("insert_floppy"), 0) end
    if fs.exists(path .. "/startup.lua") and not isOurs(path .. "/startup.lua") then
        error(t("floppy_has_startup", { path = path }), 0)
    end
    writeFile(path .. "/nexusnet.lua", readFile(self))
    writeTable(path .. "/nexusnet.disk", { network = cfg.network, pass = cfg.pass })
    writeFile(path .. "/startup.lua", '-- NEXUSNET-AUTO\n'
        .. 'local dir = "/" .. fs.getDir(shell.getRunningProgram())\n'
        .. 'if shell.run(dir .. "/nexusnet.lua", "fromdisk", dir) then shell.run("/startup.lua") end\n')
    print(t("floppy_ready", { path = path }))
    print(t("floppy_has_password"))
end

-- Starts NexusNet in the background and leaves the computer free
local function boot(self)
    local cfg = readTable(CFG)
    if not cfg then error(t("run_install"), 0) end
    local run = cfg.role == "server" and runServer or runClient
    parallel.waitForAny(
        function()
            while true do
                -- For example, no modem: log it and try again
                local ok, err = pcall(run, cfg, { self = self, quiet = true })
                if not ok and err ~= "Terminated" then logLine("ERROR " .. tostring(err)) end
                pcall(sleep, 5)
            end
        end,
        function()
            if fs.exists(OLD_STARTUP) then shell.run(OLD_STARTUP) end
            -- CraftOS would only open the /startup folder after this program, which never ends
            if fs.isDir("/startup") then
                local files = fs.list("/startup")
                table.sort(files)
                for _, name in ipairs(files) do
                    if not fs.isDir("/startup/" .. name) then shell.run("/startup/" .. name) end
                end
            end
            while true do
                shell.run("shell")
                sleep(0)
            end
        end)
end

---------------------------------------------------------------- commands

local function show(v)
    if type(v) == "table" then return textutils.serialize(v) end
    return tostring(v)
end

local function help()
    print(t("help_version", { version = VERSION }))
    print("nexusnet install lab|pc    " .. t("help_install"))
    print("nexusnet disk              " .. t("help_disk"))
    print("nexusnet server            " .. t("help_server"))
    print("nexusnet config            " .. t("help_config"))
    print("nexusnet share [programa]  " .. t("help_share"))
    print("nexusnet sync              " .. t("help_sync"))
    print("nexusnet set <chave> <valor>")
    print("nexusnet get <chave>")
    print("nexusnet del <chave>")
    print("nexusnet keys              " .. t("help_keys"))
    print("nexusnet devices           " .. t("help_devices"))
    print("nexusnet send <nome|todos> <texto>")
    print("nexusnet listen            " .. t("help_listen"))
end

local function main(args)
    local cmd = args[1]
    local rest = table.concat(args, " ", 3)
    local need = { set = 3, get = 2, del = 2, send = 3, keys = 1, devices = 1, listen = 1, share = 1, sync = 1 }

    local self = "/" .. shell.getRunningProgram()

    if cmd == "config" then configure() return end
    if cmd == "server" then runServer(readTable(CFG) or autoConfig("server"), { self = self }) return end
    if cmd == "install" then
        install(self, args[2])
        print(t("restarting"))
        sleep(2)
        os.reboot()
        return
    end
    if cmd == "fromdisk" then install(self, nil, readTable(args[2] .. "/nexusnet.disk")) return end
    if cmd == "disk" then makeDisk(self) return end
    if cmd == "boot" then boot(self) return end
    if not need[cmd] or #args < need[cmd] then help() return end

    local net = connect()
    if cmd == "sync" or cmd == "share" then
        local log, err = syncOnce(net)
        if log then
            for _, line in ipairs(log) do print(line) end
            print(t("folder_synced", { path = SHARED }))
        elseif cmd == "sync" then
            error(err, 0)
        else
            print(t("retrying_warning", { err = err }))
        end
        if cmd == "share" then
            -- Syncs in the background while the computer is used normally
            parallel.waitForAny(
                function() runClient(net.cfg, { self = self, quiet = true }) end,
                function() shell.run(table.unpack(#args > 1 and args or { "", "shell" }, 2)) end)
        end
        return
    end
    if cmd == "listen" then
        local ok, err = net:request("hello")
        if not ok then error(err, 0) end
        print(t("listening", { name = net.cfg.name }))
        while true do
            local from, data = net:receive()
            print("<" .. tostring(from) .. "> " .. show(data))
        end
    end

    local fields = { key = args[2] }
    if cmd == "set" then fields.value = rest end
    if cmd == "send" then fields = { to = args[2], data = rest } end
    local ok, data = net:request(cmd, fields)
    if not ok then error(data, 0) end

    if cmd == "get" then
        print(data == nil and t("not_found_value") or show(data))
    elseif cmd == "keys" then
        for _, k in ipairs(data) do print(k) end
    elseif cmd == "devices" then
        for _, d in ipairs(data) do
            print(("#%d %s %s"):format(d.id, d.name, d.online and "online" or "offline"))
        end
    elseif cmd == "send" then
        print(t("sent_to", { target = data }))
    else
        print("OK")
    end
end

local args = { ... }
-- require() calls the file with (module name, path)
if #args == 2 and args[1]:match("nexusnet$") and args[2]:match("nexusnet%.lua$") then
    return { connect = connect, runServer = runServer, runClient = runClient }
end
main(args)
