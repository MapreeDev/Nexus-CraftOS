#!/bin/sh
# builds the board jar and tests it with this machine's board (Vulkan; does not run in CI)
set -eu
cd "$(dirname "$0")"
./build.sh
out=build/out/test
mkdir -p $out
javac --release 22 -encoding UTF-8 -proc:none -nowarn -d $out -cp build/out/jar test/*.java
if command -v gcc >/dev/null; then java -cp $out:build/out/jar dev.mapree.nexusrelay.AbiTest build/out/wgpu/include $out; fi
timeout 40 java -cp $out:build/out/jar dev.mapree.nexusrelay.GpuTest build/nexus-gpu.jar
