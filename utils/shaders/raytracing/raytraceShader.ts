import { Matrix3, Matrix4 } from "@math.gl/core";
import shaderCode from "./raytrace.wgsl?raw"


let device: GPUDevice;
let gpuContext: GPUCanvasContext;
let pipeline: GPURenderPipeline;
let uniformBuffer: GPUBuffer;
let uniformBufferValues: Float32Array;
let bindGroup: GPUBindGroup;
let renderTexture: GPUTexture
let renderTextureView: GPUTextureView

let uniformsDirty = true

export function getDefaultUniforms(): UniformInput[] {
  return [
    {
      wgslOffset:0,
      displayname:"Origin",
      hint:"",
      type:"float",
      step:0.1,
      invert:false,
      min:-6,
      max:6,
      vals:[0,0.0],
    },
    {
      wgslOffset:2,
      displayname:"Zoom",
      hint:" passed into a log function before being used.",
      type:"float",
      step:0.001,
      invert:false,
      min:0.00001,
      max:2,
      vals:[0.5],
    },
    {
      wgslOffset:3,
      displayname:"depth",
      hint:" passed into a log function before being used.",
      type:"int",
      step:1,
      invert:false,
      min:1,
      max:4096,
      vals:[128],
    },
  ]
}

let lastx: number;
let lasty:number;
let lastPinchDist: number | null = null;
let moving = false
let zoom = 1
let transform= new Matrix4().identity()

export function handleMouseEvent(e: MouseEvent,type:MouseEventType,) {
  
  e.preventDefault()
  // console.log(e,type)
  switch (type) {
    case MouseEventType.down:
      lastx = e.offsetX
      lasty = e.offsetY
      moving = true
      break;
    case MouseEventType.move:
      if(!moving) break
      const scale = 0.5 ** zoom;
      let movex = (e.offsetX - lastx) * 1e-2 * scale;
      let movey = (e.offsetY - lasty) * 1e-2 * scale;
      
      // uniformBufferValues[0] -= movex
      // uniformBufferValues[1] += movey
      transform.rotateY(movex)
      transform.rotateX(movey)

      lastx = e.offsetX
      lasty = e.offsetY

      uniformsDirty = true
      break;
    case MouseEventType.up:
      moving = false
      break;
    case MouseEventType.wheel:
      zoom -= (e as WheelEvent).deltaY * 1e-2
      uniformsDirty = true
      break;
  }
}

export function handleTouchEvent(e: TouchEvent, type: TouchEventType) {
  if (e.cancelable) e.preventDefault()

  switch (type) {
    case TouchEventType.start: {
      if (e.touches.length === 1) {
        ;[lastx, lasty] = getTouchPos(e, e.touches[0])
        lastPinchDist = null
        moving = true
      } else if (e.touches.length >= 2) {
        const [x0, y0] = getTouchPos(e, e.touches[0])
        const [x1, y1] = getTouchPos(e, e.touches[1])
        lastx = (x0 + x1) * 0.5
        lasty = (y0 + y1) * 0.5
        lastPinchDist = Math.hypot(x1 - x0, y1 - y0)
        moving = true
      }
      break
    }
    case TouchEventType.move: {
      if (!moving) break
      const scale = 0.5 ** zoom

      if (e.touches.length === 1) {
        const [x, y] = getTouchPos(e, e.touches[0])
        const movex = (x - lastx) * 1e-2 * scale
        const movey = (y - lasty) * 1e-2 * scale

        transform.rotateY(movex)
        transform.rotateX(movey)

        lastx = x
        lasty = y
        uniformsDirty = true
      } else if (e.touches.length >= 2) {
        const [x0, y0] = getTouchPos(e, e.touches[0])
        const [x1, y1] = getTouchPos(e, e.touches[1])
        const midX = (x0 + x1) * 0.5
        const midY = (y0 + y1) * 0.5
        const dist = Math.hypot(x1 - x0, y1 - y0)

        const movex = (midX - lastx) * 1e-2 * scale
        const movey = (midY - lasty) * 1e-2 * scale
        transform.rotateY(movex)
        transform.rotateX(movey)

        if (lastPinchDist !== null && lastPinchDist > 0 && dist > 0) {
          zoom += Math.log2(dist / lastPinchDist)
        }

        lastx = midX
        lasty = midY
        lastPinchDist = dist
        uniformsDirty = true
      }
      break
    }
    case TouchEventType.end: {
      if (e.touches.length === 0) {
        moving = false
        lastPinchDist = null
      } else if (e.touches.length === 1) {
        ;[lastx, lasty] = getTouchPos(e, e.touches[0])
        lastPinchDist = null
        moving = true
      } else {
        const [x0, y0] = getTouchPos(e, e.touches[0])
        const [x1, y1] = getTouchPos(e, e.touches[1])
        lastx = (x0 + x1) * 0.5
        lasty = (y0 + y1) * 0.5
        lastPinchDist = Math.hypot(x1 - x0, y1 - y0)
        moving = true
      }
      break
    }
  }
}

