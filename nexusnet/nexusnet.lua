-- NexusNet: servidor central para trocar dados entre computadores (CC: Tweaked).
-- Um computador e o LAB; os outros o encontram sozinhos pelo modem.
-- Em programas: local net = require("/nexusnet").connect()

-- Aumente a cada publicacao: os computadores so trocam por um numero maior.
-- As operacoes "list" e "program" nao podem mudar, senao versoes antigas
-- (a 2 pega o codigo pelo modem) deixam de conseguir se atualizar.
local VERSION = 4
local URL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/nexusnet.lua"
local UPDATE_EVERY = 300            -- segundos entre buscas de versao nova
local HOME = "/server/nexusnet.lua" -- onde o instalador coloca o programa

local PROTO = "nexusnet"
local CFG = "/nexusnet.cfg"
local DB = "/nexusnet.db"
local SHARED = "/shared"            -- pasta compartilhada
local SHARE_ID = "/nexusnet.share"  -- servidor: identidade da pasta
local BASE = "/nexusnet.sync"       -- cliente: estado da ultima sincronizacao
local LOG = "/nexusnet.log"
local STATUS = "/nexusnet.status"   -- lido pela pagina do NexusNet no navegador
local LAB = "lab"                   -- rede usada quando ninguem escolhe outra
local SYNC_EVERY = 2                -- segundos entre sincronizacoes
local TIMEOUT = 3       -- segundos esperando resposta
local HEARTBEAT = 30    -- intervalo do aviso de "estou online"
local ONLINE = 90       -- depois disso sem sinal, conta como offline

local function readTable(path)
    -- Desligou no meio da gravacao: a copia nova ficou no .tmp
    if not fs.exists(path) and fs.exists(path .. ".tmp") then
        fs.move(path .. ".tmp", path)
    end
    if not fs.exists(path) then return nil end
    local f = assert(fs.open(path, "r"))
    local text = f.readAll()
    f.close()
    local t = textutils.unserialize(text)
    if type(t) ~= "table" then
        error("Arquivo corrompido: " .. path, 0)
    end
    return t
end

local function writeTable(path, t)
    local text = textutils.serialize(t)
    local tmp = path .. ".tmp"
    local f, err = fs.open(tmp, "w")
    if not f then error(err or "nao consegui gravar", 0) end
    f.write(text)
    f.close()
    if fs.exists(path) then fs.delete(path) end
    fs.move(tmp, path)
end

-------------------------------------------------------- pasta compartilhada

-- So aceita caminho relativo normal, que nao saia da pasta
local function sharedPath(path)
    if type(path) ~= "string" or path == "" or path:sub(1, 2) == ".."
        or fs.combine("", path) ~= path then
        error("caminho invalido", 0)
    end
    return SHARED .. "/" .. path
end

local function readFile(full)
    local f = assert(fs.open(full, "rb"))
    local data = f.readAll() or ""
    f.close()
    return data
end

-- Grava ao lado e troca no fim: disco cheio nao estraga o arquivo antigo
local function writeFile(full, data)
    local tmp = "/nexusnet.part"
    local f, err = fs.open(tmp, "wb")
    if not f then error(err or "nao consegui gravar", 0) end
    local ok, werr = pcall(f.write, data)
    pcall(f.close)
    if not ok or fs.getSize(tmp) < #data then
        fs.delete(tmp)
        error("sem espaco em disco" .. (werr and " (" .. tostring(werr) .. ")" or ""), 0)
    end
    if fs.isDir(full) then
        fs.delete(tmp)
        error("ja existe uma pasta com esse nome", 0)
    end
    if fs.exists(full) then fs.delete(full) end
    fs.move(tmp, full)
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

-- caminho relativo -> hash, de todos os arquivos da pasta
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
        f.write(text .. "\n")
        f.close()
    end
end

local lastStatus
local function setStatus(text)
    if text == lastStatus then return end
    lastStatus = text
    pcall(writeTable, STATUS, { text = text })
end

------------------------------------------------------------- atualizacao

local function versionOf(text)
    return tonumber(text:match("\nlocal VERSION = (%d+)")) or 0
end

-- Carrega o codigo sem executar comando. Arquivo cortado ou quebrado da erro.
local function loadModule(text)
    local fn, err = load(text, "@nexusnet.lua", "t", _ENV)
    if not fn then error(err, 0) end
    local mod = fn("nexusnet", "nexusnet.lua")
    if type(mod) ~= "table" or not mod.runServer or not mod.runClient then
        error("arquivo incompleto", 0)
    end
    return mod
end

local rejected = {}
local function wanted(version)
    return version > VERSION and not rejected[version]
end

