#!/bin/sh
# runs the tests; the first run downloads the pages to test/cache
cd "$(dirname "$0")/.." && mkdir -p test/out/js test/out/node && st=0
for f in $(find src install.lua nexusnet -name '*.lua'); do luajit -bl "$f" >/dev/null || st=1; done
T="frame i18n english en install installcli parts evict webnet html js/errors js/quotes js/prop js/named js/emptystat js/upvalues js/theme js/lostreply js/hydrate js/reactdev js/samelink js/page js/dialog js/inserted image imgwait onephoto webp webpl ratio bgimg svgfit hint dots icons imgq css js/lib js/lib2 js/dom js/webapi js/utf8 js/fallback js/visible js/cache js/locals js/modules js/apps layout forms contact states app anchor update zoom netpage nexusnet tunnel players js/opt zapcli node/core node/builtins node/http node/browser node/cli node/ws node/craftos node/players node/public media files player home peripherals sync speakers soundpage fleet fleetpage remote scroll js/animate js/measure js/reenter release js/fetch shadow svgref imgwidth focus js/audio node/zap node/ticket node/secure floats doom net js/write fulldisk sitedata cors login dns dnsweb node/dns node/demos node/services incremental imgsize js/intl js/strip js/hostile gpu js/fastpaths memory stacking scrollbox bigfit cssonce"
# one per core (some tests measure time); each leaves its output in test/out/NAME.log
echo $T | tr ' ' '\n' | xargs -P "$(nproc 2>/dev/null || echo 2)" -I{} sh -c 'luajit test/{}.lua >test/out/{}.log 2>&1; echo $? >test/out/{}.st'
luajit test/box/run.lua >test/out/box.log 2>&1; b=$?
for t in $T; do
  [ "$(cat test/out/$t.st)" = 0 ] && grep -q OK test/out/$t.log && ! grep -qiE "falh|failed:" test/out/$t.log && echo "ok    $t" || { echo "FAIL  $t"; tail -5 test/out/$t.log; st=1; }
done
[ $b = 0 ] && echo "ok    box" || { echo "FAIL  box"; grep -v "^ok" test/out/box.log; st=1; }
exit $st
