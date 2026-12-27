#!/usr/bin/env python3
"""Measures cases/*.html in headless Chrome (800x456) and writes expected.json."""
import json, pathlib, re, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent

# each case becomes a srcdoc iframe (same origin); ids without a box and inline ones are left out
PAGE = """<!doctype html><meta charset=utf-8><body><script>
const cases = %s, out = {}
let left = Object.keys(cases).length
for (const [name, html] of Object.entries(cases)) {
  const f = document.createElement('iframe')
  f.style = 'width:800px;height:456px;border:0;display:block'
  f.onload = () => {
    const boxes = out[name] = {}
    for (const e of f.contentDocument.querySelectorAll('[id]')) {
      const inline = f.contentWindow.getComputedStyle(e).display === 'inline' && !/^(img|svg|video|canvas|iframe)$/i.test(e.tagName)
      if (inline || !e.getClientRects().length) continue
      const r = e.getBoundingClientRect()
      boxes[e.id] = [r.x, r.y, r.width, r.height].map(v => Math.round(v * 100) / 100)
    }
    if (!--left) {
      const pre = document.createElement('pre')
      pre.id = 'result'
      pre.textContent = JSON.stringify(out)
      document.body.replaceChildren(pre)
    }
  }
  f.srcdoc = html
  document.body.append(f)
}
</script>"""


def main():
    cases = {p.stem: p.read_text() for p in sorted((HERE / "cases").glob("*.html"))}
    with tempfile.TemporaryDirectory() as tmp:
        page = pathlib.Path(tmp, "page.html")
        page.write_text(PAGE % json.dumps(cases).replace("</", "<\\/"))
        dom = subprocess.run(
            ["google-chrome-stable", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
             f"--user-data-dir={tmp}/profile", "--window-size=800,456", "--virtual-time-budget=10000",
             "--dump-dom", page.as_uri()],
            capture_output=True, text=True, timeout=60, check=True).stdout
    m = re.search(r'<pre id="result">(.*?)</pre>', dom, re.S)
    if not m:
        sys.exit("Chrome did not return the measurements")
    out = json.loads(m[1])
    # one case per line: run.lua reads it this way, and the diff stays readable
    lines = [f"{json.dumps(n)}: {json.dumps(out[n])}" for n in cases]
    (HERE / "expected.json").write_text("{\n" + ",\n".join(lines) + "\n}\n")
    print(f"{len(out)} cases, {sum(map(len, out.values()))} boxes")


if __name__ == "__main__":
    main()
