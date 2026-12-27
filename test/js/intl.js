// saida esperada em intl.out: TZ=America/Sao_Paulo node intl.js > intl.out
const d = new Date(Date.UTC(2024, 2, 5, 18, 4, 9));
const p = (...x) => console.log(x.join("|"));
for (const l of ["en-US", "pt-BR"]) {
  for (const o of [{}, {dateStyle: "full"}, {dateStyle: "long"}, {dateStyle: "medium"}, {dateStyle: "short"}, {timeStyle: "full"}, {timeStyle: "long"}, {timeStyle: "medium"}, {timeStyle: "short"},
    {dateStyle: "medium", timeStyle: "short"}, {dateStyle: "long", timeStyle: "short"}, {dateStyle: "full", timeStyle: "medium"}, {year: "numeric", month: "long"}, {month: "long", day: "numeric"}, {month: "short", day: "numeric"},
    {year: "numeric", month: "short", day: "numeric"}, {weekday: "short", month: "short", day: "numeric"}, {weekday: "long"}, {month: "long"}, {month: "short"}, {year: "numeric"}, {day: "numeric"},
    {month: "2-digit", day: "2-digit", year: "numeric"}, {year: "2-digit", month: "numeric", day: "numeric"}, {month: "numeric", day: "numeric"}, {month: "numeric", year: "numeric"}, {hour: "numeric"},
    {hour: "2-digit", minute: "2-digit"}, {hour: "numeric", minute: "2-digit", second: "2-digit"}, {hour: "2-digit", minute: "2-digit", hour12: false}, {year: "numeric", month: "numeric", day: "numeric", hour: "numeric", minute: "numeric"},
    {month: "short", day: "numeric", hour: "numeric", minute: "2-digit"}, {weekday: "long", year: "numeric", month: "long", day: "numeric"}, {timeZoneName: "short"}, {month: "short", year: "numeric"}, {weekday: "short"},
    {month: "narrow"}, {year: "numeric", month: "long", day: "2-digit"}, {minute: "2-digit", second: "2-digit"}, {timeZone: "UTC", dateStyle: "short", timeStyle: "long"}]) p(new Intl.DateTimeFormat(l, o).format(d));
  p(d.toLocaleDateString(l), d.toLocaleTimeString(l), d.toLocaleString(l), d.toLocaleDateString(l, {month: "long"}), d.toLocaleTimeString(l, {hour: "2-digit", minute: "2-digit"}));
  const n = (x, o) => new Intl.NumberFormat(l, o).format(x);
  p(n(1234567.891), n(0.5, {style: "percent"}), n(0.12345, {style: "percent", maximumFractionDigits: 1}), n(-1234.5, {style: "currency", currency: "BRL"}), n(1234.5, {style: "currency", currency: "USD"}), n(5, {style: "currency", currency: "EUR"}), n(5, {style: "currency", currency: "JPY"}), n(2, {style: "currency", currency: "GBP"}), n(7, {style: "currency", currency: "USD", currencyDisplay: "code"}));
  p(n(1234, {notation: "compact"}), n(1500000, {notation: "compact"}), n(25300, {notation: "compact"}), n(999999, {notation: "compact"}), n(2e9, {notation: "compact"}), n(1000, {notation: "compact", compactDisplay: "long"}), n(2000000, {notation: "compact", compactDisplay: "long"}), n(7, {notation: "compact"}), n(100000, {notation: "compact"}));
  p(n(1.005, {maximumFractionDigits: 2}), n(2.5, {maximumFractionDigits: 0}), n(3, {minimumIntegerDigits: 2}), n(1234.5678, {maximumSignificantDigits: 3}), n(5, {minimumFractionDigits: 2}), n(-0), n(NaN), n(5, {signDisplay: "always"}), n(1000, {useGrouping: false}), n(1e21), n(1234n));
  for (const q of new Intl.NumberFormat(l, {style: "currency", currency: "BRL"}).formatToParts(-1234.5)) p(q.type, q.value);
  for (const q of new Intl.DateTimeFormat(l, {dateStyle: "medium", timeStyle: "short"}).formatToParts(d)) p(q.type, q.value);
  const r = new Intl.RelativeTimeFormat(l), a = new Intl.RelativeTimeFormat(l, {numeric: "auto"}), s = new Intl.RelativeTimeFormat(l, {style: "short"});
  for (const u of ["second", "minute", "hour", "day", "week", "month", "quarter", "year"]) p(r.format(1, u), r.format(-1, u), r.format(2, u + "s"), r.format(-1500, u), a.format(1, u), a.format(0, u), a.format(-1, u), a.format(-2, u), a.format(2, u), s.format(-2, u), s.format(1, u));
  for (const t of ["conjunction", "disjunction", "unit"]) for (const st of ["long", "short", "narrow"]) { const f = new Intl.ListFormat(l, {type: t, style: st}); p(f.format(["a"]), f.format(["a", "b"]), f.format(["a", "b", "c"]), f.format(new Set(["x", "y"]))); }
  p([0, 1, 2, 3, 4, 11, 21, 22, 23, 101, 1.5, 0.5, 1000000].map(x => new Intl.PluralRules(l).select(x)));
  p([0, 1, 2, 3, 4, 11, 21, 22, 23, 101, 112].map(x => new Intl.PluralRules(l, {type: "ordinal"}).select(x)));
  p(["b", "a", "Z", "\xe1", "A", "a1", "a10", "a2", "_x", " ", ".", "9", "\xe9", "e", "f", "E", "ab", "a b", "c", "\xe7", "d"].sort(new Intl.Collator(l).compare));
  p(["a1", "a10", "a2", "a02"].sort(new Intl.Collator(l, {numeric: true}).compare));
  p(new Intl.Collator(l, {sensitivity: "base"}).compare("a", "\xc1"), new Intl.Collator(l, {sensitivity: "accent"}).compare("a", "\xc1"), "resume".localeCompare("r\xe9sum\xe9", l), "a".localeCompare("A", l), "b".localeCompare("a"), "a".localeCompare("a"));
  p((1234567.5).toLocaleString(l), (0.25).toLocaleString(l, {style: "percent"}), [1234.5, "x"].toLocaleString(l));
  const o = new Intl.NumberFormat(l, {style: "currency", currency: "BRL"}).resolvedOptions();
  p(o.locale, o.style, o.currency, o.minimumFractionDigits, o.maximumFractionDigits);
}
const ro = new Intl.DateTimeFormat().resolvedOptions();
p(typeof ro.timeZone, Intl.NumberFormat.supportedLocalesOf(["pt-BR", "xx"]).join(), Intl.DateTimeFormat.supportedLocalesOf("en-US").length, Intl.getCanonicalLocales("EN-us").join());
const lc = new Intl.Locale("pt-BR");
p(lc.language, lc.region, String(lc), lc.baseName);
const nf = new Intl.NumberFormat("en-US"), f = nf.format;
p(f(1000), nf instanceof Intl.NumberFormat, Intl.NumberFormat("pt-BR").format(1.5), typeof Intl.PluralRules, "Intl" in globalThis, Object.prototype.toString.call(Intl));
