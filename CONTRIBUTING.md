# Contributing

## Layout

| path | content |
|---|---|
| `install.lua` | installer and updater |
| `src/` | an exact copy of what goes to the computer |
| `src/nexus.lua`, `node.lua`, `doom.lua`, `zap.lua` | launchers |
| `src/nexus/web.lua` | the browser |
| `src/nexus/engine/` | HTML, CSS, layout, painting, forms, images |
| `src/nexus/js/` | JavaScript engine and page APIs ([docs/js-engine.md](docs/js-engine.md)) |
| `src/nexus/node/`, `zap/` | Node-like runtime ([docs/node.md](docs/node.md)), Zap messenger |
| `src/nexus/get.lua`, `i18n.lua`, `lang/` | parts on demand, texts |
| `src/files.txt` | the list the installer downloads |
| `nexusnet/` | shared folder program, with its own installer |
| `relay/` | Java relay: `src/boot` (launcher, tunnel, Doom, GPU), `src/mod` (NeoForge APIs), `src/core` (video and network), `src/doom`, `src/gpu`; `doom/` and `gpu/` build the other jars |
| `apps/` | demo pages and app notes |
| `test/` | tests; `test/sim.lua` is a CraftOS simulator |

## Workflow

- TDD: write the failing test first, see it fail for the right reason, then write the code.
- Keep it small: no option or layer that nobody asked for.
- New code, names, comments, tests and docs in English. Text shown to players goes through i18n.
- Commits in English, [Conventional Commits](https://www.conventionalcommits.org): `fix(net): keep http responses across queued events`.
- Write a comment only to explain a why.

## Tests

### Lua

    sh test/run.sh

Needs `luajit`, `python3` and `curl`. The first run downloads web pages into `test/cache`. It checks that every `.lua` compiles, runs the tests in the list `T=`, then the box layout cases in `test/box`. Logs go to `test/out/`.

A new test goes into `T=`. It must print `OK` and no line containing `falh` (the runner reads both).

CI also runs `node test/zap.mjs` (the Zap server on real Node).

After adding or removing a file under `src/`, regenerate the list:

    cd src && find . -type f ! -name files.txt | sed 's|^\./||' | LC_ALL=C sort > files.txt

Useful: `luajit test/shots.lua <site> 79 38 20` takes pictures of a page into `test/out/`.

### Relay

    sh relay/test.sh         # JDK 21, curl, unzip, sha256sum; builds the jar and tests it
    sh relay/gpu/test.sh     # JDK 22+ and a Vulkan adapter; not run by CI

With LuaJIT installed, `relay/test.sh` also runs the Lua side against a local relay. The Doom and GPU tests use fakes, so they need no WAD or card.

- `relay/build.sh [version]` downloads the dependencies in `deps.txt` (checking SHA-256) and writes `relay/build/nexus-relay.jar`. No Gradle.
- `relay/doom/build.sh [version]` builds `nexus-doom.jar` and its sources jar (Linux x86_64; downloads the wasi-sdk). The engine is [doomgeneric](https://github.com/ozkl/doomgeneric) (GPL) compiled to WebAssembly and run by [Chicory](https://github.com/dylibso/chicory). Our glue in `doom/c` and `doom/java` is GPL-3.0-or-later.
- `relay/gpu/build.sh [version]` builds `nexus-gpu.jar`.
- To see the real Doom as the monitor would: run a relay with Doom on, then `mkdir -p test/out && luajit test/doom_e2e.lua http://127.0.0.1:8791 frames`.
- `luajit test/tv.lua play` drives the player against a relay on port 8791. The film host may answer 429 if you repeat it quickly.

## Lua on the game computer

The game runs Cobalt (Lua 5.2 with parts of 5.3). Tests run on LuaJIT, so keep these in mind:

- A function has at most 200 locals. Stay under 150. The top level of `web.lua` is already large: put new state in a table.
- At most 60 upvalues per function.
- About 7 s without yielding kills the program.
- No JIT: expect it to be 10 to 50 times slower than `luajit -joff`.
- `.lua` files use Latin-1. Read and save them as Latin-1, or write accents as escapes (`\227`).
- Events copy their values: **functions do not survive an event**. Send an id and keep the function in a table.
- Never generate an empty statement (a leading `;`): the LuaJIT used by CI rejects it.

## Size and parts on demand

The computer's disk is 1 MB. The installer strips indentation and comments (`slim` in `get.lua`), and `test/parts.lua` keeps the core under 650,000 bytes.

What only some users need is a part in `M.PARTS` (`src/nexus/get.lua`):

```lua
video = {name = "get.part_video", has = "^nexus/tv%.lua$", "^nexus/tv%.lua$"},
```

`name` is a text key, `has` tells the updater the part is already installed, and the other entries are patterns of its files. Call `need("video")` before loading them. Parts come from the installed version: the installer writes a hash of each file into `/nexus/manifest`, and if the published file changed, the whole installation is updated.

## Adding a text

1. Add the same key to `src/nexus/lang/en.lua` and `pt.lua`, with the same `{placeholders}`. Keys are `group.name`.
2. Use `t("group.name", {value = x})`.
3. `test/i18n.lua` fails if a key is missing on either side.

English is the reserve and part of the core; other languages are downloaded on demand. The language is the setting `nexus.lang`.

**Messages from the relay** carry a code. In Java:

```java
Msg.of("no_site", "No site {host}", "host", host)   // "[no_site host=...] No site ..."
```

Then add `relay.no_site` to both language files. Nexus translates by code and shows the English text if it does not know it.

## Relay requests

The same requests work over HTTP (standalone) and through the mod's `nexus_relay` global, without network or `http.rules`:

```lua
local id = nexus_relay.request("/ok")
local _, n, status, body = os.pullEvent("nexus_relay_response")
```

Video: `/ok`, `/home`, `/search?q=`, `/list?p=` or `?c=`, `/open?v=ID&s=WxH,...&t=s` (YouTube), `/open?u=URL&r=PAGE&s=...` (a site), `/sc/home`, `/sc/search?q=`, `/sc/list?p=ARTIST[/sets/NAME]`, `/open?sc=ARTIST/TRACK&s=...` (SoundCloud), `/c/<sid>/<n>`, `/close/<sid>`; `&e=` in any `/open` picks the sound mode (`normal`, `bass`, `voice`, `night`, `off`: `Tone.java`); disk video: `/up?size=N`, `/up/<id>?at=N` (the piece is the body) and `/open?f=<id>&s=...`. Tunnel, Doom and GPU have their own paths and mod globals.

Design notes:

- FFmpeg is used as libraries (bytedeco, LGPL), not as the `ffmpeg` program, which needs `avdevice` and with it X11 and sound libraries that servers lack.
- YouTube and SoundCloud go through NewPipeExtractor. When one of them changes, update its version in `deps.txt`.
- Addresses chosen by players go only through `Net.java`.

## Releases

The installer downloads from `main`, so **merging to `main` publishes the Lua code**.

1. Raise the number in `src/nexus/version.lua` (the file is just `return N`). Installed browsers compare it with `main` and show the update button.
2. Regenerate `src/files.txt` and run the tests.
3. Commit and push.
4. For the jars, push a `v*` tag (for example `v1.0.0`). CI runs `relay/test.sh`, builds `nexus-relay.jar`, `nexus-doom.jar` and `nexus-gpu.jar` with that version and publishes the GitHub release with SHA-256 files.

GitHub may take a few minutes to serve new files. NexusNet has its own `VERSION` in `nexusnet/nexusnet.lua` ([nexusnet/README.md](nexusnet/README.md)).
