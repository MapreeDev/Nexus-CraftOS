#!/bin/sh
# gera o jar e roda os testes (sem rede, depois que as dependencias foram baixadas)
set -eu
cd "$(dirname "$0")"
./build.sh
cp=build/out/jar:build/out/core:$(ls build/deps/*.jar | tr '\n' ':')
javac --release 21 -encoding UTF-8 -proc:none -nowarn -d build/out/test -cp "$cp" test/RelayTest.java test/TunnelTest.java test/PlayersTest.java test/stubs/dan200/computercraft/shared/computer/*/*.java
java -Dorg.bytedeco.javacpp.cachedir="$PWD/build/native" -cp "build/out/test:$cp" dev.mapree.nexusrelay.RelayTest test/fixtures build/nexus-relay.jar
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.TunnelTest
java -cp "build/out/test:$cp" dev.mapree.nexusrelay.PlayersTest
