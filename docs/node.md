# Programs on the computer: Node, names, players

`node file.js [args]`, `node -e "code"` or just `node` (REPL; `.exit` leaves, Ctrl+T stops) run JavaScript on the computer, without a DOM. It is the same engine as the browser's ([js-engine.md](js-engine.md)).

## Modules

`require` and `import`, `node_modules` and `package.json` (only `main` and `type`), `events`, `path`, `fs`, `util`, `assert`, `url`, `querystring`, `os`, `timers`, `process`, `buffer`, `dns`, `http`/`https`, `ws` and `fetch`.

Not available: `net`/`tls`, `child_process`, `cluster`, full streams, `npm install`, WebAssembly, `import ... with {}`.

## Servers

CC: Tweaked cannot listen on TCP. `server.listen(8080)` serves over the game network (wired or wireless modem): the address is `http://pcN:8080/`, where N is the computer id, and Nexus opens it. `localhost` works without a modem. Bodies up to 256 KB.

WebSocket: the `WebSocket` global (Node and pages) and `require('ws')` with `new WebSocketServer({server})` or `{port}`. On `ws://pcN:port` it goes over the game network, in order, with resend and ping; on the internet it uses CraftOS `http.websocket`. Messages up to 256 KB; a server takes up to 16 connections per computer and 64 in total.

A public address (needs the relay, see [relay/README.md](../relay/README.md#public-addresses-tunnel)):

```js
server.listen(3000, { public: true }, () => console.log(server.publicUrl))
```

Without `public: true` the server only exists in the game network. A tunnel failure is an `error` event with `code` `ETUNNEL`. WebSocket is not available through the public address (426).

## Hardware

`require('craftos')` bridges to the computer's Lua APIs (`peripheral`, `redstone`, `term`, `turtle`, `rednet`, `gps`, `os`, `settings`, `textutils`, `window`, `http`, `shell` and the others). What the computer lacks is `undefined`.

- `nil` is `undefined`; a sequence is an Array (an empty table is `[]`); any other table is an object; a `Buffer` becomes a byte string; several return values become an Array; a Lua error becomes an `Error`; `false, "reason"` returns `false` and leaves the reason in `craftos.lastError`.
- Slow calls return a Promise (`turtle.*`, `commands.*`, `peripheral.call`, peripheral methods except monitors, `sleep`, `read`, `os.pullEvent`, `shell.run`, `gps.locate`, `rednet.receive`, `http.get/post` and others).
- `peripheral.find(type)` returns the first one or `undefined`; `findAll(type)` returns an Array.
- Game events: `craftos.on('redstone', f)`, `await craftos.once('modem_message')`. A listener keeps the program running.

## Names (.local)

A computer that hosts a site can have a name: `http://zap.local`, `ws://zap.local`, or just `zap.local` in the address bar.

```js
server.listen({ port: 80, name: 'zap' })     // fails with EEXIST if someone else has it
const { dns } = require('craftos')
await dns.register('zap', 80)                 // 'zap.local'
await dns.lookup('zap')                       // { name, id, port, host }
await dns.list()                              // the same fields, plus up (online)
await dns.unregister('zap')
require('dns').lookup('zap.local', (e, address) => {})   // 'pc4'
```

Names use `a-z`, `0-9` and `-`, up to 32 characters; `pcN` and `localhost` are reserved.

- **With the relay as a mod**: one registry on the game server. The computer id comes from the game. The first to register keeps the name; closing the program only marks it offline.
- **Without it**: each lookup asks on rednet and the host answers, so the name exists only while the program runs. **It can be faked**: any computer can answer for it.

A page's cookies and storage belong to the name together with the computer behind it: if the name moves to another computer, it starts empty. rednet is not encrypted in either mode.

## Players and identity

Needs the relay as a mod. In JavaScript:

```js
const { players } = require('craftos')
await players.list()        // {uuid, name} of who is online
await players.using()       // who has this computer's screen open
await players.near(8)       // up to 32 blocks, with distance
players.on('join', p => {}) // also 'leave' and 'using'
```

In Lua, `nexus/players.lua` offers the same calls; its events are `nexus_player_join`, `nexus_player_leave` and `nexus_player_using`. Without the mod, the error code is `ENOPLAYERS`.

The server answers, so a program cannot pose as another player. But if `using()` returns more than one name there is no way to tell who typed, and a program can queue fake events on its own computer, so confirm with `using()`.

### Identity ticket

How a server program on another computer learns who the player is, without a password and without trusting the client:

1. The server sends the client a new **challenge** (up to 64 characters).
2. The client calls `players.ticket(serverId, challenge)`. It works only if exactly one player has the screen open.
3. The client sends the ticket to the server, which calls `players.redeem(ticket)` and gets `{uuid, name, from, challenge}`.
4. The server checks `challenge` and replies to `from`.

A ticket has 128 random bits, lasts 60 s, works once and only on computer `serverId`. At most 4 are pending per computer and 256 in total.

It proves the player had computer `from`'s screen open, not that the program there is honest: it can ask for tickets in the name of whoever opens the screen.

### Verified connections

With the mod, Nexus can verify its connection to a `pcN` site when the user approves a sign-in: a random key travels inside an identity ticket, never over rednet, and from then on each request, reply and WebSocket frame carries a counter and an HMAC-SHA256.

- The other side really is the computer in the address, and altered, forged or replayed messages are dropped.
- The server gets `req.socket.player` (`{uuid, name}`). It is `undefined` otherwise: a program that depends on identity must require it.
- Nothing is secret. What came before the approval was not checked. Messages can still be dropped.
- The key lasts until the browser closes; programs on both computers, and the server owner, can read it.
- Only the browser does this. `node` clients and NexusNet do not.
