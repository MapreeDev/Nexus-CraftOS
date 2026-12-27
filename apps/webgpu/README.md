# WebGPU demos for Nexus

They need the GPU on in the relay (`gpu.enabled` or `gpu.url`, see `relay/README.md`). They are plain web pages:
serve the folder with any HTTP server and open it in Nexus (they also open in a browser with WebGPU).

    python3 -m http.server 8080    # in this folder
    nexus http://YOUR-SERVER:8080/

- `nave.html`: dodge the blocks; arrow keys or A/D (hold), tap one side or the other; space restarts.
- `triangulo`, `cubo` and `particulas` are the helloTriangle, texturedCube and computeBoids examples from
  [webgpu/webgpu-samples](https://github.com/webgpu/webgpu-samples) (BSD-3-Clause,
  Copyright 2019 WebGPU Samples Contributors), adapted to plain JavaScript without libraries.
