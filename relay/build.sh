#!/bin/sh
# builds relay/build/nexus-relay.jar (needs JDK 21, curl, unzip and sha256sum)
# usage: relay/build.sh [version]
set -eu
cd "$(dirname "$0")"
version=${1:-0-dev}
mkdir -p build/deps
rm -rf build/out

grep -v '^#' deps.txt | while read -r kind sum url; do
  f=build/deps/${url##*/}
  [ -f "$f" ] || { curl -sSfL --retry 3 -o "$f.part" "$url" && mv "$f.part" "$f"; }
  echo "$sum  $f" | sha256sum -c --quiet -
done

files() { grep "^$1 " deps.txt | while read -r _ _ url; do echo "build/deps/${url##*/}"; done; }
path() { files "$1" | tr '\n' ':'; }
javac="javac --release 21 -encoding UTF-8 -proc:none -nowarn"
$javac -d build/out/jar -cp "$(path compile)" src/boot/dev/mapree/nexusrelay/*.java src/mod/dev/mapree/nexusrelay/*.java
$javac -d build/out/core -cp "build/out/jar:$(path libs)" src/core/dev/mapree/nexusrelay/*.java

mkdir -p build/out/jar/libs
jar --create --file build/out/jar/libs/core.jar -C build/out/core .
for f in $(files libs); do cp "$f" build/out/jar/libs/; done
# natives, only what is used: without the ffmpeg/ffprobe programs, avdevice and avfilter
for f in $(files natives); do
  name=$(basename "$f")
  rm -rf build/out/n && mkdir -p build/out/n
  unzip -qo "$f" -d build/out/n
  find build/out/n -type f \( -name 'ffmpeg' -o -name 'ffprobe' -o -name '*.exe' -o -name '*avdevice*' -o -name '*avfilter*' -o -name '*postproc*' \) -delete
  rm -rf build/out/n/META-INF
  jar --create --file "build/out/jar/libs/$name" -C build/out/n .
done

cp -r res/META-INF build/out/jar/
cp LICENSE build/out/jar/META-INF/LICENSE
printf 'Implementation-Version: %s\n' "$version" > build/out/manifest
# the jars inside are already compressed: store them without compressing again
jar --create --no-compress --file build/nexus-relay.jar --main-class dev.mapree.nexusrelay.Boot --manifest build/out/manifest -C build/out/jar .
ls -l build/nexus-relay.jar
