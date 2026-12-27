#!/bin/sh
# builds relay/doom/build/nexus-doom.jar and nexus-doom-sources.jar (JDK 21, curl, sha256sum, tar and unzip; Linux x86_64)
# usage: relay/doom/build.sh [version]
set -eu
cd "$(dirname "$0")"
version=${1:-0-dev}
mkdir -p build/deps
rm -rf build/out

# everything at the version pinned in deps.txt, with the SHA-256 checked
grep -v '^#' deps.txt | while read -r kind sum url; do
  f=build/deps/${url##*/}
  [ -f "$f" ] || { curl -sSfL --retry 3 -o "$f.part" "$url" && mv "$f.part" "$f"; }
  echo "$sum  $f" | sha256sum -c --quiet -
done
file() { grep "^$1 " deps.txt | while read -r _ _ url; do echo "build/deps/${url##*/}"; done; }

sdk=build/sdk
[ -x $sdk/bin/clang ] || { mkdir -p $sdk && tar xzf "$(file sdk)" -C $sdk --strip-components=1; }

# the Doom code, without what belongs to other platforms, plus the adaptation in c/
src=build/out/c
mkdir -p $src build/out/jar build/out/all
tar xzf "$(file source)" -C build/out
cp build/out/doomgeneric-*/doomgeneric/*.[ch] $src/
(cd $src && rm -f doomgeneric*.[ch] dummy.c icon.c config.h doom.h mus2mid.[ch] gusconf.c i_sound.c i_sdl*.c i_allegro*.c)
cp c/* $src/
cat c/menu_text.inc >> $src/m_menu.c
# the computer's keyboard does not type the saved game's name: without this, an empty menu slot would not save
sed -i 's|savegamestrings\[choice\]\[0\] = 0;|M_snprintf(savegamestrings[choice], SAVESTRINGSIZE, "E%dM%d", gameepisode, gamemap);|' $src/m_menu.c
grep -q '"E%dM%d", gameepisode' $src/m_menu.c || { echo "save game name: m_menu.c changed" >&2; exit 1; }
# nothing without the "any later version" notice (or ours) may get in
for f in $src/*.[ch]; do
  grep -q -e 'any later version' -e 'SPDX-License-Identifier: GPL-3.0-or-later' "$f" || { echo "no license notice: $f" >&2; exit 1; }
done
$sdk/bin/clang --target=wasm32-wasip1 -O2 -w -DNORMALUNIX -DLINUX -D_DEFAULT_SOURCE -DCMAP256 \
  -DDOOMGENERIC_RESX=320 -DDOOMGENERIC_RESY=200 -Wl,-z,stack-size=1048576 -Wl,--wrap=rename -s -o build/out/jar/doom.wasm $src/*.c

# the host is the relay's (the same code the tests use); only WasmDoom is from here
core=../src/core/dev/mapree/nexusrelay
java="java/dev/mapree/nexusrelay/WasmDoom.java ../src/doom/dev/mapree/nexusrelay/*.java $core/Encoder.java $core/Screen.java $core/Dfpwm.java ../src/boot/dev/mapree/nexusrelay/Reply.java ../src/boot/dev/mapree/nexusrelay/Msg.java"
libs=$(file libs | tr '\n' ':')
javac --release 21 -encoding UTF-8 -proc:none -nowarn -d build/out/jar -cp "$libs" $java

# a single jar: the libraries are unpacked inside it
for f in $(file libs); do (cd build/out/all && unzip -qo "../../../$f" -x module-info.class 'META-INF/*'); done
cp -r build/out/all/. build/out/jar/
mkdir -p build/out/jar/META-INF
cp LICENSE NOTICE build/out/jar/META-INF/
printf 'Implementation-Version: %s\n' "$version" > build/out/manifest
jar --create --file build/nexus-doom.jar --main-class dev.mapree.nexusrelay.WasmDoom --manifest build/out/manifest -C build/out/jar .

# sources: the same repository tree, with the Doom code at the version used; "sh relay/doom/build.sh" builds the jar
tree=build/out/sources
mkdir -p $tree/relay/doom/build/deps
cp -r build.sh deps.txt LICENSE NOTICE c java $tree/relay/doom/
cp "$(file source)" $tree/relay/doom/build/deps/
for f in $java; do
  case $f in ../*) to=$tree/relay/${f#../}; mkdir -p "$(dirname "$to")"; cp "$f" "$to" ;; esac
done
jar --create --file build/nexus-doom-sources.jar --no-manifest -C $tree .
ls -l build/nexus-doom.jar build/nexus-doom-sources.jar