-- Troca o programa e continua na versao nova, sem reiniciar o computador.
-- So retorna se ela falhar; nesse caso a versao atual volta para o disco.
local function upgrade(text, entry, cfg, opts)
    local version = versionOf(text)
    local old = readFile(opts.self)
    local ok, err = pcall(function()
        local mod = loadModule(text)
        writeFile(opts.self, text)
        logLine("atualizado para a versao " .. version)
        mod[entry](cfg, { self = opts.self, quiet = opts.quiet, trial = true })
    end)
    if not ok and err == "Terminated" then error(err, 0) end
    rejected[version] = true
    logLine("versao " .. version .. " falhou, voltei para a " .. VERSION .. ": " .. tostring(err))
    writeFile(opts.self, old)
end

-- Codigo publicado, se for mais novo. Vem sempre da internet, nunca do LAB:
-- um computador estranho fingindo ser o LAB nao consegue mandar programa.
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

-- Conta erros seguidos; uma versao recem-instalada que so da erro desiste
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
        error("Nenhum modem encontrado. Encoste um modem no computador.", 0)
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

-- So para quem quer rede propria ou senha
local function configure()
    local old = readTable(CFG) or {}
    print("Use a MESMA rede e senha em todos os computadores.")
    local cfg = {
        network = ask("Nome da rede", old.network or LAB),
        name = ask("Nome deste computador", old.name or os.getComputerLabel() or ("pc" .. os.getComputerID())),
        pass = ask("Senha (vazio = sem senha)", nil, "*"),
        role = old.role,
    }
    writeTable(CFG, cfg)
    print("Salvo em " .. CFG)
    return cfg
end

------------------------------------------------------------------ cliente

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

-- Devolve true, dados  ou  nil, erro
function Client:request(op, fields)
    if not self:find() then
        return nil, "LAB nao encontrado (rede '" .. self.cfg.network .. "')"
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
    self.server = nil -- procura de novo na proxima vez
    return nil, "LAB nao respondeu"
end

function Client:set(key, value) return self:request("set", { key = key, value = value }) end
function Client:delete(key) return self:request("del", { key = key }) end
function Client:send(to, data) return self:request("send", { to = to, data = data }) end

-- Devolvem o dado (get: nil se nao existir) ou, em caso de falha, nil e o erro
function Client:query(op, fields)
    local ok, data = self:request(op, fields)
    if ok then return data end
    return nil, data
end
function Client:get(key) return self:query("get", { key = key }) end
function Client:keys() return self:query("keys") end
function Client:devices() return self:query("devices") end

-- Espera uma mensagem. Devolve remetente, dados (ou nil se o tempo acabar)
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

-- Uma rodada de sincronizacao. Devolve a lista do que foi feito, ou nil e o erro.
-- Compara tres versoes: a local, a do servidor e a da ultima rodada.
local function syncOnce(net)
    local remote, err = net:query("list")
    if not remote then return nil, err end

    local state = readTable(BASE)
    -- Servidor novo ou pasta local recriada: junta tudo em vez de apagar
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
            if not got then error(rerr or "sumiu do servidor", 0) end
            data = got
        end
        -- Mudou aqui enquanto baixava: deixa para a proxima rodada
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
                note("conflito: sua versao ficou em " .. copy)
            end
            writeFile(full, data)
            settle(path, hashOf(data))
            note("recebido " .. path)
        else
            fs.delete(full)
            settle(path, nil)
            note("apagado aqui " .. path)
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
        note((hash and "enviado " or "apagado no servidor ") .. path)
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
            -- Editar vence apagar; duas edicoes diferentes viram conflito
            local action = (r == b or r == nil) and l ~= b and push or pull
            if l == nil and r ~= b then action = pull end
            local ok, e = pcall(action, path)
            if not ok then
                if e == "Terminated" then error(e, 0) end
                note("ERRO " .. path .. ": " .. tostring(e))
            end
        end
    end
    if dirty then writeTable(BASE, state) end
    net.inbox = {}
    return log, nil, remote.version
end

-- Sincroniza para sempre, sem escrever na tela. O Ctrl+T dado no programa que
-- esta aberto na frente tambem chega aqui, e nao pode parar o laco.
local function runClient(cfg, opts)
    local net = connect(cfg)
    local failed = failureCounter(opts)
    local last
    local nextFetch = 0
    setStatus("Procurando o LAB...")
    while true do
        local ok, log, err, version = pcall(syncOnce, net)
        if ok and log then
            setStatus("Conectado ao LAB (ID " .. tostring(net.server) .. ")")
        elseif not ok and log ~= "Terminated" then
            setStatus("Erro: " .. tostring(log))
        elseif ok then
            setStatus("Sem LAB: " .. tostring(err))
        end
        local text = not ok and "ERRO " .. tostring(log)
            or not log and "ERRO " .. tostring(err)
            or table.concat(log, "\n")
        if text ~= "" and text ~= last then logLine(text) end
        last = text
        if ok then failed(nil) else failed(log) end

        -- O LAB so avisa que ha versao nova
        if ok and version and wanted(version) and os.clock() >= nextFetch then
            nextFetch = os.clock() + 60
            local got, program = pcall(fetchUpdate)
            if got and program then upgrade(program, "runClient", cfg, opts) end
        end
        pcall(sleep, SYNC_EVERY)
    end
