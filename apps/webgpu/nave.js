// Nave: desvie dos blocos. Setas ou A/D (segure), toque de um lado ou do outro; espaço recomeça.
;(async () => {
  const g = await inicio()
  if (!g) return
  const { device, canvas, context, format, status } = g
  const module = device.createShaderModule({ code: `
@binding(0) @group(0) var<uniform> camera : mat4x4f;
struct V { @builtin(position) p : vec4f, @location(0) color : vec3f }
@vertex fn vs(@location(0) position : vec3f, @location(1) n : vec3f,
              @location(2) at : vec3f, @location(3) size : vec3f, @location(4) color : vec3f) -> V {
  let light = max(0.35, dot(n, normalize(vec3f(0.3, 0.8, 0.5))) + 0.2);
  return V(camera * vec4f(position * size + at, 1.0), color * min(light, 1.0));
}
@fragment fn fs(v : V) -> @location(0) vec4f { return vec4f(v.color, 1.0); }` })
  const pipeline = device.createRenderPipeline({ layout: 'auto',
    vertex: { module, buffers: [
      { arrayStride: 32, attributes: [{ shaderLocation: 0, offset: 0, format: 'float32x3' }, { shaderLocation: 1, offset: 12, format: 'float32x3' }] },
      { arrayStride: 36, stepMode: 'instance', attributes: [{ shaderLocation: 2, offset: 0, format: 'float32x3' },
        { shaderLocation: 3, offset: 12, format: 'float32x3' }, { shaderLocation: 4, offset: 24, format: 'float32x3' }] }] },
    fragment: { module, targets: [{ format }] },
    primitive: { cullMode: 'back' },
    depthStencil: { depthWriteEnabled: true, depthCompare: 'less', format: 'depth24plus' } })
  const vertices = buffer(device, cubo(), GPUBufferUsage.VERTEX)
  const MAX = 64
  const data = new Float32Array(MAX * 9)
  const instances = device.createBuffer({ size: data.byteLength, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST })
  const camera = device.createBuffer({ size: 64, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST })
  const depth = device.createTexture({ size: [canvas.width, canvas.height], format: 'depth24plus', usage: GPUTextureUsage.RENDER_ATTACHMENT })
  const group = device.createBindGroup({ layout: pipeline.getBindGroupLayout(0), entries: [{ binding: 0, resource: { buffer: camera } }] })
  const projection = perspective(1.0, canvas.width / canvas.height, 0.5, 80)
  device.queue.writeBuffer(camera, 0, multiply(projection, multiply(rotationX(0.33), translation(0, -3.2, -6.5))))

  const held = { left: false, right: false }
  let x, target, speed, rocks, distance, over, last, shown, best = 0
  function restart() {
    x = 0; target = null; speed = 12; distance = 0; over = false; shown = -1
    rocks = []
    for (let i = 0; i < 14; i++) rocks.push(rock(-18 - i * 4.5))
  }
  const rock = z => ({ x: Math.round(Math.random() * 6 - 3) * 1.5, z, w: 0.6 + Math.random() * 0.5 })
  const side = key => key === 'ArrowLeft' || key === 'a' ? 'left' : key === 'ArrowRight' || key === 'd' ? 'right' : null
  addEventListener('keydown', e => {
    if (side(e.key)) { held[side(e.key)] = true; target = null }
    else if (e.key === ' ' && over) restart()
  })
  addEventListener('keyup', e => { if (side(e.key)) held[side(e.key)] = false })
  canvas.addEventListener('click', e => {
    if (over) return restart()
    target = Math.max(-4.5, Math.min(4.5, x + (e.offsetX < canvas.clientWidth / 2 ? -1.5 : 1.5)))
  })

  function step(dt) {
    const steer = (held.right ? 1 : 0) - (held.left ? 1 : 0)
    x += steer * 9 * dt
    if (target !== null) x += Math.max(-9 * dt, Math.min(9 * dt, target - x))
    x = Math.max(-4.5, Math.min(4.5, x))
    speed = Math.min(26, speed + 0.4 * dt)
    distance += speed * dt
    for (const r of rocks) {
      r.z += speed * dt
      if (Math.abs(r.z) < r.w + 0.5 && Math.abs(r.x - x) < r.w + 0.4) over = true
      if (r.z > 5) Object.assign(r, rock(r.z - 14 * 4.5))
    }
  }
  function draw() {
    let n = 0
    const put = (px, py, pz, sx, sy, sz, r, g, b) => { data.set([px, py, pz, sx, sy, sz, r, g, b], n * 9); n++ }
    put(0, -1.1, -35, 5.5, 0.1, 42, 0.05, 0.1, 0.35)
    for (let i = 0; i < 12; i++) {
      const z = -((i * 6 - distance % 6))
      put(-5.6, -0.8, z, 0.2, 0.3, 1.2, 1, 1, 1)
      put(5.6, -0.8, z, 0.2, 0.3, 1.2, 1, 1, 1)
    }
    for (const r of rocks) put(r.x, r.w - 1, r.z, r.w, r.w, r.w, 1, over ? 0.1 : 0.55, 0.05)
    put(x, -0.6, 0, 0.35, 0.25, 0.8, 0.1, 1, 0.3)
    put(x, -0.65, 0.35, 0.9, 0.08, 0.3, 1, 1, 0.1)
    device.queue.writeBuffer(instances, 0, data, 0, n * 9)
    const encoder = device.createCommandEncoder()
    const pass = encoder.beginRenderPass({
      colorAttachments: [{ view: context.getCurrentTexture().createView(), clearValue: [0, 0, 0, 1], loadOp: 'clear', storeOp: 'store' }],
      depthStencilAttachment: { view: depth.createView(), depthClearValue: 1, depthLoadOp: 'clear', depthStoreOp: 'store' } })
    pass.setPipeline(pipeline)
    pass.setBindGroup(0, group)
    pass.setVertexBuffer(0, vertices)
    pass.setVertexBuffer(1, instances)
    pass.draw(36, n)
    pass.end()
    device.queue.submit([encoder.finish()])
  }
  function frame(now) {
    const dt = last === undefined ? 0 : Math.min(0.1, (now - last) / 1000)
    last = now
    if (!over) step(dt)
    draw()
    const points = Math.floor(distance / 10) * 10
    const text = over ? 'Bateu! ' + points + ' pontos (recorde ' + (best = Math.max(best, points)) + '). Espaço ou toque recomeça.'
      : 'Pontos: ' + (points - points % 50)
    if (text !== shown) status.textContent = shown = text
    requestAnimationFrame(frame)
  }
  restart()
  requestAnimationFrame(frame)
})()
