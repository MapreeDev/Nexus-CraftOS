// Shared code for the demos: GPU, canvas and matrices (column by column, as WGSL reads them)
async function inicio() {
  const status = document.getElementById('status')
  const adapter = navigator.gpu && await navigator.gpu.requestAdapter()
  if (!adapter) { status.textContent = 'No WebGPU: turn on the GPU in the relay (gpu.enabled or gpu.url).'; return }
  const device = await adapter.requestDevice()
  device.lost.then(info => { status.textContent = 'The GPU stopped: ' + info.message })
  const canvas = document.querySelector('canvas')
  const context = canvas.getContext('webgpu')
  const format = navigator.gpu.getPreferredCanvasFormat()
  context.configure({ device, format })
  return { device, canvas, context, format, status }
}
function buffer(device, data, usage) {
  const b = device.createBuffer({ size: data.byteLength, usage, mappedAtCreation: true })
  new data.constructor(b.getMappedRange()).set(data)
  b.unmap()
  return b
}
function perspective(fov, aspect, near, far) {
  const f = 1 / Math.tan(fov / 2), r = 1 / (near - far)
  return new Float32Array([f / aspect, 0, 0, 0, 0, f, 0, 0, 0, 0, far * r, -1, 0, 0, near * far * r, 0])
}
function multiply(a, b) {
  const out = new Float32Array(16)
  for (let c = 0; c < 4; c++)
    for (let r = 0; r < 4; r++)
      out[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]
  return out
}
const translation = (x, y, z) => new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1])
function rotationX(a) { const c = Math.cos(a), s = Math.sin(a); return new Float32Array([1, 0, 0, 0, 0, c, s, 0, 0, -s, c, 0, 0, 0, 0, 1]) }
function rotationY(a) { const c = Math.cos(a), s = Math.sin(a); return new Float32Array([c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1]) }
// cube of side 2: 36 vertices of position (xyz), normal (xyz) and uv
function cubo() {
  const out = []
  const faces = [[0, 0, 1], [0, 0, -1], [1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0]]
  for (const n of faces) {
    const u = [n[2] || n[1], 0, -n[0]]
    const v = [n[1] * u[2] - n[2] * u[1], n[2] * u[0] - n[0] * u[2], n[0] * u[1] - n[1] * u[0]]
    for (const [a, b] of [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]) {
      for (let k = 0; k < 3; k++) out.push(n[k] + a * u[k] + b * v[k])
      out.push(n[0], n[1], n[2], (a + 1) / 2, (1 - b) / 2)
    }
  }
  return new Float32Array(out)
}