export function setUniform(uniform: UniformInput) {
  const offset = uniform.wgslOffset
  if(offset === 2){
    //if zoom
    zoom = uniform.vals[0]
    uniformsDirty = true
  }
  if(offset !== undefined ){
    uniformBufferValues.set(uniform.vals, offset)
    uniformsDirty = true
  }
}

export function handleResize(width: number, height: number) {

}

export async function shaderSetup(p: { gpuDevice: GPUDevice, gpuContext: GPUCanvasContext }) {
  device = p.gpuDevice
  gpuContext = p.gpuContext



  const shaderModule = device.createShaderModule({
    code: shaderCode
  });


  renderTexture = device.createTexture({
    size: {
        width: gpuContext.canvas.width,
        height: gpuContext.canvas.height,
    },
    format: navigator.gpu.getPreferredCanvasFormat(),
    usage:
        GPUTextureUsage.RENDER_ATTACHMENT |
        GPUTextureUsage.TEXTURE_BINDING |
        GPUTextureUsage.COPY_SRC,
  });

  renderTextureView = renderTexture.createView();

  pipeline = device.createRenderPipeline({
    layout: 'auto',
    vertex: {
      module: shaderModule,
      entryPoint: 'vs_main',
    },
    fragment: {
      module: shaderModule,
      entryPoint: 'fs_main',
      targets: [{ format: gpuContext.getCurrentTexture().format }],
    },
    primitive: { topology: 'triangle-strip' },
  });

  const uniformBufferSize = 16 * 4 + 4 * 4; // Account for alignment/padding (vec4 = 16 bytes, f32 = 4 bytes)
  uniformBuffer = device.createBuffer({
    size: uniformBufferSize,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  uniformBufferValues = new Float32Array(uniformBufferSize / 4);

  bindGroup = device.createBindGroup({
    layout: pipeline.getBindGroupLayout(0),
    entries: [
      { binding: 0, resource: uniformBuffer },
    ],
  });


}

function renderToTexture(commandEncoder: GPUCommandEncoder){
  if(!pipeline || !gpuContext || !device) return
  

  const renderPass = commandEncoder.beginRenderPass({
    colorAttachments: [{
      view: renderTextureView,
      clearValue: { r: 0.05, g: 0.05, b: 0.05, a: 1.0 },
      loadOp: 'load',
      storeOp: 'store',
    }]
  });

  renderPass.setPipeline(pipeline);
  renderPass.setBindGroup(0, bindGroup);
  renderPass.draw(4);
  renderPass.end();

}

function renderFromTexture(commandEncoder: GPUCommandEncoder){
  if(!pipeline || !gpuContext || !device) return

  commandEncoder.copyTextureToTexture(
    { texture: renderTexture },
    { texture: gpuContext.getCurrentTexture() },
    { width: gpuContext.canvas.width, height: gpuContext.canvas.height }
  );

}


export function shaderLoop() {
  if(!pipeline || !gpuContext || !device) return
  
  const commandEncoder = device.createCommandEncoder();

  if(uniformsDirty){
    //set 0-15
    uniformBufferValues.set(transform, 0)

    //set 16
    uniformBufferValues[16] = 0.5 ** zoom; // set as log of zoom val
    
    device.queue.writeBuffer(uniformBuffer, 0, uniformBufferValues);
    
    renderToTexture(commandEncoder)
    
    uniformsDirty = false
  }
  
  // render from framebuffer
  renderFromTexture(commandEncoder)
  
  device.queue.submit([commandEncoder.finish()]);
}

export function destroy() {

}

export function getInfo(): ShaderInfo {
  return {
    description: "A ray tracing implementation that supports scrolling to zoom. still working on more controls and options.",
    image: "/images/shaders/raytrace.png",
    type: "webGPU",
  }
}