import * as T from './node_modules/three/build/three.module.js'
export {T}
const vtx=`
varying vec2 tex;
varying vec3 p;
void main(){
  tex=uv;
  p=(modelViewMatrix*vec4(position,1.)).xyz;
  gl_Position=projectionMatrix*vec4(p,1.);
}`
// Procedural studio strip lights, refracted internally through the ink.
export function droplet(){
  const geo=new T.SphereGeometry(1,144,108)
  const mat=new T.ShaderMaterial({
    uniforms:{clock:{value:0},pinch:{value:1}},
    vertexShader:`
    varying vec3 N,P;
    uniform float clock,pinch;
    vec3 profile(vec3 pt){
      float q=pt.y*.5+.5;
      float neck=pow(q,2.55);
      float w=1.-pinch*neck*.96;
      w*=1.+.017*sin(clock*5.+pt.y*6.+pt.x*2.);
      return vec3(pt.x*w,pt.y+pinch*(.90*neck-.12),pt.z*w);
    }
    void main(){
      vec3 a=normalize(cross(position,vec3(.0001,.0001,1.)));
      vec3 b=cross(position,a);
      vec3 o=profile(position);
      vec3 dx=profile(normalize(position+.002*a))-o;
      vec3 dy=profile(normalize(position+.002*b))-o;
      N=normalize(normalMatrix*cross(dx,dy));
      P=(modelViewMatrix*vec4(o,1.)).xyz;
      gl_Position=projectionMatrix*vec4(P,1.);
    }`,
    fragmentShader:`
    varying vec3 N,P;
    uniform float clock;
    float strip(vec3 v,vec3 d,vec3 dim){
      vec3 c=(v-normalize(d))/dim;
      return exp(-dot(c,c));
    }
    void main(){
      vec3 n=normalize(N), v=normalize(-P), r=reflect(-v,n);
      float a=max(0.,dot(n,v));
      float rim=pow(1.-a,2.);
      float sweep=sin(.88*clock);
      vec3 red=vec3(1.,.045,.102);
      float caustic=pow(max(0.,dot(normalize(n+vec3(.19,.48,-.15)),vec3(.25,-.94,.24))),1.2);
      vec3 color=vec3(.103,.006,.035)+red*(.32*pow(1.-a,.63)+.095*(1.-n.y)+.72*caustic);
      color+=red*pow(max(0.,dot(n,normalize(vec3(.25,-.71,.70)))),12.)*.55;
      color+=red*(strip(r,vec3(.67,.14,-.95),vec3(.36,1.1,.54))+.37*strip(r,vec3(-.9,.01,-.4),vec3(.27,1.5,.27)));
      color+=vec3(.87,.23,.21)*strip(r,vec3(-.57,.65,.25+sweep*.36),vec3(.38,.40,.8));
      color+=vec3(1.,.86,.77)*strip(r,vec3(-.59,.66,.24+sweep*.36),vec3(.085,.094,.55))*1.6;
      color+=vec3(1.,.52,.56)*strip(r,vec3(.89,.12,-.23+.32*sweep),vec3(.053,.55,.065));
      color+=vec3(1.,.7,.59)*strip(r,vec3(.16,-.78,.5),vec3(.36,.11,.16))*.55;
      color+=vec3(1.,.18,.23)*rim*.77;
      float bridge=sin(r.x*29.+r.z*2.+clock*.7)*.02;
      color+=vec3(.89,.31,.25)*strip(r,vec3(.01,-.55,-.73),vec3(.97,.09+bridge,.19))*.84;
      color+=vec3(.71,.28,.18)*strip(r,vec3(.31,.06,.98),vec3(.63,.017,.18))*.21;
      color+=red*strip(r,vec3(-.36,.28,-.83),vec3(.63,.021,.22))*.94;
      gl_FragColor=vec4(color,1.);
    }`
  })
  const obj=new T.Mesh(geo,mat)
  return Object.assign(obj,{tick(t,pinch){mat.uniforms.clock.value=t;mat.uniforms.pinch.value=pinch}})
}
// Deformed sheets share a spline profile, with a slight phase lag at each layer.
export function paperStack(){
  const obj=new T.Group()
  const geo=new T.PlaneGeometry(4.18,5.44,38,74)
  const layers=23
  const pages=[]
  for(let i=layers-1;i>=0;i--){
    const mat=new T.ShaderMaterial({
      side:T.DoubleSide,
      uniforms:{clock:{value:0},idx:{value:i},bend:{value:0},phase:{value:0}},
      vertexShader:`
      varying vec2 tex;
      varying vec3 p;
      uniform float clock,idx,bend,phase;
      void main(){
        tex=uv;
        vec3 q=position;
        float t=clock+.021*idx;
        q.z+=bend*(.57*sin(q.y*1.16-1.1+t)+.12*cos(1.3*q.x+t)+q.x*q.y*.066);
        q.z+=.23*sin(q.y*.94+phase+idx*.012);
        p=(modelViewMatrix*vec4(q,1.)).xyz;
        gl_Position=projectionMatrix*vec4(p,1.);
      }`,
      fragmentShader:`
      varying vec2 tex;
      varying vec3 p;
      uniform float clock,idx;
      float soft(float d){float a=max(fwidth(d)*.56,.00001);return 1.-smoothstep(-a,a,d);}
      void main(){
        vec3 n=normalize(cross(dFdx(p),dFdy(p)));
        vec2 uv=tex;
        float fade=clamp(1.-idx*.033,.2,1.);
        vec2 dist=min(uv,1.-uv)*vec2(4.18,5.44);
        float edge=soft(min(dist.x,dist.y)-.015);
        float light=dot(n,normalize(vec3(-.3,.68,.42)));
        float s=pow(max(0.,dot(n,normalize(vec3(-.44,.09,.9)))),16.);
        float glint=pow(max(0.,dot(n,normalize(vec3(.44,-.4,.8)))),12.);
        float moving=.5+.5*sin(uv.x*4.+uv.y*3.-idx*.24+clock*1.7);
        float layer=sin(idx*1.28+uv.y*2.+clock*.67);
        vec3 col=vec3(.053,.042,.056)+vec3(.14,.013,.028)*moving+.06*s;
        col+=vec3(.59,.29,.32)*max(0.,layer)*exp(-dist.x*37.);
        col+=vec3(.89,.052,.06)*exp(-dist.y*19.)*.55;
        col*=mix(.52,1.,smoothstep(.52,.963,max(abs(uv.x-.5),abs(uv.y-.5))*2.));
        if(idx<.5){
          vec2 q=(uv-.5)*vec2(4.18,5.44);
          float y=q.y+.40;
          float halfW= y<0.? sqrt(max(0.,.90*.90-y*y)) : .90*pow(max(0.,1.-pow(y/1.84,1.82)),1.35);
          float drop=soft(max(max(abs(q.x)-halfW,-.90-y),y-1.84));
          drop*=1.-soft(abs(q.x)-.035*clamp(1.-y/1.84,0.,1.))*step(.0,y);
          drop*=1.-soft(length(vec2(q.x,y))-.12);
          vec2 grid=mat2(.891,.454,-.454,.891)*q*22.;
          float dotMask=soft(length(fract(grid)-.5)-.222);
          dotMask*=1.-smoothstep(.35,.88,max(fwidth(grid).x,fwidth(grid).y));
          col=(vec3(.84,.038,.118)+vec3(.16,.085,.117)*light+vec3(.28,.075,.053)*moving)*(.91+.09*light);
          col*=1.-.51*dotMask;
          float rim=abs(max(max(abs(q.x)-halfW,-.90-y),y-1.84));
          float movingLight=sin(q.x*.96+q.y*.62-clock*1.61);
          col*=.87+.16*movingLight;
          col+=vec3(.38,.33,.29)*pow(max(0.,movingLight),32.)*(.46+.54*s);
          vec3 enamel=vec3(.041,.017,.028)+vec3(.153,.084,.087)*pow(max(0.,movingLight),7.);
          col=mix(col,enamel,drop);
          col+=vec3(.78,.45,.36)*exp(-rim*92.)*clamp(1.-y*.47,.02,1.);
          col*=1.-.41*exp(-abs(rim-.022)*82.);
          col+=vec3(.45,.235,.217)*exp(-min(dist.x,dist.y)*28.);
          col+=vec3(.97,.53,.43)*(.14*s+.13*glint);
        }
        col=mix(col,vec3(.92+.25*moving,.077+.31*s,.14+.19*s),edge);
        gl_FragColor=vec4(col*fade,1.);
      }`
    })
    const page=new T.Mesh(geo,mat); pages[i]=page;obj.add(page)
  }
  return Object.assign(obj,{tick(t,spacing,fan,bend,phase){
    pages.forEach((page,i)=>{
      const u=page.material.uniforms
      u.clock.value=t;u.bend.value=bend;u.phase.value=phase
      page.rotation.z=-fan*.63*(i/22)
      page.position.set(-i*.007,-i*.015,-i*spacing)
    })
  }})
}
