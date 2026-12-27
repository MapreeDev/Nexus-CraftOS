#!/bin/sh
# gera o jar e roda os testes (sem rede, depois que as dependencias foram baixadas)
set -eu
cd "$(dirname "$0")"
./build.sh
cp=build/out/jar:build/out/core:$(ls build/deps/*.jar | tr '\n' ':')
javac --release 21 -encoding UTF-8 -proc:none -nowarn -d build/out/test -cp "$cp" src/doom/dev/mapree/nexusrelay/*.java src/gpu/dev/mapree/nexusrelay/*.java test/*.java test/stubs/dan200/computercraft/shared/computer/*/*.java
java -Dorg.bytedeco.javacpp.cachedir="$PWD/build/native" -cp "build/out/test:$cp" dev.mapree.nexusrelay.RelayTest test/fixtures build/nexus-relay.jar
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.TunnelTest
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.PlayersTest
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.DnsTest
# o Doom de mentira: o mesmo host do de verdade, sem o jogo (CI nao baixa WAD nem o codigo do Doom)
rm -rf build/out/fakedoom && mkdir build/out/fakedoom
for d in jar/dev core/dev test/dev; do mkdir -p build/out/fakedoom/dev && cp -r build/out/$d/. build/out/fakedoom/dev/; done
jar --create --file build/fakedoom.jar --main-class dev.mapree.nexusrelay.FakeDoom -C build/out/fakedoom .
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.DoomTest build/fakedoom.jar
# a placa de mentira: o mesmo GpuHost do nexus-gpu.jar, sem wgpu (CI nao tem placa; relay/gpu/test.sh testa a de verdade)
jar --create --file build/fakegpu.jar --main-class dev.mapree.nexusrelay.FakeGpu -C build/out/fakedoom .
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.GpuRelayTest build/fakegpu.jar
