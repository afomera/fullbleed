import * as T from './node_modules/three/build/three.module.js'
// A single art direction for the stage, reflective surfaces and captured UI.
export const light=new URLSearchParams(globalThis.location?.search).get('theme')==='light'

// The reflections share one moving studio rig, with a red floor-level
// backlight and two long softboxes high above the liquid.
const lights=`
float band(vec3 r,vec3 n,vec3 d){
  vec3 p=(r-normalize(n))/d;
  return exp(-dot(p,p));
}
vec3 lightRig(vec3 r,float t){
  float s=sin(.8*t);
  vec3 glow=vec3(.96,.052,.091);
  vec3 pearl=vec3(1.,.949,.92);
  return vec3(.007,.005,.008)
    +glow*band(r,vec3(.35,.07,-.9),vec3(.89,.058,.85))*1.6
    +glow*band(r,vec3(.48,.02,-.85),vec3(.60,.29,.51))*.62
    +pearl*band(r,vec3(-.62,.27,-.6),vec3(.49,.032,.5))*.91
    +glow*band(r,vec3(.62,.42,-.42),vec3(.11,1.2,.51))*.37
    +pearl*band(r,vec3(-.74,.5,.14+.36*s),vec3(.31,.27,.78))*.43
    +pearl*band(r,vec3(-.74,.5,.14+.36*s),vec3(.069,.10,.8))*1.75
    +pearl*band(r,vec3(.96,.25,.24+.15*s),vec3(.066,.68,.074))*.94;
}
float hash(vec2 c){
  vec3 p=fract(c.xyx*vec3(.11369,.13787,.11983));
  p+=dot(p,p.yzx+19.19);
  return fract((p.x+p.y)*p.z);
}
float noise2(vec2 p){
  vec2 b=floor(p), f=fract(p); f=f*f*(3.-2.*f);
  return mix(mix(hash(b),hash(b+vec2(1.,0.)),f.x),mix(hash(b+vec2(0.,1.)),hash(b+1.),f.x),f.y);
}
`
// Displace a fine patch of the pool at impact. The rim breaks into
// lobes, the cavity rebounds, and the outgoing wave travels past the jet.
const impactSurface=`
uniform float age;
float bell(float x){return exp(-x*x);}
float surface(vec2 p){
  if(age<=0.)return 0.;
  float r=length(p),a=atan(p.y,p.x+.0001);
  float lip=.32+.91*(1.-exp(-3.6*age));
  float crown=.78+.33*pow(.5+.5*sin(13.*a+1.1*sin(5.*a)),3.);
  float crest=crown*bell((r-lip)/.19)*bell((age-.36)/.30)*1.08;
  float crater=-.52*bell(r/.68)*bell((age-.25)/.22);
  float jet=1.39*bell(r/(.20+.18*abs(age-.83)))*bell((age-.83)/.24);
  float front=r-.33-age*3.15;
  float wave=.23*cos(6.*front)*bell((front+.76)/1.38)*exp(-age*.51);
  float echo=.085*cos(8.*(r-age*2.6))*bell((r-(age-1.42)*2.6)/1.12)*smoothstep(1.36,1.64,age);
  return smoothstep(0.,.14,age)*(crest+crater+jet+wave+echo);
}
`
export function inkPool(impact=false){
  const m=new T.ShaderMaterial({
    defines:{IMPACT:impact,IVORY:light},
    uniforms:{age:{value:-1},clock:{value:0},loc:{value:new T.Vector2},weight:{value:1},radius:{value:1}},
    transparent:true,
    vertexShader:`
      varying vec3 q;
      #ifdef IMPACT
      ${impactSurface}
      #endif
      void main(){
        q=(modelMatrix*vec4(position,1.)).xyz;
        #ifdef IMPACT
        q.y+=surface(q.xz);
        #endif
        gl_Position=projectionMatrix*viewMatrix*vec4(q,1.);
      }`,
    fragmentShader:`
      varying vec3 q;
      #ifdef IMPACT
      ${impactSurface}
      #endif
      uniform float clock,radius,weight;
      uniform vec2 loc;
      ${lights}
      void main(){
        vec2 p=q.xz-loc;
        vec2 d=normalize(p);
        float t=clock,dist=length(p);
        float small=noise2(p*.73+vec2(t*.14,0.));
        float layer=noise2(p*1.83+vec2(.01,t*.16));
        float a=max(.03,dist+(small-.5)*.12+(layer-.5)*.04);
        float swell=exp(-max(0.,a-radius)*.8);
        float s=.098*sin(22.*a-3.9*t)*exp(-.45*a);
        s+=.096*cos(8.7*a-2.36*t)*swell;
        s+=.041*cos(4.9*a+2.11*t)+.044*sin(11.25*a-1.83*t+2.*small);
        s+=.084*sin(17.6*a-radius*17.6)*exp(-2.*abs(a-radius));
        vec3 n=normalize(vec3(s*d.x+.094*(small-.54),1.,s*d.y+.08*(layer-.51)));
        #ifdef IMPACT
        vec2 h=vec2(.012,0.);
        vec2 slope=vec2(surface(p+h)-surface(p-h),surface(p+h.yx)-surface(p-h.yx))/.024;
        n=normalize(vec3(.32*n.x-slope.x,1.,.32*n.z-slope.y));
        #endif
        vec3 r=reflect(normalize(q-cameraPosition),n);
        float pulse=exp(-.83*abs(a-radius));
        #ifdef IVORY
        // A pearl lacquer floor in a white sweep. Reflect two slots of the
        // red backdrop, broken up by the same normals as the strip lights.
        vec3 base=vec3(.995,.966,.939);
        vec3 rose=vec3(.93,.67,.69);
        vec3 wine=vec3(.57,.025,.121);
        vec3 softbox=lightRig(r,t);
        float grazing=pow(1.-clamp(abs(dot(n,normalize(q-cameraPosition))),0.,1.),3.);
        float flag=band(r,vec3(.35,.1,-.9),vec3(.56,.046,.66))
                 +.64*band(r,vec3(-.41,.21,-.9),vec3(.41,.062,.54));
        float shadow=exp(-.21*p.x*p.x-.27*p.y*p.y);
        vec3 c=mix(base,rose,.20+.08*small+.42*shadow);
        c=mix(c,wine,clamp(.31*flag+.28*grazing+.33*pulse*abs(s)*3.,0.,.76));
        c+=softbox*.115;
        c=mix(base,c,clamp(weight,0.,1.)*(1.-smoothstep(4.,17.,-q.z)));
        #ifdef IMPACT
        // Looking down, long tapered crimson reflections trace the actual
        // crest and cavity. Narrow near-white glints sweep across each lip.
        float high=smoothstep(.02,.52,q.y+2.35);
        float overhead=smoothstep(.15,1.,-cameraPosition.z*.01+cameraPosition.y*.125);
        float arc=atan(p.y,p.x+.00001);
        float strip=.5+.5*cos(arc*3.+t*.68+dist*.58);
        float ring=sin(dist*9.8-t*4.24+.13*small);
        float energy=.72*exp(-.53*dist)+.46*bell((dist-radius)/.41);
        float highlight=pow(max(0.,ring),7.);
        float trough=pow(max(0.,-ring),4.);
        vec3 top=mix(base,rose,.14+.43*energy);
        top=mix(top,wine,(.06+.53*energy)*(.18+.82*strip)*trough);
        top+=vec3(.065,.17,.155)*(.4+.6*strip)*highlight;
        c=mix(c,top,overhead);
        c=mix(c,wine,clamp(.74*high+.46*grazing+.18*pulse*abs(n.z),0.,.87));
        c+=vec3(1.,.87,.82)*grazing*high*.57;
        #endif
        #else
        vec3 c=lightRig(r,t);
        vec3 neon=vec3(1.,.082,.13);
        c+=neon*.3*exp(-.32*a)*max(0.,.55+4.*s);
        c+=neon*.6*exp(-.71*p.x*p.x-.36*p.y*p.y)*(.66+2.*s);
        c+=neon*.21*pulse*max(0.,s*4.);
        c=mix(c,neon*(.15+small*.17),smoothstep(4.,15.,-q.z));
        c=mix(vec3(.028,.021,.04),c,.66*weight*mix(.47,.94,smoothstep(-.3,2.8,q.z)));
        #ifdef IMPACT
        float rim=pow(1.-abs(dot(n,normalize(q-cameraPosition))),3.);
        float high=smoothstep(.01,.58,q.y+2.35);
        c+=neon*(rim*.22+.56*high+.54*pulse*abs(n.z));
        c+=vec3(.99,.55,.54)*high*rim*.7;
        // Overhead, the strip lights reflect in concentric brushed rings.
        float overhead=smoothstep(.15,1.,-cameraPosition.z*.01+cameraPosition.y*.125);
        float arc=atan(p.y,p.x+.00001);
        float caustic=.48+.52*cos(arc*3.+t*.68+dist*.58);
        float ring=sin(dist*9.8-t*4.24+.13*small);
        float rings=pow(max(0.,ring),7.)+.31*pow(max(0.,-ring),3.);
        float energy=.7*exp(-.53*dist)+.46*bell((dist-radius)/.41);
        float reflectance=energy*(.7+caustic*.59)+.14;
        vec3 top=vec3(.036,.004,.017)+neon*reflectance*(.11+rings*(.16+caustic));
        top+=vec3(1.,.41,.45)*pow(rings*caustic,5.)*.47;
        top+=neon*.82*exp(-3.5*dist)*smoothstep(3.7,5.15,age);
        c=mix(c,top+.24*c,overhead);
        #endif
        #endif
        float depth=(1.-smoothstep(11.,26.,-q.z))*(1.-smoothstep(5.,12.,abs(q.x)));
        gl_FragColor=vec4(c,depth);
      }`
  })
  const mesh=new T.Mesh(impact?new T.PlaneGeometry(34,34,512,512):new T.PlaneGeometry(130,80),m)
  mesh.rotation.x=-Math.PI/2
  return Object.assign(mesh,{tick(t,x,y,radius,weight=1,age=-1){
    m.uniforms.age.value=age
    mesh.position.y=y
    m.uniforms.clock.value=t;m.uniforms.loc.value.set(x,0)
    m.uniforms.radius.value=radius;m.uniforms.weight.value=weight
  }})
}
// Polished split nib. The central breather and slit cut through both faces.
export function nib(){
  const obj=new T.Group()
  const path=new T.Shape()
  path.moveTo(.035,0)
  path.bezierCurveTo(.11,.74,1.04,1.68,1.46,2.49)
  path.bezierCurveTo(1.21,3.15,1.16,3.85,1.22,5.95)
  path.lineTo(-1.22,5.95)
  path.bezierCurveTo(-1.16,3.85,-1.21,3.15,-1.46,2.49)
  path.bezierCurveTo(-1.04,1.68,-.11,.74,-.035,0)
  path.lineTo(-.035,2.15)
  path.absarc(0,2.37,.22,-Math.PI*.55,Math.PI*1.55,true)
  path.lineTo(.035,0)
  const geo=new T.ExtrudeGeometry(path,{depth:.075,bevelSize:.016,bevelThickness:.022,bevelSegments:3,curveSegments:36})
  const mat=new T.ShaderMaterial({
    side:T.DoubleSide,
    uniforms:{clock:{value:0}},
    vertexShader:`
    varying vec3 pos,wp,nm;
    void main(){
      pos=position; vec3 v=position;
      v.z-=.17*v.x*v.x;
      wp=(modelMatrix*vec4(v,1.)).xyz;
      nm=normalMatrix*normalize(normal+vec3(.32*v.x*normal.z,0.,0.));
      gl_Position=projectionMatrix*viewMatrix*vec4(wp,1.);
    }`,
    fragmentShader:`
    varying vec3 pos,wp,nm;
    uniform float clock;
    ${lights}
    void main(){
      vec2 q=vec2(abs(pos.x),pos.y);
      float collar=abs(length(vec2(q.x,q.y-2.37))-.33);
      float border=abs(q.y-q.x*1.56-.65+.18*sin(q.x*3.56));
      float etched=min(collar,min(border,abs(border-.085)));
      float brush=hash(floor(pos.xy*vec2(640.,16.)));
      vec3 n=normalize(nm+vec3(.15*pos.x,.022*pos.y,.0)+.013*brush);
      vec3 r=reflect(normalize(wp-cameraPosition),n);
      vec3 metal=mix(vec3(.115,.087,.077),vec3(.52,.465,.43),pow(max(0.,n.z),11.));
      float sheen=sin(q.x*7.6+.86*sin(.94*clock)+q.y*.22);
      metal*=.7+.34*sheen;
      metal+=lightRig(r,clock);
      metal+=vec3(.99,.04,.08)*pow(1.-max(.01,n.z),2.);
      metal+=vec3(1.,.12,.105)*exp(-q.y*.93)*.63;
      metal*=.88+.15*brush;
      metal*=.36+.64*smoothstep(.005,.018,etched);
      metal+=vec3(.67,.56,.51)*exp(-abs(etched-.018)*230.);
      gl_FragColor=vec4(metal,1.);
    }`
  })
  const pen=new T.Mesh(geo,mat)
  obj.add(pen)
  return Object.assign(obj,{tick(t){mat.uniforms.clock.value=t}})
}
// Secondary ink beads in a fixed volume. Tiny spheres catch moving highlights
// from the same light sources as the primary drop.
export function beads(){
  const geo=new T.SphereGeometry(1,20,16)
  const material=new T.ShaderMaterial({
    uniforms:{clock:{value:0}},
    vertexShader:`varying vec3 n,p;
      void main(){n=normalMatrix*normal;p=(modelViewMatrix*instanceMatrix*vec4(position,1.)).xyz;
      gl_Position=projectionMatrix*vec4(p,1.);}`,
    fragmentShader:`varying vec3 n,p;uniform float clock;
      ${lights}
      void main(){
        vec3 r=reflect(normalize(p),normalize(n));
        float a=1.-max(.0,dot(normalize(-p),normalize(n)));
        gl_FragColor=vec4(lightRig(r,clock)+vec3(.94,.034,.08)*(.24+.7*pow(a,.7)),1.);
      }`
  })
  const mesh=new T.InstancedMesh(geo,material,96)
  const m=new T.Matrix4()
  mesh.frustumCulled=false
  return Object.assign(mesh,{spray(age,level){
    material.uniforms.clock.value=age
    for(let i=0;i<mesh.count;i++){
      const a=i*2.39996
      const dt=Math.max(0,age-.16-.17*Math.sin(i*137)**2)
      const v=2.4+3.4*Math.cos(i*3.7)**6
      const h=.28+dt*(v-4.9*dt)
      const r=.76+dt*(.68+2.45*Math.sin(i*49)**2)
      const size=dt>0&&h>0?(.017+.05*Math.cos(i*.96)**8)*Math.min(1,dt*17,h*6):0
      m.makeScale(size,size*(1+.09*Math.abs(v-9.8*dt)),size)
      m.setPosition(r*Math.cos(a),level+h,r*Math.sin(a))
      mesh.setMatrixAt(i,m)
    }
    mesh.instanceMatrix.needsUpdate=true
  },tick(t,x,y,z,spread=1){
    material.uniforms.clock.value=t
    for(let i=0;i<mesh.count;i++){
      const a=i*2.39996+.29*t
      const r=(1.78+1.47*Math.sin(4*i+.32*t)**2+1.5*(i%7)/7)*spread
      const size=.012+.075*(Math.sin(i*127.1)*.5+.5)**11
      m.makeScale(size,size,size)
      m.setPosition(x+r*Math.cos(a),y+.85*r*Math.sin(a),z+2.29*Math.sin(i*3.91+.25*t)-1.)
      mesh.setMatrixAt(i,m)
    }
    mesh.instanceMatrix.needsUpdate=true
  }})
}
