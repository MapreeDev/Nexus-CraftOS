-- apps/webgpu on the in-game Node: a computer serves the demos at http://gpu.local
package.path = "./?.lua;" .. package.path
local S = require("test/node/sim")
local files = {["/client.js"] = [[
(async () => {
  for (const p of ['/', '/base.js', '/cube.png', '/server.js', '/../client.js', '/nothing']) {
    const r = await fetch('http://pc1' + p), b = Buffer.from(await r.arrayBuffer())
    console.log(p, r.status, r.headers.get('content-type'), b.length)
  }
})()]]}
local want = {}
for name, kind in pairs({["index.html"] = "text/html; charset=utf-8", ["base.js"] = "text/javascript", ["cube.png"] = "image/png", ["server.js"] = "text/javascript"}) do
  local f = assert(io.open("apps/webgpu/" .. name, "rb"), name) local s = f:read("*a") f:close()
  files["/webgpu/" .. name] = s
  want[name] = "200 " .. kind .. " " .. #s
end
local W = S.world()
local server, client = W.computer(1, {files = files}), W.computer(2, {files = files})
server.node("/webgpu/server.js")
W.run(3000)
S.has(server.text(), "http://pc1", "says where it is")
client.node("/client.js")
W.run(20000)
S.has(client.text(), "/ " .. want["index.html"], "index")
S.has(client.text(), "/base.js " .. want["base.js"], "script")
S.has(client.text(), "/cube.png " .. want["cube.png"], "picture arrives whole")
S.has(client.text(), "/../client.js 404", "nothing outside the folder")
S.has(client.text(), "/nothing 404", "missing file")
S.done("DEMOS")
