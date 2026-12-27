const fs = require('fs')
const path = require('path')
const dir = path.join(__dirname, 'tmp-fs')
fs.rmSync(dir, { recursive: true, force: true })
fs.mkdirSync(path.join(dir, 'a', 'b'), { recursive: true })
const f = path.join(dir, 'a', 'f.txt')
fs.writeFileSync(f, 'ol\u00e1\n')
fs.appendFileSync(f, 'fim')
console.log(fs.readFileSync(f, 'utf8'), fs.readFileSync(f).length, fs.readFileSync(f, { encoding: 'hex' }))
console.log(fs.existsSync(f), fs.existsSync(f + 'x'), fs.statSync(f).isFile(), fs.statSync(dir).isDirectory(), fs.statSync(f).size)
console.log(fs.readdirSync(path.join(dir, 'a')), fs.readdirSync(dir, { withFileTypes: true }).map(d => [d.name, d.isDirectory()]))
fs.writeFileSync(path.join(dir, 'bin'), Buffer.from([0, 255, 10]))
console.log(fs.readFileSync(path.join(dir, 'bin')))
fs.copyFileSync(f, f + '.copy'); fs.renameSync(f + '.copy', f + '.moved'); fs.unlinkSync(f + '.moved')
for (const g of [() => fs.readFileSync(path.join(dir, 'no')), () => fs.mkdirSync(dir), () => fs.rmdirSync(dir), () => fs.readdirSync(f)]) {
  try { g() } catch (e) { console.log(e.code, e.syscall) }
}
fs.readFile(f, 'utf8', (err, s) => {
  console.log('callback', err, s.length)
  fs.readFile('/nao/existe', err => {
    console.log('callback', err.code)
    main()
  })
})
console.log('antes do callback')
async function main() {
  // renomear ou copiar por cima de uma pasta nao pode apagar o que ela tem
  const full = path.join(dir, 'cheia'), loose = path.join(dir, 'solto'), other = path.join(dir, 'outra')
  fs.mkdirSync(path.join(full, 'sub'), { recursive: true })
  fs.writeFileSync(loose, 'x')
  fs.mkdirSync(other)
  for (const [op, from] of [['renameSync', loose], ['copyFileSync', loose], ['renameSync', other]]) {
    try { fs[op](from, full); console.log(op, 'passou') } catch (e) { console.log(op, e.code, fs.existsSync(path.join(full, 'sub'))) }
  }
  for (const p of [full, loose, other]) fs.rmSync(p, { recursive: true })
  const p = require('fs/promises')
  await p.writeFile(f, 'promessa')
  console.log(await fs.promises.readFile(f, 'utf-8'), (await p.stat(f)).size, await p.readdir(dir))
  await p.rm(dir, { recursive: true })
  console.log(fs.existsSync(dir))
}
