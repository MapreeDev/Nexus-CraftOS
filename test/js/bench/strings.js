// charCodeAt, slices, concatenation, split/join and Math
var words = "o rato roeu a roupa do rei de roma e a rainha com raiva resolveu remendar".split(" ");
function hash(s) {
  var h = 2166136261;
  for (let i = 0; i < s.length; i++) { h = h ^ s.charCodeAt(i); h = (h + (h << 1) + (h << 4) + (h << 7) + (h << 8) + (h << 24)) >>> 0; }
  return h;
}
var text = "", acc = 0;
for (let i = 0; i < 2500; i++) {
  var w = words[i % words.length];
  text += w + (i % 9 == 8 ? ". " : " ");
}
for (let r = 0; r < 30; r++) {
  var parts = text.split(" ");
  var counts = {};
  for (const w of parts) counts[w] = (counts[w] || 0) + 1;
  var up = parts.map(w => w.charAt(0).toUpperCase() + w.slice(1)).join("-");
  acc += hash(up) % 100000 + Object.keys(counts).length + up.indexOf("Remendar") + text.substring(10, 40).length;
  acc += `${parts.length}:${up.length}`.length + Math.floor(Math.abs(-up.length / 3)) + Math.max(r, 2) + Math.min(r, 1);
}
acc
