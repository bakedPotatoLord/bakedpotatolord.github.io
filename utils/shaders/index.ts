import * as WavyMountain from "./waveSample/waveSampleShader"
import * as Circles from "./circles/circleShader"
import * as Attractor from "./attractor/attractorShader"
import * as Sphere from "./sphere/sphereShader"
import * as Fractal from "./fractal/fractalShader"
import * as Raytracing from "./raytracing/raytraceShader"
import * as Boids from "./boids/boidsShader"
import * as Pot from "./pot/pot"
import type { Component, VueElement } from "vue"
//we need to export them in a certain order to avoid hydration mismatches
//Ordering alphabetically for the time being
export default { Attractor, Boids,Circles, Fractal, Pot, Raytracing, Sphere, WavyMountain } as Record<string, {
  getDefaultUniforms: () => UniformInput[],
  setUniform: (uniform: UniformInput) => void,
  shaderSetup: (p:{glc?: WebGL2RenderingContext, gpuDevice?:  GPUDevice, gpuContext?: GPUCanvasContext}) => void
  shaderLoop: () => void
  destroy: () => void
  dataComponent?: ()=> Component
  getInfo: () => ShaderInfo
  handleMouseEvent?: (e: MouseEvent,type:MouseEventType) => void
  handleTouchEvent?: (e: TouchEvent,type:TouchEventType) => void
  handleResize?: (width: number, height: number) => void
}>



