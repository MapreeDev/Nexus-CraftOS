// texturedCube from webgpu/webgpu-samples (BSD-3, (c) WebGPU Samples Contributors), without TypeScript or wgpu-matrix
;(async () => {
  const g = await inicio()
  if (!g) return
  const { device, canvas, context, format } = g
  const vertices = buffer(device, cubo(), GPUBufferUsage.VERTEX)
  const module = device.createShaderModule({ code: `
@binding(0) @group(0) var<uniform> mvp : mat4x4f;
@binding(1) @group(0) var mySampler : sampler;
@binding(2) @group(0) var myTexture : texture_2d<f32>;
struct V { @builtin(position) p : vec4f, @location(0) uv : vec2f, @location(1) n : vec3f }
@vertex fn vs(@location(0) position : vec3f, @location(1) n : vec3f, @location(2) uv : vec2f) -> V {
  return V(mvp * vec4f(position, 1.0), uv, n);
}
@fragment fn fs(v : V) -> @location(0) vec4f {
  let light = 0.75 + 0.25 * abs(v.n.x) + 0.1 * v.n.y;
  return textureSample(myTexture, mySampler, v.uv) * vec4f(light, light, light, 1.0);
}` })
  const pipeline = device.createRenderPipeline({ layout: 'auto',
    vertex: { module, buffers: [{ arrayStride: 32, attributes: [
      { shaderLocation: 0, offset: 0, format: 'float32x3' },
      { shaderLocation: 1, offset: 12, format: 'float32x3' },
      { shaderLocation: 2, offset: 24, format: 'float32x2' }] }] },
    fragment: { module, targets: [{ format }] },
    primitive: { topology: 'triangle-list', cullMode: 'back' },
    depthStencil: { depthWriteEnabled: true, depthCompare: 'less', format: 'depth24plus' } })
  const depth = device.createTexture({ size: [canvas.width, canvas.height], format: 'depth24plus', usage: GPUTextureUsage.RENDER_ATTACHMENT })
  const uniform = device.createBuffer({ size: 64, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST })
  const image = await createImageBitmap(await (await fetch('cubo.png')).blob())
  const texture = device.createTexture({ size: [image.width, image.height, 1], format: 'rgba8unorm',
    usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT })
  device.queue.copyExternalImageToTexture({ source: image }, { texture }, [image.width, image.height])
  const sampler = device.createSampler({ magFilter: 'linear', minFilter: 'linear' })
  const group = device.createBindGroup({ layout: pipeline.getBindGroupLayout(0), entries: [
    { binding: 0, resource: { buffer: uniform } }, { binding: 1, resource: sampler }, { binding: 2, resource: texture.createView() }] })
  const projection = perspective(2 * Math.PI / 5, canvas.width / canvas.height, 1, 100)
  function frame() {
    const t = Date.now() / 1000
    const view = multiply(translation(0, 0, -3.6), multiply(rotationX(Math.sin(t) * 0.7), rotationY(t)))
    device.queue.writeBuffer(uniform, 0, multiply(projection, view))
    const encoder = device.createCommandEncoder()
    const pass = encoder.beginRenderPass({
      colorAttachments: [{ view: context.getCurrentTexture().createView(), clearValue: [0.1, 0.1, 0.2, 1], loadOp: 'clear', storeOp: 'store' }],
      depthStencilAttachment: { view: depth.createView(), depthClearValue: 1, depthLoadOp: 'clear', depthStoreOp: 'store' } })
    pass.setPipeline(pipeline)
    pass.setBindGroup(0, group)
    pass.setVertexBuffer(0, vertices)
    pass.draw(36)
    pass.end()
    device.queue.submit([encoder.finish()])
    requestAnimationFrame(frame)
  }
  requestAnimationFrame(frame)
})()
