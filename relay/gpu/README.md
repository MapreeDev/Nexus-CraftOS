# nexus-gpu: WebGPU for Nexus pages

The page's JavaScript runs in the Lua engine. Its WebGPU commands travel in batches to the relay, a
graphics card executes them through wgpu-native (Vulkan only), and the frame comes back as monitor
characters (16 colours, 2x3 dots per character), in the same format as Doom.

The card is optional. With none configured, unreachable or lost, `requestAdapter()` resolves to `null`
(or `device.lost` resolves) and the page stays alive.

## Build

    relay/gpu/build.sh          # JDK 22+, curl, unzip: relay/gpu/build/nexus-gpu.jar
    relay/gpu/test.sh           # needs a Vulkan adapter

## Run on the machine that has the card

Needs Java 22+, the Vulkan loader (`libvulkan.so.1`), the vendor's Vulkan driver and a writable
`java.io.tmpdir`. No X11 or Wayland. glibc 2.28 or newer.

    MALLOC_ARENA_MAX=2 NEXUS_GPU_TOKEN=<secret> java -Xmx16m -Xss256k -XX:+UseSerialGC \
      -XX:TieredStopAtLevel=1 -XX:ReservedCodeCacheSize=16m -jar nexus-gpu.jar serve [file.properties]

| key | default | |
|---|---|---|
| `gpu.address`, `gpu.port` | `0.0.0.0`, `8793` | without a token only a loopback address is accepted |
| `gpu.token` | | or `NEXUS_GPU_TOKEN` |
| `gpu.sessions` | 2 | one child process per computer |
| `gpu.memory` | 256 | MB of card memory per session |
| `gpu.heap` | 64 | MB of Java heap per child |
| `gpu.timeout` | 10000 | ms per batch before the child is killed |

A minimal runtime: `jlink --add-modules java.base,java.desktop,jdk.httpserver --strip-debug
--no-man-pages --no-header-files --compress zip-6` (62 MB).

Smoke test from any machine with Python 3:

    NEXUS_GPU_TOKEN=<secret> python3 smoke.py http://host:8793 30

## Point the mod at it

`config/nexus-relay.properties`:

    gpu.url=http://host:8793
    gpu.token=<secret>

For a card in the Minecraft server itself use `gpu.enabled=true` and `gpu.jar=/path/nexus-gpu.jar`
instead. The token never reaches a computer or a log.

## Trust boundary

Everything from the page is hostile. Commands are validated and capped (buffer 128 MB, texture side
4096, canvas 1280x1024, shader 128 KB, vertices and dispatches per batch). Each computer gets its own
process, so a crash or a hang kills only that session. wgpu-native aborts the process on some invalid
input instead of reporting it: the page then sees `device.lost`.

## Not supported

Optional features and extensions, query sets, render bundles, external (video) textures, more than one
visible canvas per page.

## three.js (`WebGPURenderer`), r188

A lit-less cube renders (`MeshBasicNodeMaterial`, `setAnimationLoop`) when the gaps below are patched by
hand. Out of the box it does not load. Missing, in the JavaScript engine and the browser:

1. Script caps in `web.lua`: 400 KB per script and 1 MB per page; three.js needs about 4 MB.
2. The 4 s budget per script entry and the 20 s deadline for module imports.
3. `BigUint64Array` and `BigInt64Array`.
4. The `GPURenderBundleEncoder` global (only tested with `instanceof`).
5. Cost: on a fast PC, under Cobalt, the first frame takes 6 to 15 s and the page about 200 MB more
   heap than a small demo.

Untested: lights, shadows, textures, post-processing and loaders.

## Plan for WebGL2 over the same channel (not started)

1. Keep the transport, the session, the frame format and the canvas painting. Add only a second API.
2. `js/webgl.lua`, loaded on `getContext("webgl2")`, records calls and keeps GL state on the Lua side so
   that `getParameter`, `getError` and location queries never wait for the card.
3. In the child process use a surfaceless EGL context with OpenGL ES 3.0 through the same FFM layer
   (`libEGL`, `libGLESv2`): GLSL ES goes to the driver unchanged, with no shader translator. The cost is
   a second backend next to wgpu and a driver that ships EGL.
4. Answers that depend on the card (compile and link status, attribute and uniform locations) come from
   one round trip at `linkProgram`, exposed to the page through `KHR_parallel_shader_compile` semantics
   or by blocking the script, to be decided with a prototype.
5. Order of work: triangle and textured cube, state and limits, framebuffers, instancing and uniform
   blocks, then three.js `WebGLRenderer` as the acceptance test.
