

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
  pos:vec3f,
  color: vec3f,
  intensity:f32,
  specularIntensity:f32,
}

struct Material {
  albedo: vec3f,
  specular: vec3f,
  shininess: f32, // e.g., 32.0 to 256.0
};

 
@group(0) @binding(0) var<uniform> uniforms:UniformData;

const origin = vec3(0.0,0.0,-6.0);
const maxSteps = 256u;

const rayDistMin = 0.1;
const rayDistMax = 20.0;

const numLights = 3u;
const lights= array<Light,numLights>(
  Light(
    vec3f(0.0,-0.8,-4.5),
    vec3f(0.6863, 0.0196, 0.1098), // red
    4.85,
    150.0,
  ),
  Light(
    vec3f(2.0,-1.5,-4.0),
    vec3f(0.388, 0.165, 0.482), //purplish
    1.55,
    100.0
  ),
  Light(
    vec3f(3.0,-1.5,-0.0),
    vec3f(0.388, 0.165, 0.482), //purplish
    4.55,
    1.0
  ),
) ;

const potMaterial = Material(
  vec3f(0.439, 0.345, 0.235), //base color
  vec3f(0.1, 0.1, 0.1), //specular
  812.0 //shininess
);

const ambientColor = vec3f(0.596, 0.388, 0.659);
const ambientColorIntensity = 0.3;
const scaledAmbientColor = ambientColor *ambientColorIntensity;

const potOuterRadius = 2.2;
const potThickness = 0.005;
const potInnerRadius = potOuterRadius - potThickness;
const potScale = vec3f(potOuterRadius,4.0,potOuterRadius);
const potScaleInv = 1.0 / potScale;
const potScaleInvSq = potScaleInv * potScaleInv;

const potTopScale = vec3f(potOuterRadius,1.8181,potOuterRadius);
const potTopScaleInv = 1.0 / potTopScale;
const potTopScaleInvSq = potTopScaleInv * potTopScaleInv;


const potLipOffset= 1.35;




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

// returns a nice fade from [1,0] and outputs [1,0]
fn fade(t: f32) -> f32 {
    return t * t * (3.0 - 2.0 * t);
}

fn smooth_lerp_cubic(a: f32, b: f32, t: f32) -> f32 {
  let s = smoothstep(0.0, 1.0, t);
  return mix(a, b, s);
}

fn potsdf(p:vec3f)-> f32{
  let cliptop = p.y - 0.0;
  let lip = p.y - potLipOffset;

  const anglemul = 40.0 * (1.0/3.141592653) ;

  // [0,2pi] -> [0,80]
  let angleYZ = (atan2(p.x,p.z)+ 3.1415926) * anglemul;
  let modded = fract(angleYZ); // 0-1 
  let triangle = 1.0 - abs(modded * 2.0 - 1.0); // triangle wave going from 0-1 and then 1-0

  const cutoff = 0.25;
  const cutoffInvMul = 1.0 /(1.0 - cutoff);
  let t = clamp((triangle - cutoff) * cutoffInvMul, 0.0, 1.0); // clamp area underneath cuttoff to 0.0, and span the rest to [0.0,1.0]

  let angleadd = 0.015 * fade(t);

  let heightMod = fract(p.y* 6.0);
  let heightTriangle = 1.0 - abs(heightMod * 2.0 - 1.0);
  let ht = clamp((heightTriangle - cutoff) * cutoffInvMul, 0.0, 1.0); // clamp area underneath cuttoff to 0.0, and span the rest to [0.0,1.0]
  let heightadd = 0.015 * fade(ht);
  
  let totalAdd = -opSmoothUnion(-angleadd,-heightadd, 0.005);

  let k00 = length(p * potScaleInv);
  let k01 = length(p * potScaleInvSq);
  let ellipse = (k00 * (k00- 1.0) / k01 ) ;

  let carvedEllipse = max(ellipse - totalAdd, (- ellipse )- potThickness);
  
  let bottom = max( carvedEllipse , cliptop);
  
  let k10 = length(p * potTopScaleInv);
  let k11 = length(p * potTopScaleInvSq);
  let topEllipse = (k10 * (k10- 1.0) / k11 );
  let carvedTopEllipse = max(topEllipse - totalAdd,  (-topEllipse) - potThickness);

  let top = max(max(carvedTopEllipse,-cliptop),lip);

  let q2 = vec2f( length(p.xz)-1.35, lip-0.13 );
  let torus = length(q2)-0.08;

  let completeEllipse = min(bottom,top);

  return opSmoothUnion(completeEllipse,torus,0.2)  ;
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

fn specular_blinn_phong(
    normal: vec3f,
    light_dir: vec3f,
    view_dir: vec3f,
    shininess: f32
) -> f32 {
    let n_dot_l = max(dot(normal, light_dir), 0.0);
    if (n_dot_l <= 0.0) {
        return 0.0;
    }
    let half_dir = normalize(light_dir + view_dir);
    let n_dot_h = max(dot(normal, half_dir), 0.0);
    return pow(n_dot_h, shininess);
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


  let normal = normalize(potSDFNormal(pos));
  if(dist < 0.05){
    var color = scaledAmbientColor * potMaterial.albedo ;

    for(var i=0u;i<numLights;i++){
      let shadow = softshadow(pos,normal,0.1, 2.0,0.5);
      let lightpos = lights[i].pos;
      let lightdir = normalize(lightpos - pos);
      let diffuse = max(dot(normal,lightdir),0.0) * potMaterial.albedo;
      let specular = specular_blinn_phong(normal,lightdir,direction,potMaterial.shininess ) * potMaterial.specular * lights[i].specularIntensity;

      color += (lights[i].color * (diffuse+ specular) * lights[i].intensity * shadow );
    }

    return vec4f( 
      color,
      1.0
    );
  }
  return vec4f(0.0,0.0,0.0,1.0);
}

