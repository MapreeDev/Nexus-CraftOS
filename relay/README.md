# nexus-relay

The optional server side of [Nexus](../README.md). CraftOS cannot decode video or listen on the internet, so the relay does that work: it turns video into text cells (16 colours) and DFPWM audio, publishes HTTP servers that run on in-game computers, runs Doom, and, as a mod, offers a game network DNS and player identity.

One jar, two ways to use it.

## Install as a mod

Needs a NeoForge 1.21.1 server with CC: Tweaked 1.113 or newer.

1. Download `nexus-relay.jar` from the [releases page](https://github.com/MapreeDev/Nexus-CraftOS/releases/latest). `nexus-relay.jar.sha256` is published next to it.
2. Put it in `mods/`.
3. Restart.

Nothing to type in game and no `http.rules` to change: computers reach the relay through a Lua API.

## Run outside the game

Needs Java 21.

    java -Xmx320m -jar nexus-relay.jar [port] [address]      # default: 8791 on 127.0.0.1

On each computer: `set nexus.tv http://relay.example.internal:8791`.

CC: Tweaked blocks private addresses. Allow only the relay, in `computercraft-server.toml`, **before** the `$private` rule:

    [[http.rules]]
    host = "relay.example.internal"
    action = "allow"

This mode has video, public addresses, Doom and the graphics card. It does not have the game network DNS, player identity or saved Doom games: those need the mod.

**It has no password.** Anyone who can reach the port can use it, and each computer only says which id it has. Keep it on an internal network.

## Files and platforms

- Libraries are unpacked on first use to `nexus-relay-cache/`, in the folder Java was started from. Standalone only: `-Dnexusrelay.cache=DIR` moves it.
- Platforms: Linux x86_64 (glibc, so not Alpine images), Windows x86_64 and macOS arm64.
- Conversion runs in a child Java process (`-Xmx320m`, low priority). It starts on the first request, exits after 5 minutes idle and ends with the server.

## Configuration

`config/nexus-relay.properties`, relative to the folder Java was started from. It is read at start: restart after a change. Without the file, only video and player identity are on (plus DNS in the mod).

| key | default | meaning |
|---|---|---|
| `tunnel.enabled` | off | must be `true` to allow public addresses |
| `tunnel.cloudflared` | empty | path to your `cloudflared` executable (quick tunnels) |
| `tunnel.url` | empty | your own public address; see below |
| `tunnel.port` | `8792` | local port used with `tunnel.url` |
| `tunnel.per-computer` | `2` | tunnels per computer |
| `tunnel.total` | `8` | tunnels on the server |
| `tunnel.max-body` | `262144` | largest body in bytes, each way |
| `tunnel.rps` | `20` | requests per second per tunnel |
| `doom.enabled` | off | must be `true` to allow Doom |
| `doom.jar` | empty | path to `nexus-doom.jar` |
| `doom.wad` | empty | path to a WAD file |
| `doom.sessions` | `2` | games at the same time |
| `doom.memory` | `96` | Java heap per game, MB |
| `gpu.url` | empty | address of a `nexus-gpu` server on another machine |
| `gpu.token` | empty | shared secret for `gpu.url` |
| `gpu.enabled` | off | `true` to use a card in this machine |
| `gpu.jar` | empty | path to `nexus-gpu.jar` |
| `gpu.sessions` | `2` | sessions at the same time |
| `gpu.memory` | `256` | card memory per session, MB |
| `gpu.heap` | `64` | Java heap per session, MB |
| `gpu.timeout` | `10000` | milliseconds per batch before the session is killed |
| `players.enabled` | `true` | player list and identity (mod only) |

## Video

Sources: YouTube, SoundCloud (the cover stays on the screen), videos on other sites (MP4, WebM, TS and others), HLS (including live), DASH (on demand only), and files from a computer's disk.

Limits:

- 4 videos at the same time on the server, 8 requests in flight per computer.
- From a site: 2 GB, 6 hours, 1080p, playlists up to 2 MB, 5 redirects.
- From a computer's disk: 8 MB per file; the relay holds at most 4 uploads and 16 MB, for up to 5 idle minutes. Playlists sent this way are refused.
- DASH: one period; no live; no DRM.

Not supported, and not worked around: DRM, logins, captchas, robot checks and site blocks. YouTube may ask for a robot check; the player then shows an error.

The player chooses the address, so all of that traffic goes through the relay's own network code: only `http` and `https`, every resolved IP must be public (no loopback, private, link-local or cloud metadata addresses), and every redirect, segment and key is checked again. FFmpeg opens no connection or file of its own for these.

## Public addresses (tunnel)

A program on a computer can answer HTTP requests from the internet. The computer asks the relay for the next request and replies; nothing connects into the game server's network.

**Off by default.**

    tunnel.enabled=true
    tunnel.cloudflared=/usr/local/bin/cloudflared

- **Quick tunnel** (above): no Cloudflare account. Each tunnel has its own `cloudflared` process and a random `https://....trycloudflare.com` address that changes every time. Cloudflare offers these [for testing](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/), with no uptime promise. Install `cloudflared` yourself; the relay downloads nothing. It gets its own configuration file, so the routes in your `config.yml` never apply.
- **Your own address**: point your tunnel or proxy at `127.0.0.1:8792` and set `tunnel.url=https://tun.example.com` (each server gets a path) or `tunnel.url=https://*.example.com` (each one gets a subdomain; better for pages with absolute links). The relay starts no process.

Limits: a request waits up to 30 s (504); 16 pending per tunnel and `tunnel.rps` per second (429); body up to `tunnel.max-body` (413 on the way in, 502 on the way out); 100 headers or 16 KB (431). Plain HTTP only: no WebSocket, no streaming. A tunnel closes on `close()`, when the computer shuts down (mod) or about 40 s after the program stops serving.

**Risks.** Anyone with the address reaches whatever the player's program answers: there is no password. The traffic leaves through your IP and your account, so you answer for it, but the content is the players'. The log records which computer id opened and closed each address. Without the mod, the id is only what the computer says, and whoever reaches the relay port can open tunnels.

To turn it off, remove `tunnel.enabled=true` and restart.

## Doom

`doom` on a computer opens classic Doom on the Advanced Monitor and on the computer, with sound if there is a speaker. The game runs on the server, one Java process per computer.

**Off by default.**

1. Download `nexus-doom.jar` from the release. Keep it **outside** `mods/`: it is not a mod.
2. Get a WAD. The relay downloads none. [Freedoom](https://github.com/freedoom/freedoom/releases/tag/v0.13.0) is free (`freedoom1.wad`); your own Doom WAD also works.
3. Configure and restart:

```
doom.enabled=true
doom.jar=/srv/minecraft/nexus-doom.jar
doom.wad=/srv/minecraft/freedoom1.wad
```

A separate process means a crash or a full heap in the game does not take the server down.

| key | action |
|---|---|
| arrows, W S | move and turn (choose, in menus) |
| A D | strafe |
| Ctrl or F | fire |
| Space or E | use (doors) |
| Shift | run |
| 1 to 7 | weapons |
| Enter, Y, N | confirm |
| Backspace | menu (CC: Tweaked keeps Esc for itself) |
| Tab | map |
| M | music off and on |
| hold Q, or Ctrl+T | quit |

With Ctrl held, use the arrows: holding Ctrl+S shuts the computer down and Ctrl+R restarts it. A monitor also takes touches, on a 3x3 grid.

A game closes when the program exits, the computer shuts down or it asks for no frame for 15 s. One per computer.

**Saved games** (mod only) go to `nexus-relay-doom-saves/<WAD name>/<computer id>/`: the 6 menu slots, up to 1 MiB each, for at most 128 computers. Computer ids start over in a new world, so delete the folder when you change worlds.

## Game network DNS (mod only)

One registry for the whole server, used for `name.local`. The owner of a name is the computer id that the game reports, so nobody registers in another's name. It is kept in `nexus-relay-dns.txt` in the server folder, not in the world: delete it when you change worlds. Up to 8 names per computer and 512 in total; a name offline for 30 days is released. Programmer's view: [docs/node.md](../docs/node.md#names-local).

## Players (mod only)

Programs can read who is online, who is near a computer (up to 32 blocks) and who has that computer's screen open: name and uuid, read only. Position, inventory and IP never leave the server. Several computers together can estimate where a player is from the distances. On by default; `players.enabled=false` turns it off. Programmer's view: [docs/node.md](../docs/node.md#players-and-identity).

CC: Tweaked has no public API for "who has this screen open", so the mod reads its internals by reflection. If a new version changes them, the calls fail with a reason.

## Graphics card (optional)

Pages that use WebGPU need a second process, `nexus-gpu.jar`. Without it they are told there is no adapter and keep working. Get it from the [releases page](https://github.com/MapreeDev/Nexus-CraftOS/releases/latest) (Linux x86-64, Java 22 or newer); details in [gpu/README.md](gpu/README.md).

It needs Linux x86_64, **Java 22 or newer**, glibc 2.28 or newer and a Vulkan driver.

**Card in the game server machine.** The session runs with the server's own Java, so the server must run on Java 22 or newer.

    gpu.enabled=true
    gpu.jar=/srv/minecraft/nexus-gpu.jar

**Card in another machine.** On that machine:

    NEXUS_GPU_TOKEN=<secret> java -jar nexus-gpu.jar serve [file.properties]

It listens on `0.0.0.0:8793` (`gpu.address` and `gpu.port` in that file) and accepts `gpu.sessions`, `gpu.memory`, `gpu.heap` and `gpu.timeout`. Without a token it only accepts a loopback address. Then, on the relay:

    gpu.url=http://gpu.example.internal:8793
    gpu.token=<secret>

The token never reaches a computer or a log. The connection is plain HTTP, so keep it on a trusted network.

## Security checklist

- Keep the standalone relay and `nexus-gpu` on internal networks.
- Turn on tunnels and Doom only if you want players to use them.
- Page content sent to the card is hostile input. It is validated and capped, and each computer gets its own process, but it still reaches your graphics driver.

## Licences

NewPipeExtractor is GPL-3.0, so `nexus-relay.jar` is distributed under **GPL-3.0-or-later** ([LICENSE](LICENSE)), and so is the code in this folder. The Doom jar is built from GPL code; its sources are published with each release.

| dependency | licence |
|---|---|
| NewPipeExtractor | GPL-3.0-or-later |
| FFmpeg 7.1 (bytedeco LGPL build) | LGPL-3.0 |
| JavaCPP and FFmpeg presets | Apache-2.0 |
| Kotlin stdlib | Apache-2.0 |
| nanojson | MIT or Apache-2.0 |
| jsoup | MIT |
| Rhino | MPL-2.0 |
| protobuf-javalite | BSD-3-Clause |

The free films on the video home page are from the Blender Foundation (CC BY).

Building and testing: [CONTRIBUTING.md](../CONTRIBUTING.md#relay).
