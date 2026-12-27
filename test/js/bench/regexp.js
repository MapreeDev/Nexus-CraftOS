// exec in a loop, replace with a function, test and split
var line = "GET /a/b/c?id=42&name=nexus 200 1234ms; POST /login 302 17ms; GET /static/app.js 304 2ms; ";
var log = line.repeat(30);
var acc = 0;
for (let r = 0; r < 40; r++) {
  var re = /(GET|POST) (\S+) (\d{3}) (\d+)ms/g, m;
  while ((m = re.exec(log)) !== null) acc += +m[3] + Number(m[4]) + m[2].length;
  var s = log.replace(/\d+/g, n => String((+n + 1) % 100));
  acc += s.length + (/POST \/login/.test(s) ? 1 : 0) + log.split(/;\s*/).length + log.match(/[a-z]+=\w+/g).length;
}
acc
