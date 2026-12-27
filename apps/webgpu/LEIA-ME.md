# Demos de WebGPU para o Nexus

Precisam da placa ligada no relay (`gpu.enabled` ou `gpu.url`, ver `relay/README.md`). São páginas comuns:
sirva a pasta por qualquer servidor HTTP e abra no Nexus (também abrem num navegador com WebGPU).

    python3 -m http.server 8080    # nesta pasta
    nexus http://SEU-SERVIDOR:8080/

- `nave.html`: desvie dos blocos; setas ou A/D, toque de um lado ou do outro, espaço recomeça.
- `triangulo`, `cubo` e `particulas` são os exemplos helloTriangle, texturedCube e computeBoids de
  [webgpu/webgpu-samples](https://github.com/webgpu/webgpu-samples) (BSD-3-Clause,
  Copyright 2019 WebGPU Samples Contributors), adaptados para JavaScript sem bibliotecas.
