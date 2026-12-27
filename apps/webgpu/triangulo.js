// helloTriangle from webgpu/webgpu-samples (BSD-3, (c) WebGPU Samples Contributors), without TypeScript
;(async () => {
  const g = await inicio()
  if (!g) return
  const { device, context, format } = g
  const module = device.createShaderModule({ code: `
@vertex fn vs(@builtin(vertex_index) i : u32) -> @builtin(position) vec4f {
  var pos = array<vec2f, 3>(vec2(0.0, 0.5), vec2(-0.5, -0.5), vec2(0.5, -0.5));
  return vec4f(pos[i], 0.0, 1.0);
}
@fragment fn fs() -> @location(0) vec4f { return vec4(1.0, 0.0, 0.0, 1.0); }` })
  const pipeline = device.createRenderPipeline({ layout: 'auto', vertex: { module }, fragment: { module, targets: [{ format }] },
    primitive: { topology: 'triangle-list' } })
  function frame() {
    const encoder = device.createCommandEncoder()
    const pass = encoder.beginRenderPass({ colorAttachments: [{ view: context.getCurrentTexture().createView(),
      clearValue: [0, 0, 0, 1], loadOp: 'clear', storeOp: 'store' }] })
    pass.setPipeline(pipeline)
    pass.draw(3)
    pass.end()
    device.queue.submit([encoder.finish()])
    requestAnimationFrame(frame)
  }
  requestAnimationFrame(frame)
})()
