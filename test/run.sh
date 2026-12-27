#!/bin/sh
# roda os testes; o primeiro uso baixa as paginas para test/cache
cd "$(dirname "$0")/.." && mkdir -p test/out/js && st=0
for f in $(find src install.lua nexusnet -name '*.lua'); do luajit -bl "$f" >/dev/null || st=1; done
T="install webnet html js/errors js/quotes js/named js/theme js/page image webp webpl ratio bgimg svgfit imgq css js/lib js/lib2 js/dom js/locals js/modules js/apps layout forms states app update zoom netpage nexusnet"
# todos ao mesmo tempo; cada um deixa a saida em test/out/NOME.log
for t in $T; do (luajit test/$t.lua >test/out/$t.log 2>&1; echo $? >test/out/$t.st) & done
luajit test/box/run.lua >test/out/box.log 2>&1; b=$?
wait
for t in $T; do
  [ "$(cat test/out/$t.st)" = 0 ] && grep -q OK test/out/$t.log && ! grep -qi falh test/out/$t.log && echo "ok    $t" || { echo "FALHA $t"; tail -5 test/out/$t.log; st=1; }
done
[ $b = 0 ] && echo "ok    box" || { echo "FALHA box"; grep -v "^ok" test/out/box.log; st=1; }
exit $st
