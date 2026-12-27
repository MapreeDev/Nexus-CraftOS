// computeBoids from webgpu/webgpu-samples (BSD-3, (c) WebGPU Samples Contributors), without TypeScript or dat.gui;
// fewer and bigger particles, since the screen is made of letters
;(async () => {
  const g = await inicio()
  if (!g) return
  const { device, canvas, context, format } = g
  const sprite = device.createShaderModule({ code: `
struct VertexOutput {
  @builtin(position) position : vec4f,
  @location(4) color : vec4f,
}

@vertex
fn vert_main(
  @location(0) a_particlePos : vec2f,
  @location(1) a_particleVel : vec2f,
  @location(2) a_pos : vec2f
) -> VertexOutput {
  let angle = -atan2(a_particleVel.x, a_particleVel.y);
  let pos = vec2(
    (a_pos.x * cos(angle)) - (a_pos.y * sin(angle)),
    (a_pos.x * sin(angle)) + (a_pos.y * cos(angle))
  );
  
  var output : VertexOutput;
  output.position = vec4(pos + a_particlePos, 0.0, 1.0);
  output.color = vec4(
    1.0 - sin(angle + 1.0) - a_particleVel.y,
    pos.x * 100.0 - a_particleVel.y + 0.1,
    a_particleVel.x + cos(angle + 0.5),
    1.0);
  return output;
}

@fragment
fn frag_main(@location(4) color : vec4f) -> @location(0) vec4f {
  return color;
}
` })
  const update = device.createShaderModule({ code: `
struct Particle {
  pos : vec2f,
  vel : vec2f,
}
struct SimParams {
  deltaT : f32,
  rule1Distance : f32,
  rule2Distance : f32,
  rule3Distance : f32,
  rule1Scale : f32,
  rule2Scale : f32,
  rule3Scale : f32,
}
struct Particles {
  particles : array<Particle>,
}
@binding(0) @group(0) var<uniform> params : SimParams;
@binding(1) @group(0) var<storage, read> particlesA : Particles;
@binding(2) @group(0) var<storage, read_write> particlesB : Particles;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) GlobalInvocationID : vec3u) {
  var index = GlobalInvocationID.x;

  var vPos = particlesA.particles[index].pos;
  var vVel = particlesA.particles[index].vel;
  var cMass = vec2(0.0);
  var cVel = vec2(0.0);
  var colVel = vec2(0.0);
  var cMassCount = 0u;
  var cVelCount = 0u;
  var pos : vec2f;
  var vel : vec2f;

  for (var i = 0u; i < arrayLength(&particlesA.particles); i++) {
    if (i == index) {
      continue;
    }

    pos = particlesA.particles[i].pos.xy;
    vel = particlesA.particles[i].vel.xy;
    if (distance(pos, vPos) < params.rule1Distance) {
      cMass += pos;
      cMassCount++;
    }
    if (distance(pos, vPos) < params.rule2Distance) {
      colVel -= pos - vPos;
    }
    if (distance(pos, vPos) < params.rule3Distance) {
      cVel += vel;
      cVelCount++;
    }
  }
  if (cMassCount > 0) {
    cMass = (cMass / vec2(f32(cMassCount))) - vPos;
  }
  if (cVelCount > 0) {
    cVel /= f32(cVelCount);
  }
  vVel += (cMass * params.rule1Scale) + (colVel * params.rule2Scale) + (cVel * params.rule3Scale);

  // clamp velocity for a more pleasing simulation
  vVel = normalize(vVel) * clamp(length(vVel), 0.0, 0.1);
  // kinematic update
  vPos = vPos + (vVel * params.deltaT);
  // Wrap around boundary
  if (vPos.x < -1.0) {
    vPos.x = 1.0;
  }
  if (vPos.x > 1.0) {
    vPos.x = -1.0;
  }
  if (vPos.y < -1.0) {
    vPos.y = 1.0;
  }
  if (vPos.y > 1.0) {
    vPos.y = -1.0;
  }
  // Write back
  particlesB.particles[index].pos = vPos;
  particlesB.particles[index].vel = vVel;
}
` })
  const renderPipeline = device.createRenderPipeline({ layout: 'auto',
    vertex: { module: sprite, buffers: [
      { arrayStride: 16, stepMode: 'instance', attributes: [
        { shaderLocation: 0, offset: 0, format: 'float32x2' }, { shaderLocation: 1, offset: 8, format: 'float32x2' }] },
      { arrayStride: 8, attributes: [{ shaderLocation: 2, offset: 0, format: 'float32x2' }] }] },
    fragment: { module: sprite, targets: [{ format }] } })
  const computePipeline = device.createComputePipeline({ layout: 'auto', compute: { module: update } })
  const shape = buffer(device, new Float32Array([-0.02, -0.04, 0.02, -0.04, 0.0, 0.04]), GPUBufferUsage.VERTEX)
  const params = buffer(device, new Float32Array([0.04, 0.1, 0.025, 0.025, 0.02, 0.05, 0.005]), GPUBufferUsage.UNIFORM)
  const count = 600
  function scatter() {
    const data = new Float32Array(count * 4)
    for (let i = 0; i < count; i++) {
      data[4 * i] = 2 * (Math.random() - 0.5)
      data[4 * i + 1] = 2 * (Math.random() - 0.5)
      data[4 * i + 2] = 0.2 * (Math.random() - 0.5)
      data[4 * i + 3] = 0.2 * (Math.random() - 0.5)
    }
    return data
  }
  const first = scatter()
  const particles = [0, 1].map(() => buffer(device, first, GPUBufferUsage.VERTEX | GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST))
  const groups = [0, 1].map(i => device.createBindGroup({ layout: computePipeline.getBindGroupLayout(0), entries: [
    { binding: 0, resource: { buffer: params } }, { binding: 1, resource: { buffer: particles[i] } },
    { binding: 2, resource: { buffer: particles[1 - i] } }] }))
  let t = 0
  canvas.addEventListener('click', () => device.queue.writeBuffer(particles[t % 2], 0, scatter()))
  function frame() {
    const encoder = device.createCommandEncoder()
    const compute = encoder.beginComputePass()
    compute.setPipeline(computePipeline)
    compute.setBindGroup(0, groups[t % 2])
    compute.dispatchWorkgroups(Math.ceil(count / 64))
    compute.end()
    const pass = encoder.beginRenderPass({ colorAttachments: [{ view: context.getCurrentTexture().createView(),
      clearValue: [0, 0, 0, 1], loadOp: 'clear', storeOp: 'store' }] })
    pass.setPipeline(renderPipeline)
    pass.setVertexBuffer(0, particles[(t + 1) % 2])
    pass.setVertexBuffer(1, shape)
    pass.draw(3, count)
    pass.end()
    device.queue.submit([encoder.finish()])
    t++
    requestAnimationFrame(frame)
  }
  requestAnimationFrame(frame)
})()
