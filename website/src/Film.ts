import * as THREE from 'three'

// The background and the milled edge share a lens-space coordinate system.
const vertexShader = `
  varying vec2 v;
  void main(){
    v = uv;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.);
  }
`

export function film(wallpaper: THREE.Texture) {
  const uniforms = {
    wallpaper: { value: wallpaper },
    time: { value: 0 },
    focus: { value: 0 },
    wings: { value: 0 },
    pan: { value: 0 },
    ratio: { value: 1 },
    center: { value: new THREE.Vector2() },
    scale: { value: 1 },
  }
  const material = (fragment: string) =>
    new THREE.ShaderMaterial({
      vertexShader,
      uniforms,
      fragmentShader: `
      varying vec2 v;
      uniform sampler2D wallpaper;
      uniform float time,focus,wings,pan,ratio,scale;
      uniform vec2 center;
      float grain(vec2 p) { return fract(52.982*fract(dot(p,vec2(.06711,.00584)))); }
      float sq(float x){return x*x;}
      float spot(vec2 p,vec2 size){vec2 d=p/size;return exp(-dot(d,d));}
      void main(){
        float noise=grain(gl_FragCoord.xy)-.5;
        vec2 pos=(v-.5)*vec2(ratio,1.)*10.;
        vec2 q=pos-center;
        ${fragment}
      }
    `,
    })
  const sky = material(`
    vec3 dark=vec3(.022,.023,.03);
    float air = spot(q,vec2(6.,2.5));
    vec3 back=dark + vec3(.105,.126,.16)*air + vec3(.19,.21,.25)*spot(q+vec2(1.7,0.),vec2(5.5,.94));
    back+=vec3(.42,.49,.58)*spot(q-vec2(sin(.52*time)*1.5,0.),vec2(4.,.47));
    vec2 r=q+vec2(sin(time*.26)*.33,0.);
    vec3 cobalt = dark+vec3(.13,.19,.45)*spot(r,vec2(4.8,3.3))+vec3(.32,.44,.72)*spot(r,vec2(2.6,1.85));
    vec3 ember=dark+vec3(.48,.095,.015)*spot(r,vec2(6.,2.1))+vec3(.62,.34,.17)*spot(r,vec2(4.7,.8));
    vec3 col=mix(back,mix(cobalt,ember,wings),focus);
    gl_FragColor=vec4(col+noise*.016,1.);
  `)
  const display = material(`
    // The top lip, polished strip, gasket and active pixels sit at different depths.
    float y=1.-(1.-v.y)*max(1.,4.96/scale);
    float x=v.x;
    float h=0.5+0.5*sin(x*19.+time*.65+pan);
    float bevel=exp(-sq((y-.998)/.0017));
    vec3 color=vec3(.028,.029,.034);
    if(y>.985){
      color = vec3(.23,.245,.27) * (.54+1.2*h) + vec3(.34,.37,.41)*exp(-sq((y-.993)/.004));
      color += bevel*.6+noise*.085;
      float streak=x-.5-.34*sin(time*.43+pan*.28);
      color+=vec3(.9,.94,1.)*exp(-sq(streak/.062));
    } else if(y>.974){
      color += vec3(.045)+.068*exp(-sq((y-.982)/.0018));
    } else if(y>.944){
      color+=vec3(.01)*h+.12*exp(-sq((y-.972)/.00125));
    } else {
      vec2 uv=vec2((x-.5)*1.38+.5, .79+1.14*(y-.946)*min(1.,scale/4.96));
      uv.y+=.032*sin(8.*x+time*.42+pan*.54)+.028*cos(y*6.+time*.27);
      uv.x+=.026*cos(y*5.+time*.39+pan*.38);
      vec3 hue=texture2D(wallpaper,clamp(uv,0.,1.)).rgb;
      color = pow(hue,vec3(1.1,1.45,1.34))*vec3(1.09,.87,.8);
      float depth = (.946-y)*scale;
      color *= (1.-.36*smoothstep(1.05,3.6,depth));
      color *= 1.0 - .72*smoothstep(2.05,4.5,depth);
      color.r = min(1.,color.r*1.05);
      color += (.022*noise);
    }
    gl_FragColor=vec4(mix(color,vec3(.022,.023,.03),smoothstep(.17,.8,focus)),1.);
  `)
  return { sky, display, uniforms }
}

export function vinyl() {
  return new THREE.ShaderMaterial({
    vertexShader,
    fragmentShader: `
      varying vec2 v;
      void main(){
        vec2 d=v-.5;
        float r=length(d);
        float a=atan(d.y,d.x);
        float groove = .6+.23*sin(r*500.)+.17*sin(r*110.);
        float lobe=pow(abs(sin(a+.85)),7.)+.5*pow(abs(sin(a+.58)),60.);
        vec3 c=vec3(.032,.032,.05)+vec3(.48,.5,.56)*lobe*groove;
        if(r<.16)c=vec3(.96,.25,.06);
        if(r<.018)c=vec3(.04);
        gl_FragColor=vec4(c,1.);
      }
    `,
  })
}
