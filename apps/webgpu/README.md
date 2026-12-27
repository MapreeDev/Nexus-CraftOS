# WebGPU demos for Nexus

They need the GPU on in the relay (`gpu.enabled` or `gpu.url`, see `relay/README.md`).

In the game, copy this folder to a computer with a modem and serve it with Node:

    node webgpu/server.js

Then open `gpu.local` in Nexus on any computer of the network. They are plain web pages, so any HTTP server works,
and they also open in a desktop browser with WebGPU.

- `ship.html`: dodge the blocks; arrow keys or A/D (hold), tap one side or the other; space restarts.
- `triangle`, `cube` and `particles` are the helloTriangle, texturedCube and computeBoids examples from
  [webgpu/webgpu-samples](https://github.com/webgpu/webgpu-samples) (BSD-3-Clause,
  Copyright 2019 WebGPU Samples Contributors), adapted to plain JavaScript without libraries.
