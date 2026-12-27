#!/bin/sh
# builds relay/gpu/build/nexus-gpu.jar (JDK 22 or newer, curl, sha256sum and unzip; Linux x86_64)
# usage: relay/gpu/build.sh [version]
set -eu
cd "$(dirname "$0")"
version=${1:-0-dev}
mkdir -p build/deps
rm -rf build/out

grep -v '^#' deps.txt | while read -r sum url; do
  f=build/deps/${url##*/}
  [ -f "$f" ] || { curl -sSfL --retry 3 -o "$f.part" "$url" && mv "$f.part" "$f"; }
  echo "$sum  $f" | sha256sum -c --quiet -
done
mkdir -p build/out/wgpu build/out/jar/native build/out/jar/include build/out/jar/META-INF
unzip -qo build/deps/*.zip -d build/out/wgpu
cp build/out/wgpu/lib/libwgpu_native.so build/out/jar/native/
cp build/out/wgpu/include/webgpu/*.h build/out/jar/include/

# the process is the relay code (the same the tests use) plus wgpu-native
core=../src/core/dev/mapree/nexusrelay
javac --release 22 -encoding UTF-8 -proc:none -nowarn -d build/out/jar java/dev/mapree/nexusrelay/*.java \
  ../src/gpu/dev/mapree/nexusrelay/*.java $core/Encoder.java $core/Screen.java ../src/boot/dev/mapree/nexusrelay/Reply.java ../src/boot/dev/mapree/nexusrelay/Msg.java ../src/boot/dev/mapree/nexusrelay/Child.java \
  ../src/boot/dev/mapree/nexusrelay/Gpu.java ../src/boot/dev/mapree/nexusrelay/GpuConfig.java ../src/boot/dev/mapree/nexusrelay/Boot.java
cp ../LICENSE NOTICE build/out/jar/META-INF/
printf 'Implementation-Version: %s\nEnable-Native-Access: ALL-UNNAMED\n' "$version" > build/out/manifest
jar --create --file build/nexus-gpu.jar --main-class dev.mapree.nexusrelay.GpuMain --manifest build/out/manifest -C build/out/jar .
ls -l build/nexus-gpu.jar
