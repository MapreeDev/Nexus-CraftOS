#!/bin/sh
# roda os testes; o primeiro uso baixa as paginas para test/cache
cd "$(dirname "$0")/.." && mkdir -p test/out/js test/out/node && st=0
for f in $(find src install.lua nexusnet -name '*.lua'); do luajit -bl "$f" >/dev/null || st=1; done
T="frame i18n english en install installcli parts webnet html js/errors js/quotes js/prop js/named js/emptystat js/upvalues js/theme js/lostreply js/hydrate js/reactdev js/samelink js/page image imgwait onephoto webp webpl ratio bgimg svgfit icons imgq css js/lib js/lib2 js/dom js/webapi js/utf8 js/fallback js/visible js/cache js/locals js/modules js/apps layout forms contact states app anchor update zoom netpage nexusnet tunnel players js/opt zapcli node/core node/builtins node/http node/browser node/cli node/ws node/craftos node/players node/public media files player home js/fetch shadow svgref imgwidth focus js/audio node/zap node/ticket node/secure floats doom net js/write fulldisk sitedata cors login dns dnsweb node/dns incremental imgsize js/intl js/strip js/hostile gpu js/fastpaths memory"
# um por nucleo (alguns testes medem tempo); cada um deixa a saida em test/out/NOME.log
echo $T | tr ' ' '\n' | xargs -P "$(nproc 2>/dev/null || echo 2)" -I{} sh -c 'luajit test/{}.lua >test/out/{}.log 2>&1; echo $? >test/out/{}.st'
luajit test/box/run.lua >test/out/box.log 2>&1; b=$?
for t in $T; do
  [ "$(cat test/out/$t.st)" = 0 ] && grep -q OK test/out/$t.log && ! grep -qi falh test/out/$t.log && echo "ok    $t" || { echo "FALHA $t"; tail -5 test/out/$t.log; st=1; }
done
[ $b = 0 ] && echo "ok    box" || { echo "FALHA box"; grep -v "^ok" test/out/box.log; st=1; }
exit $st
