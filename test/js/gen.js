// generates the .out files with Node: node test/js/gen.js
process.env.TZ = "UTC";
const fs = require("fs"), path = require("path"), cp = require("child_process"), dir = path.join(__dirname, "cases");
if (process.argv[2]) { globalThis.window = globalThis; require("vm").runInThisContext(fs.readFileSync(process.argv[2], "utf8")); }
else {
  for (const f of fs.readdirSync(dir).filter(f => f.endsWith(".js")))
    fs.writeFileSync(path.join(dir, f.replace(/js$/, "out")), cp.execFileSync(process.execPath, [__filename, path.join(dir, f)], { env: { ...process.env, TZ: "UTC" } }));
  fs.writeFileSync(path.join(__dirname, "modules/main.out"), cp.execFileSync(process.execPath, [path.join(__dirname, "modules/main.js")]));
}
