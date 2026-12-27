#!/bin/sh
# gera o jar e roda os testes (sem rede, depois que as dependencias foram baixadas)
set -eu
cd "$(dirname "$0")"
./build.sh
# every run unpacks about 70 MB of natives: keep it out of /tmp (often RAM) and delete it at the end
tmp=$PWD/build/tmp
rm -rf "$tmp"; mkdir -p "$tmp"
trap 'rm -rf "$tmp"' EXIT
cp=build/out/jar:build/out/core:$(ls build/deps/*.jar | tr '\n' ':')
javac --release 21 -encoding UTF-8 -proc:none -nowarn -d build/out/test -cp "$cp" src/doom/dev/mapree/nexusrelay/*.java src/gpu/dev/mapree/nexusrelay/*.java test/*.java test/stubs/dan200/computercraft/shared/computer/*/*.java
java -Djava.io.tmpdir="$tmp" -Dorg.bytedeco.javacpp.cachedir="$PWD/build/native" -cp "build/out/test:$cp" dev.mapree.nexusrelay.RelayTest test/fixtures build/nexus-relay.jar
java -Djava.io.tmpdir="$tmp" -cp "build/out/test:$cp" dev.mapree.nexusrelay.TunnelTest
java -Djava.io.tmpdir="$tmp" -cp "build/out/test:$cp" dev.mapree.nexusrelay.PlayersTest
java -Djava.io.tmpdir="$tmp" -cp "build/out/test:$cp" dev.mapree.nexusrelay.DnsTest
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.MsgTest
# o Doom de mentira: o mesmo host do de verdade, sem o jogo (CI nao baixa WAD nem o codigo do Doom)
rm -rf build/out/fakedoom && mkdir build/out/fakedoom
for d in jar/dev core/dev test/dev; do mkdir -p build/out/fakedoom/dev && cp -r build/out/$d/. build/out/fakedoom/dev/; done
jar --create --file build/fakedoom.jar --main-class dev.mapree.nexusrelay.FakeDoom -C build/out/fakedoom .
java -Djava.io.tmpdir="$tmp" -cp "build/out/test:$cp" dev.mapree.nexusrelay.DoomTest build/fakedoom.jar
# a fake card: the same GpuHost as nexus-gpu.jar, without wgpu (CI has no card; relay/gpu/test.sh tests the real one)
jar --create --file build/fakegpu.jar --main-class dev.mapree.nexusrelay.FakeGpu -C build/out/fakedoom .
java -Djava.io.tmpdir="$tmp" -cp "build/out/test:$cp" dev.mapree.nexusrelay.GpuRelayTest build/fakegpu.jar
