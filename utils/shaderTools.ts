import { err } from "./maze/helpers"

export type UniformInput ={
  glslname?: string
  wgslOffset?: number
  displayname:string
  hint?: string
  type: "float" | "int" 
  invert?: boolean
  min?: number
  max?: number
  step?: number
  vals: [number] | [number,number] | [number,number,number] | [number,number,number,number]
} & (
 | {glslname: string  } 
 | {wgslOffset: number} 
)

export interface ShaderInfo {
  description: string
  image: string
  type: "webGL1" | "webGL2" | "webGPU"
}

export function compileProgram(gl: WebGLRenderingContext, vs: string, fs: string, beforeLink?: (program:WebGLProgram) => void) {
  const vertexShader = gl.createShader(gl.VERTEX_SHADER);
  const fragmentShader = gl.createShader(gl.FRAGMENT_SHADER);
  if (!vertexShader || !fragmentShader) return;
  gl.shaderSource(vertexShader, vs);
  gl.compileShader(vertexShader);
  gl.shaderSource(fragmentShader, fs);
  gl.compileShader(fragmentShader);

  const shaderProgram = gl.createProgram();
  if (!shaderProgram) return;

  gl.attachShader(shaderProgram, vertexShader);
  gl.attachShader(shaderProgram, fragmentShader);
  beforeLink?.(shaderProgram)
  gl.linkProgram(shaderProgram);

  if (!gl.getProgramParameter(shaderProgram, gl.LINK_STATUS)) {

    let vlog = gl.getShaderInfoLog(vertexShader)
		if (vlog) console.log("vert shader error?",vlog);
    let flog = gl.getShaderInfoLog(fragmentShader)
    if (flog) console.log("frag shader error?",flog);
    console.log(gl.getProgramInfoLog(shaderProgram));
	}

  gl.useProgram(shaderProgram);
  return shaderProgram
}

export function imageBuffer(uri:string): Promise<{image:HTMLImageElement,width:number,height:number}> {
  let image = new Image()
  image.src = uri
  return new Promise(res=>{
    image.onload = () => {
      const height = image.naturalHeight
      const width = image.naturalWidth
      res({image,width,height})
    }
  })
}

export const fullScreenQuad = new Float32Array([
  //position vex2, uv vec2
  -1.0,-1.0,     0.0, 0.0,
  1.0, -1.0,     1.0, 0.0,
  -1.0, 1.0,     0.0, 1.0,
  1.0, 1.0,     1.0, 1.0,
])

function abbreviategltype(str:string){
  switch(str){
    case "float":
      return "f"
    case "int":
      return "i"
    default:
      return "f"
  }
}



export function handleUniform(gl:WebGL2RenderingContext, program:WebGLProgram, uniform:UniformInput){
  let {
    glslname,
    vals,
    type,
  } = uniform

  if(!glslname) err("no glslname")

  const size= vals.length
  const typeAbbr = abbreviategltype(type)

  let location = gl.getUniformLocation(program, glslname)
  if (location === null) return

  if(uniform.invert){
    vals = vals.map(v=>v==0?0:1/v) as typeof vals
  }

  if(size === 1){
    gl[`uniform${size}${typeAbbr}`](location, ...vals)
  }else if(size === 2){
    gl[`uniform${size}${typeAbbr}`](location, ...vals)
  }else if(size === 3){
    gl[`uniform${size}${typeAbbr}`](location, ...vals)
  }else if(size === 4){
    gl[`uniform${size}${typeAbbr}`](location, ...vals)
  }
}

export enum MouseEventType{
  down =0,
  up = 1,
  move = 2,
  wheel = 3,
}

export enum TouchEventType{
  start = 0,
  move = 1,
  end = 2,
}

export function getTouchPos(e: TouchEvent, touch: Touch): [number, number] {
  const rect = (e.currentTarget as HTMLElement | null)?.getBoundingClientRect()
  if (!rect) return [touch.clientX, touch.clientY]
  return [touch.clientX - rect.left, touch.clientY - rect.top]
}