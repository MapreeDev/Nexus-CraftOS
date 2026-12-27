#!/bin/sh
# roda os testes; o primeiro uso baixa as paginas para test/cache
cd "$(dirname "$0")/.." && mkdir -p test/out/js && st=0
for f in $(find src install.lua -name '*.lua'); do luajit -bl "$f" >/dev/null || st=1; done
for t in install webnet image webp webpl ratio bgimg imgq css js/lib js/lib2 js/dom js/locals js/modules js/apps layout forms states app update; do
  luajit test/$t.lua >test/out/$t.log 2>&1 && grep -q OK test/out/$t.log && ! grep -qi falh test/out/$t.log && echo "ok    $t" || { echo "FALHA $t"; tail -5 test/out/$t.log; st=1; }
done
luajit test/box/run.lua >test/out/box.log 2>&1 && echo "ok    box" || { echo "FALHA box"; grep -v "^ok" test/out/box.log; st=1; }
exit $st