end

----------------------------------------------------------------- servidor

local function serve(cfg, opts)
    local say = opts.quiet and logLine or print
    openModems()
    local db = readTable(DB) or {}
    local devices = {}

    local function showDevices()
        local names = {}
        for _, d in pairs(devices) do names[#names + 1] = d.name end
        table.sort(names)
        setStatus(#names == 0 and "LAB ligado, nenhum PC conectado ainda"
            or "LAB ligado. PCs: " .. table.concat(names, ", "))
    end

    local function online(d) return os.clock() - d.seen < ONLINE end

    -- Grava antes de confirmar; se falhar, desfaz na memoria
    local function store(key, value)
        local old = db[key]
        db[key] = value
        local ok, err = pcall(writeTable, DB, db)
        if not ok then
            db[key] = old
            error("nao gravou: " .. tostring(err), 0)
        end
    end

    local function needKey(m)
        if type(m.key) ~= "string" or m.key == "" then error("chave invalida", 0) end
        return m.key
    end

    -- Pasta nova (ou apagada inteira) ganha outra identidade, para os
    -- clientes juntarem os arquivos em vez de apagar os deles
    local share = readTable(SHARE_ID)
    local function checkShare()
        if share and fs.isDir(SHARED) then return end
        share = { id = os.getComputerID() .. "-" .. math.random(1, 1000000000) }
        fs.makeDir(SHARED)
        writeTable(SHARE_ID, share)
    end
    checkShare()
    showDevices()

    -- So altera se o cliente conhece a versao atual
    local function current(m)
        local full = sharedPath(m.path)
        if hashFile(full) ~= m.base then error("mudou no servidor, tentando de novo", 0) end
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
        if not hashFile(full) then error("arquivo nao existe", 0) end
        return readFile(full)
    end
    function ops.write(m)
        if type(m.data) ~= "string" then error("conteudo invalido", 0) end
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
        if m.value == nil then error("valor vazio", 0) end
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
        if m.data == nil then error("mensagem vazia", 0) end
        local count = 0
        for id, d in pairs(devices) do
            local match = d.name == m.to or tostring(id) == tostring(m.to)
            if m.to == "todos" then match = id ~= from end
            if match and d.listen and os.clock() - d.listen < ONLINE then
                rednet.send(id, { kind = "msg", from = m.name, data = m.data }, PROTO)
                count = count + 1
            end
        end
        if count == 0 then error("ninguem ouvindo (nexusnet listen) com o nome '" .. tostring(m.to) .. "'", 0) end
        return count
    end

    rednet.unhost(PROTO)
    rednet.host(PROTO, cfg.network)
    say("NexusNet: versao " .. VERSION .. ", rede '" .. cfg.network .. "' no ar (ID " .. os.getComputerID() .. ")")
    if cfg.pass == "" then say("Aviso: sem senha, qualquer um pode usar.") end
    say("Pasta compartilhada: " .. SHARED)
    if not opts.quiet then print("Ctrl+T para parar.") end

    while true do
        local id, m = rednet.receive(PROTO)
        if type(m) == "table" and m.kind == "req" then
            local ok, data
            if m.pass ~= cfg.pass then
                ok, data = false, "senha errada"
            elseif type(m.name) ~= "string" or #m.name > 64 or type(m.op) ~= "string" or not ops[m.op] then
                ok, data = false, "pedido invalido"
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
                -- cortada: nome e chave vem de fora e encheriam o disco do LAB pelo log
                say((("#%d %s %s %s"):format(id, tostring(m.name), tostring(m.op),
                    ok and tostring(m.path or m.key or m.to or "") or "ERRO: " .. tostring(data))):sub(1, 160))
            end
        end
    end
end

-- Servidor mais a busca de atualizacoes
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
            if err ~= "Terminated" then logLine("ERRO servidor: " .. tostring(err)) end
            failed(err)
            pcall(sleep, 1)
        elseif text then
            upgrade(text, "runServer", cfg, opts)
        end
    end
end

-------------------------------------------------------------- instalacao

local OLD_STARTUP = "/startup-antigo.lua"

-- Mantem o que o usuario ja iniciava, tirando as chamadas antigas ao NexusNet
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
    print("Seu startup foi mantido em " .. OLD_STARTUP)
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

-- disk: configuracao que veio no disquete, se for o caso
-- role: "lab" ou "pc" (escolhido agora) ou nil (mantem o que havia; novo = pc)
local function install(self, role, disk)
    if role and role ~= "lab" and role ~= "pc" then
        error("Use: nexusnet install lab  ou  nexusnet install pc", 0)
    end
    openModems()
    if role == "lab" then
        local other = rednet.lookup(PROTO, LAB)
        if other and other ~= os.getComputerID() then
            error("O computador ID " .. other .. " ja e o LAB. Mude ele para PC comum antes.", 0)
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
            print("AVISO: o disquete " .. path .. " tem startup.lua e roda no lugar do NexusNet. Tire-o do drive.")
        end
    end
    print("Instalado como " .. (cfg.role == "server" and "LAB" or "PC '" .. cfg.name .. "'") .. ". Pasta: " .. SHARED)
end

local function makeDisk(self)
    local cfg = readTable(CFG)
    if not cfg then error("Instale este computador primeiro.", 0) end
    local path = drives()[1]
    if not path then error("Coloque um disquete num drive encostado.", 0) end
    if fs.exists(path .. "/startup.lua") and not isOurs(path .. "/startup.lua") then
        error("O disquete " .. path .. " ja tem um startup.lua seu. Use outro.", 0)
    end
    writeFile(path .. "/nexusnet.lua", readFile(self))
    writeTable(path .. "/nexusnet.disk", { network = cfg.network, pass = cfg.pass })
    writeFile(path .. "/startup.lua", '-- NEXUSNET-AUTO\n'
        .. 'local dir = "/" .. fs.getDir(shell.getRunningProgram())\n'
        .. 'if shell.run(dir .. "/nexusnet.lua", "fromdisk", dir) then shell.run("/startup.lua") end\n')
    print("Pronto: coloque " .. path .. " no drive de cada PC e reinicie o PC.")
    print("A senha da rede esta gravada nele.")
end

-- Liga o NexusNet por tras e deixa o computador livre
local function boot(self)
    local cfg = readTable(CFG)
    if not cfg then error("Rode: nexusnet install", 0) end
    local run = cfg.role == "server" and runServer or runClient
    parallel.waitForAny(
        function()
            while true do
                -- Sem modem, por exemplo: registra e tenta de novo
                local ok, err = pcall(run, cfg, { self = self, quiet = true })
                if not ok and err ~= "Terminated" then logLine("ERRO " .. tostring(err)) end
                pcall(sleep, 5)
            end
        end,
        function()
            if fs.exists(OLD_STARTUP) then shell.run(OLD_STARTUP) end
            -- O CraftOS so abriria a pasta /startup depois deste programa, que nao termina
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

---------------------------------------------------------------- comandos

local function show(v)
    if type(v) == "table" then return textutils.serialize(v) end
    return tostring(v)
end

local function help()
    print("NexusNet versao " .. VERSION)
    print("nexusnet install lab|pc    instala e liga sozinho")
    print("nexusnet disk              grava disquete instalador")
    print("nexusnet server            liga o LAB na tela")
    print("nexusnet config            rede propria e senha")
    print("nexusnet share [programa]  liga a pasta /shared")
    print("nexusnet sync              sincroniza uma vez")
    print("nexusnet set <chave> <valor>")
    print("nexusnet get <chave>")
    print("nexusnet del <chave>")
    print("nexusnet keys              lista as chaves")
    print("nexusnet devices           lista computadores")
    print("nexusnet send <nome|todos> <texto>")
    print("nexusnet listen            mostra mensagens")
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
        print("Reiniciando...")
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
            print("Pasta " .. SHARED .. " em dia.")
        elseif cmd == "sync" then
            error(err, 0)
        else
            print("Aviso: " .. err .. ". Vou continuar tentando.")
        end
        if cmd == "share" then
            -- Sincroniza por tras enquanto o computador e usado normalmente
            parallel.waitForAny(
                function() runClient(net.cfg, { self = self, quiet = true }) end,
                function() shell.run(table.unpack(#args > 1 and args or { "", "shell" }, 2)) end)
        end
        return
    end
    if cmd == "listen" then
        local ok, err = net:request("hello")
        if not ok then error(err, 0) end
        print("Ouvindo como '" .. net.cfg.name .. "'. Ctrl+T para parar.")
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
        print(data == nil and "(nao existe)" or show(data))
    elseif cmd == "keys" then
        for _, k in ipairs(data) do print(k) end
    elseif cmd == "devices" then
        for _, d in ipairs(data) do
            print(("#%d %s %s"):format(d.id, d.name, d.online and "online" or "offline"))
        end
    elseif cmd == "send" then
        print("Enviado para " .. data)
    else
        print("OK")
    end
end

local args = { ... }
-- require() chama o arquivo com (nome do modulo, caminho)
if #args == 2 and args[1]:match("nexusnet$") and args[2]:match("nexusnet%.lua$") then
    return { connect = connect, runServer = runServer, runClient = runClient }
end
main(args)
