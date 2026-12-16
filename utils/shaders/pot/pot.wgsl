

struct VertexOutput {
  @builtin(position) position: vec4f,
  @location(0) pos: vec2f,
};

struct UniformData {
  modelView: mat4x4<f32>,
  zoom: f32,
  depth: f32
}

struct NoiseDescriptor{
  transform: mat3x3<f32>,
  amplitude: f32,
}

struct Light{
  direction: vec3f,
  color: vec3f,
  intensity:f32
}
 
@group(0) @binding(0) var<uniform> uniforms:UniformData;

const origin = vec3(0.0,0.0,-6.0);
const maxSteps = 256u;

const rayDistMin = 0.1;
const rayDistMax = 20.0;

const numLights = 2u;
const lights= array<Light,numLights>(
  Light(
    normalize(vec3f(-0.05,0.0,-1.15)),
    vec3f(0.6863, 0.0196, 0.1098), // red
    0.85
  ),
  Light(
    normalize(vec3f(1.05,0.0,0.05)),
    vec3f(0.388, 0.165, 0.482),
    0.15
  )
) ;


const potbaseColor = vec3f(0.612, 0.478, 0.325);
const potOuterRadius = 1.0;
const potThickness = 0.005;
const potInnerRadius = potOuterRadius - potThickness;

const potLipOffset= 1.3;


// returns a nice face from [1,0] and outputs [1,0]
fn fade(t: f32) -> f32 {
    return t * t * (3.0 - 2.0 * t);
}

fn hash12(n:vec2f) -> f32{
  var p2 = fract(n * vec2(123.34, 456.21));
  p2 += dot(p2, p2 + 34.56);
  return fract(p2.x * p2.y);
}

fn hash13( n:vec3f ) -> f32 {
  var p3 = fract(n * vec3(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yxz + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash33(p3: vec3f) -> vec3f {
    var p = fract(p3 * vec3f(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.xxy + p.yxx) * p.zyx);
}

fn opSmoothUnion(a:f32, b:f32, k:f32)-> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn pingPong(x: f32, N: f32) -> f32 {
  let cycle = floor(x / N);
  let rem = x - cycle * N; // Standard Euclidean modulo in [0, N)
  
  // Check if cycle is odd (handles negative x properly)
  let isOdd = (i32(cycle) & 1) != 0; 
  
  return select(rem, N - rem, isOdd);
}

fn smooth_lerp_cubic(a: f32, b: f32, t: f32) -> f32 {
  let s = smoothstep(0.0, 1.0, t);
  return mix(a, b, s);
}

fn potsdf(p:vec3f)-> f32{

  let q = p * vec3f(0.5,0.25,0.5);
  let cliptop = p.y - 0.0;
  let lip = p.y - potLipOffset;

  const anglemul = 50.0 * (1.0/3.141592653) ;

  // [0,2pi] -> [0,100]
  let angleYZ = (atan2(p.x,p.z)+ 3.1415926) * anglemul;
  // let angleadd = cos(angleYZ)*0.01;
  let modded = pingPong(angleYZ % 2.0,1.0);
  let heightmod = pingPong((p.y*10.0) % 2.0,1.0);
  
  let angleadd= smooth_lerp_cubic(0.02,0.00,modded*1.2);
  let heightadd = smooth_lerp_cubic(0.02,0.00,heightmod);
  let totalAdd =max(angleadd,heightadd);

  let ellipse = sqrt(dot(q,q))- potOuterRadius- totalAdd;
  let carvedEllipse = max(ellipse, - (sqrt(dot(q,q))- potInnerRadius));

  
  let bottom = max( carvedEllipse , cliptop);

  let q1 = p * vec3f(0.5,0.55,0.5);
  let topEllipse = sqrt(dot(q1,q1)) - potOuterRadius- totalAdd;
  let carvedTopEllipse = max(topEllipse, - (sqrt(dot(q1,q1))- potInnerRadius));

  let top = max(max(carvedTopEllipse,-cliptop),lip);

  let q2 = vec2f( length(p.xz)-1.35, lip-0.13 );
  let torus = length(q2)-0.08;

  let completeEllipse = min(bottom,top);

  return opSmoothUnion(completeEllipse,torus,0.05)  ;
  // return completeEllipse;
}

fn sphereNormal(p:vec3f) -> vec3f{
  return normalize(p);
}

fn potSDFNormal(p:vec3f) -> vec3f{
  const e = 0.001;

  let dx = vec3f(e, 0.0, 0.0);
  let dy = vec3f(0.0, e, 0.0);
  let dz = vec3f(0.0, 0.0, e);

  return normalize(vec3f(
      potsdf(p + dx) - potsdf(p - dx),
      potsdf(p + dy) - potsdf(p - dy),
      potsdf(p + dz) - potsdf(p - dz)
  ));
}



fn identity(p:vec3f) -> vec3f{
  const spacing = 4.0;
  const halfspacing = spacing * 0.5;

  return  floor((p+halfspacing) / spacing);
}

fn sdf(p:vec3f) -> f32{
  // let i = identity(p);
  // let h = hash33(i);
  
  return potsdf(p);
}

fn softshadow( ro:vec3f, rd:vec3f, mint:f32, maxt:f32, k:f32 ) -> f32{
    var res = 1.0;
    var t = mint;
    for( var i=0u; i<256u && t<maxt; i++ )
    {
        let h = sdf(ro + rd*t);
        if( h<0.001 ){ return 0.0;}
        res = min( res, k*h/t );
        t += h;
    }
    return res;
}


@vertex
fn vs_main(@builtin(vertex_index) in_vertex_index: u32) -> VertexOutput {
  var pos = array<vec2f, 4>(
    vec2f( -1.0,  -1.0), 
    vec2f(-1.0, 1.0),  
    vec2f( 1.0, -1.0),
    vec2f(1.0,1.0),
  );   
  return VertexOutput(vec4f(pos[in_vertex_index], 0.0, 1.0),pos[in_vertex_index]);
}

@fragment
fn fs_main(input:VertexOutput) -> @location(0) vec4f {

  //
  var pickpos = input.pos * uniforms.zoom;

  //generally pointing in the +z direction
  var direction =  (uniforms.modelView * normalize( vec4f(pickpos, 1.0,1.0) )).xyz;

  var pos = (uniforms.modelView * vec4(origin,1.0) ).xyz;

  var accumulatedDist = 0f;
  var dist: f32;
  for(var s = 0u; s < maxSteps; s++){
    dist = sdf(pos); //dist from SDF
    pos += dist * direction; // trace toward sdf
    accumulatedDist += dist;
    if(accumulatedDist > rayDistMax){
      return vec4f(0.0,0.0,0.0,1.0);
    }
    if(dist < 0.05){
      //if hitting sphere
      break;
    }
  }

  // let ident = identity(pos);


  // let color = hash33(ident);


  let normal = normalize(potSDFNormal(pos));
  let shadow = softshadow(pos,normal,0.1, 2.0,0.5);
  if(dist < 0.05){
    var color = potbaseColor*0.2 ;

    for(var i=0u;i<numLights;i++){
      let transformedLightDir = normalize((uniforms.modelView * vec4f(lights[i].direction,1.0)).xyz);
      let reflection = dot(normal,transformedLightDir);

      color += (lights[i].color * reflection * lights[i].intensity );
    }

    return vec4f( 
      color,
      1.0
    );
  }
  return vec4f(0.0,0.0,0.0,1.0);
}

