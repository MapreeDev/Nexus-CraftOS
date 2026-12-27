const craftos = require('craftos')
const { peripheral, redstone, rs, turtle, colors } = require('node:craftos')
const http = require('http')
async function main() {
  console.log(craftos.pocket, craftos.commands, craftos.speaker, typeof turtle.forward, rs === redstone)
  console.log(peripheral.getNames(), peripheral.hasType('back', 'fluxcapacitor'), peripheral.find('nada'))
  const flux = peripheral.find('fluxcapacitor')
  console.log(Object.keys(flux).sort())
  console.log(await flux.getFlux(), await flux.setFlux({ power: 7, tags: ['a', 'b'], raw: Buffer.from([0, 255]) }))
  console.log(await flux.pair(), await flux.sparse(), await peripheral.call('back', 'getFlux'))
  console.log(await flux.refuse(), craftos.lastError)
  try { await flux.explode() } catch (e) { console.log(e instanceof Error, e.message) }
  try { redstone.setOutput('nowhere', true) } catch (e) { console.log('sync', e.message) }
  redstone.setOutput('top', true)
  console.log(redstone.getOutput('top'), colors.combine(colors.red, colors.blue), craftos.textutils.serialize([1, 2]))
  const mon = peripheral.find('monitor')
  mon.write('oi')
  console.log(mon.getSize(), craftos.term.redirect(mon) !== undefined)
  const win = craftos.window.create(mon, 1, 1, 3, 3)
  win.write('janela')
  console.log(craftos.term.current() === mon, peripheral.wrap('nada'))

  craftos.once('modem_message').then(a => console.log('modem', a))
  const onRs = () => console.log('redstone mudou')
  craftos.on('redstone', onRs)
  craftos.on('monitor_touch', (side, x, y) => console.log('toque', side, x, y))
  console.log(await craftos.once('key'))

  const server = http.createServer((q, r) => r.end('andando ' + steps)).listen(80)
  let steps = 0
  const walk = async () => { while (steps < 4) { await turtle.forward(); steps++ } console.log('chegou') }
  const walking = walk()
  await craftos.sleep(1)
  console.log(await (await fetch('http://localhost/')).text())
  await walking
  console.log(await turtle.back(), craftos.lastError)
  console.log(await turtle.inspect())
  server.close()
  craftos.removeAllListeners()
}
main()
