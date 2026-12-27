#!/bin/sh
# gera relay/doom/build/nexus-doom.jar e nexus-doom-sources.jar (JDK 21, curl, sha256sum, tar e unzip; Linux x86_64)
# uso: relay/doom/build.sh [versao]
set -eu
cd "$(dirname "$0")"
version=${1:-0-dev}
mkdir -p build/deps
rm -rf build/out

# tudo na versao fixada em deps.txt, com o SHA-256 conferido
grep -v '^#' deps.txt | while read -r kind sum url; do
  f=build/deps/${url##*/}
  [ -f "$f" ] || { curl -sSfL --retry 3 -o "$f.part" "$url" && mv "$f.part" "$f"; }
  echo "$sum  $f" | sha256sum -c --quiet -
done
file() { grep "^$1 " deps.txt | while read -r _ _ url; do echo "build/deps/${url##*/}"; done; }

sdk=build/sdk
[ -x $sdk/bin/clang ] || { mkdir -p $sdk && tar xzf "$(file sdk)" -C $sdk --strip-components=1; }

# o codigo do Doom, sem o que e de outras plataformas, mais a adaptacao de c/
src=build/out/c
mkdir -p $src build/out/jar build/out/all
tar xzf "$(file source)" -C build/out
cp build/out/doomgeneric-*/doomgeneric/*.[ch] $src/
(cd $src && rm -f doomgeneric*.[ch] dummy.c icon.c config.h doom.h mus2mid.[ch] gusconf.c i_sound.c i_sdl*.c i_allegro*.c)
cp c/* $src/
cat c/menu_text.inc >> $src/m_menu.c
# o teclado do computador nao escreve o nome do jogo salvo: sem isto um espaco vazio do menu nao salva
sed -i 's|savegamestrings\[choice\]\[0\] = 0;|M_snprintf(savegamestrings[choice], SAVESTRINGSIZE, "E%dM%d", gameepisode, gamemap);|' $src/m_menu.c
grep -q '"E%dM%d", gameepisode' $src/m_menu.c || { echo "nome do jogo salvo: m_menu.c mudou" >&2; exit 1; }
# nada sem o aviso "versao posterior" (ou o nosso) pode entrar
for f in $src/*.[ch]; do
  grep -q -e 'any later version' -e 'SPDX-License-Identifier: GPL-3.0-or-later' "$f" || { echo "sem aviso de licenca: $f" >&2; exit 1; }
done
$sdk/bin/clang --target=wasm32-wasip1 -O2 -w -DNORMALUNIX -DLINUX -D_DEFAULT_SOURCE -DCMAP256 \
  -DDOOMGENERIC_RESX=320 -DDOOMGENERIC_RESY=200 -Wl,-z,stack-size=1048576 -Wl,--wrap=rename -s -o build/out/jar/doom.wasm $src/*.c

# o host e do relay (mesmo codigo que os testes usam); so o WasmDoom e daqui
core=../src/core/dev/mapree/nexusrelay
java="java/dev/mapree/nexusrelay/WasmDoom.java ../src/doom/dev/mapree/nexusrelay/*.java $core/Encoder.java $core/Screen.java $core/Dfpwm.java ../src/boot/dev/mapree/nexusrelay/Reply.java"
libs=$(file libs | tr '\n' ':')
javac --release 21 -encoding UTF-8 -proc:none -nowarn -d build/out/jar -cp "$libs" $java

# um jar so: as bibliotecas vao abertas dentro dele
for f in $(file libs); do (cd build/out/all && unzip -qo "../../../$f" -x module-info.class 'META-INF/*'); done
cp -r build/out/all/. build/out/jar/
mkdir -p build/out/jar/META-INF
cp LICENSE NOTICE build/out/jar/META-INF/
printf 'Implementation-Version: %s\n' "$version" > build/out/manifest
jar --create --file build/nexus-doom.jar --main-class dev.mapree.nexusrelay.WasmDoom --manifest build/out/manifest -C build/out/jar .

# fontes: a mesma arvore do repositorio, com o codigo do Doom na versao usada; "sh relay/doom/build.sh" gera o jar
tree=build/out/sources
mkdir -p $tree/relay/doom/build/deps
cp -r build.sh deps.txt LICENSE NOTICE c java $tree/relay/doom/
cp "$(file source)" $tree/relay/doom/build/deps/
for f in $java; do
  case $f in ../*) to=$tree/relay/${f#../}; mkdir -p "$(dirname "$to")"; cp "$f" "$to" ;; esac
done
jar --create --file build/nexus-doom-sources.jar --no-manifest -C $tree .
ls -l build/nexus-doom.jar build/nexus-doom-sources.jar
