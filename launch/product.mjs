import {searches,editorTime,productScene,diagramSteps,tabClick,agentSteps} from './timing.mjs'
import {T,droplet} from './objects.mjs'
import {light} from './studio.mjs'

// Each frame was captured from FullBleed. Coordinates in the director's
// track are logical pixels from the upper-left of that window.
const captureDir=light?'/.build/launch/demo-light/':'/.build/launch/demo/'
const variants=light?['tokyo-day','rose','solarized','github','light']:['tokyo','dracula','nord','github','dark']
const frames=['','blank','slash','t','ta','tab','grid1','grid2','grid3','insert','header','row','filled','visual','checked','source','split','diagram',...variants,'plain','color','picker','filter','themes','palette','python','tabs']
const veilColor=light?'#fcf8f1':'#08070b'
const commandInk=light?'#a10829':'#ff8591'
const f=1568.274
const ratio=(t,a,b)=>Math.min(1,Math.max(0,(t-a)/(b-a)))
const smooth=x=>x*x*(3-2*x)
const ease=(t,a,b)=>smooth(ratio(t,a,b))
const ramp=(t,a,b)=>1-(1-ratio(t,a,b))**4
const timed=(t,k)=>k.findLast(row=>t>=row[0])??k[0]
function tween(t,keys){
  const from=timed(t,keys)
  const to=keys[keys.indexOf(from)+1]
  if(!to)return from.slice(1)
  const p=ease(t,from[0],to[0])
  return from.slice(1).map((v,i)=>v+(to[i+1]-v)*p)
}
// Crop changes are discrete edits on the recorded percussion,
// never a pan between the source and preview columns. Picker, results,
// Blood and Python share one registered frame throughout the sequence.
const codeView=[944,229,3.055,960,540,0,0,0]
const settingsView=[392,280,1.62,1230,540,0,0,0]
const edits=[
  [6,1],[7.98,2],[8.97,3],[9.24,4],[9.48,5],[10,6],[10.58,7],[10.85,8],
  [11.52,9],[12.16,10],[12.8,11],[13.77,12],
  [15,13],[16,14],
  [34,27],[35.42,28]
]
// t, window point (x/y), projected pt size, target (x/y), pitch/yaw/roll.
const entrance=[
  [6,630,332,.50,960,1340,-.89,.29,.34],
  [6.62,630,378,1.10,950,511,-.11,-.14,.04],
  [7.13,630,380,1.16,968,511,-.06,-.04,.012],
  [7.93,179,397,3.35,1332,541,0,0,0]
]
const holds=[
  [8,179,397,3.35,1332,541,0,0,0],
  [12,202,345,3.83,790,512,0,0,0],
  [13.5,945,395,2.69,935,517,0,0,0],
  [15,154,212,3.42,1124,481,0,0,0],
  [17,225,244,2.68,842,493,0,0,0],
  [18,...codeView],
  [34,...settingsView]
]
function panel(){
  const mat=new T.ShaderMaterial({
    transparent:true,
    defines:{IVORY:light},
    uniforms:{shot:{value:null},next:{value:null},mixing:{value:0},time:{value:0},shape:{value:new T.Vector2()},focal:{value:new T.Vector3()},wipe:{value:0},accent:{value:new T.Color(1,.21,.33)}},
    vertexShader:`varying vec2 tex;
      void main(){
        tex=uv;
        gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);
      }`,
    fragmentShader:`
      varying vec2 tex;
      uniform sampler2D shot,next;
      uniform float time,mixing,wipe;
      uniform vec2 shape;
      uniform vec3 focal,accent;
      void main(){
        vec2 xy=vec2(tex.x,1.-tex.y)*shape;
        vec2 q=abs(xy-.5*shape)-(.5*shape-vec2(13.));
        float sd=length(max(q,0.))+min(max(q.x,q.y),0.)-13.;
        float aa=max(.2,fwidth(sd));
        if(sd>.6*aa) discard;
        vec4 image=texture2D(shot,tex);
        if(mixing>0.){
          float u=1.-smoothstep(mixing*1.26-.26,mixing*1.26,tex.x);
          if(wipe>0.){
            float x=xy.x-48.;
            float line=0.;
            float span=190.;
            if(wipe>2.5){line=clamp(floor((xy.y-366.)/22.),0.,1.);span=250.;}
            float phase=(x/span+line)/(wipe>2.5?2.:1.);
            u=step(phase,mixing);
            if(x<0.||xy.x>605.)u=step(.79,mixing);
            else if(phase>mixing&&xy.y>340.&&xy.y<409.){
              vec2 blank=vec2(429./shape.x,tex.y);
              image=texture2D(shot,blank);
            }
          }
          vec4 other=texture2D(next,tex);
          image=mix(image,other,u);
          #ifdef IVORY
          image.rgb=mix(image.rgb,vec3(.83,.15,.23),.115*pow(u*(1.-u)*4.,3.));
          #else
          image.rgb+=.115*accent*pow(u*(1.-u)*4.,3.);
          #endif
        }
        float z=length((xy-focal.xy)*vec2(.8,1.));
        float near=1.-smoothstep(focal.z*.74,focal.z*1.65,z);
        vec3 c=image.rgb;
        // Grazing red edge light on the rotating window tunnel.
        if(time>37.1){
          float edge=min(min(tex.x,1.-tex.x),min(tex.y,1.-tex.y));
          float rimLight=(.48*exp(-edge*193.)+.10*exp(-edge*13.))*smoothstep(37.1,37.7,time);
          #ifdef IVORY
          c=mix(c,vec3(.74,.04,.16),rimLight);
          #else
          c+=vec3(1.,.12,.18)*rimLight;
          #endif
        }
        if(focal.z>0.){
          vec2 s=vec2(1.12)/shape*(1.-near);
          vec3 blur=texture2D(shot,tex+vec2(s.x,s.y)).rgb+texture2D(shot,tex-vec2(s.x,s.y)).rgb+
            texture2D(shot,tex+vec2(s.x,-s.y)).rgb+texture2D(shot,tex+vec2(-s.x,s.y)).rgb;
          c=mix(c,blur*.25,.77*(1.-near));
          #ifdef IVORY
          c=mix(vec3(.99,.966,.945),c,.31+.69*near);
          #else
          c*=.38+.62*near;
          #endif
        }
        float ctl=pow(max(0.,cos(.4*time+tex.x*2.5+tex.y)),8.);
        float rim=1.-smoothstep(.42,1.4,-sd);
        #ifdef IVORY
        c=mix(c,vec3(.55,.34,.38),rim*.35);
        #else
        c+=vec3(.95,.74,.85)*.036*ctl;
        c=mix(c,accent*.44+vec3(.31,.26,.29)+vec3(.3,.23,.18)*ctl,rim*.68);
        #endif
        gl_FragColor=vec4(c,(1.-smoothstep(-.6*aa,.6*aa,sd))*image.a);
      }`
  })
  const mesh=new T.Mesh(new T.PlaneGeometry(1,1),mat)
  mesh.frustumCulled=false
  const scratch=new T.Vector3()
  function pose(shot,[x,y,scale,sx,sy,rx,ry,rz],t,focus=null,next=null,mixing=0){
    const u=mat.uniforms,w=shot.image.width/2,h=shot.image.height/2
    u.shot.value=shot;u.next.value=next||shot;u.mixing.value=mixing
    u.wipe.value=0;u.time.value=t
    u.shape.value.set(w,h)
    u.focal.value.set(...(focus||[0,0,0]))
    mesh.rotation.set(rx,ry,rz,'YXZ')
    const k=scale*10/f
    mesh.scale.set(w*k,h*k,1)
    scratch.set((x/w-.5)*w*k,(.5-y/h)*h*k,0).applyEuler(mesh.rotation)
    mesh.position.set((sx-960)*10/f,(540-sy)*10/f,0).sub(scratch)
    mesh.updateMatrixWorld(true)
    mesh.visible=true
  }
  function project(x,y,camera){
    const s=mat.uniforms.shape.value
    scratch.set(x/s.x-.5,.5-y/s.y,0).applyMatrix4(mesh.matrixWorld).project(camera)
    return [(scratch.x+1)*960,(1-scratch.y)*540]
  }
  return Object.assign(mesh,{pose,project})
}

function cursor(ctx,[x,y],opacity,click){
  if(opacity<=0)return
  ctx.save()
  ctx.translate(x,y)
  ctx.globalAlpha=opacity
  if(click>=0&&click<.5){
    const r=click*2
    ctx.strokeStyle=(light?'rgba(175,6,44,':'rgba(255,104,131,')+(1-r)+')';ctx.lineWidth=4
    ctx.beginPath();ctx.arc(0,0,58*smooth(r)+5,0,Math.PI*2);ctx.stroke()
  }
  const scale=1.25-.3*Math.exp(-Math.abs(click)*18)
  ctx.scale(scale,scale)
  const shape=new Path2D('M0,0 L0,43 L11,33 L20,51 L28,47 L19,30 L34,30 Z')
  ctx.lineWidth=3;ctx.lineJoin='round';ctx.strokeStyle='#fff';ctx.fillStyle='#18151a'
  ctx.shadowColor=light?'#590f2640':'#0009';ctx.shadowBlur=10;ctx.shadowOffsetY=4
  ctx.stroke(shape);ctx.shadowColor='transparent';ctx.fill(shape)
  ctx.restore()
}
// Capture-relative pointer tracks, including the exact result row and checkbox.
const motions=[
  [10.12,11.52,[[10.12,233,416],[10.49,106,366],[10.68,126,386],[10.98,146,406],[11.52,146,406]]],
  [15.26,16,[[15.26,182,275],[15.77,33,232],[16.1,33,232],[16.57,146,246]]],
  [19.23,20,[[19.23,941,285],[19.86,723,209],[20,723,209],[20.57,745,258]]],
  [21.33,22,[[21.33,875,254],[21.85,758,301],[22,758,301],[22.35,890,366]]]
]
function focus(t){
  if(t>7.54&&t<11.95)return [169,405,200+400*(1-ease(t,7.54,8)+ease(t,11.46,11.95))]
  if(t>11.95&&t<13)return [192,345,221]
  if(t>13.29&&t<14.71)return [946,390,295]
  if(t>=15&&t<17)return [157,217,165]
  return null
}
function callout(ui,t,a,b,line1,line2,x=124,y=483){
  if(t<a||t>b)return
  const alpha=ramp(t,a,a+.52)*(1-ease(t,b-.36,b))
  const alpha2=ramp(t,a+.13,a+.61)*(1-ease(t,b-.31,b))
  ui.text(line1,x,y+37*(1-alpha),'762 109px Atlas',ui.paper,alpha,-5.6)
  ui.text(line2,x,y+120+36*(1-alpha2),'italic 530 113px Serif',ui.red,alpha2,-4)
}
// A bank of edge-lit leaves behind the working window. Continuous parallax
// is shared between the regular presentation and the final theme cascade.
function stage(ui,t,tint){
  const {ctx,flare,atmosphere}=ui
  flare(1010+522*Math.sin(t*.68),570,1220,light?'#f4adb9':tint,.39)
  atmosphere(t,.72)
  ctx.save()
  ctx.translate(860+200*Math.cos(.4*t),1225)
  ctx.rotate(.26+.45*Math.sin(t*.61))
  for(let i=0;i<68;i++){
    ctx.rotate(.006)
    ctx.translate(0,8)
    ctx.beginPath()
    ctx.moveTo(-2260,-410)
    ctx.bezierCurveTo(-480,-1260,434,220,2230,-910)
    ctx.lineWidth=1.8
    ctx.globalAlpha=(.17+.14*Math.sin(.08*i+.6*t))*(light ? .38 : 1)
    ctx.strokeStyle=tint;ctx.stroke()
  }
  ctx.restore()
}
const styles=light?[
  [18,'Tokyo Day','#7344b5','#9a7cd65c'],
  [19,'Rosé Pine Dawn','#8d4d60','#dd9caf70'],
  [20,'Solarized Light','#a63d12','#ef925560'],
  [21,'GitHub Light','#0969da','#4493f85c']
]:[
  [18,'Tokyo Night','#ad89ff','#443bb9'],
  [19,'Dracula','#ff79c6','#c12969'],
  [20,'Nord','#90d9e7','#28729b'],
  [21,'GitHub Dark','#78bcff','#264cab']
]
// A single badge identifies the palette. Hard cuts leave the code fixed
// while a small pulse on the swatch marks each downbeat.
function themes(ui,t,panels,shots,group){
  const i=Math.min(3,Math.floor(t-30))
  const [id,name,color,tint]=styles[i]
  const p=t-30-i
  panels[0].pose(shots[id],codeView,33)
  ui.render3d(group)
  const {ctx}=ui
  const veil=ctx.createLinearGradient(0,790,0,1040)
  veil.addColorStop(0,veilColor+'00')
  veil.addColorStop(1,veilColor+'f2')
  ui.fill(veil)
  const font='640 44px Atlas'
  ctx.save()
  ctx.font=font
  const w=Math.ceil(ctx.measureText(name).width)+116
  ctx.translate(1843-w,76+12*(1-ramp(p,0,.18)))
  ctx.fillStyle=light?'#fffdfaf7':'#0e0d16ee'
  ctx.strokeStyle=color+'9e'
  ctx.lineWidth=2
  ctx.beginPath();ctx.roundRect(0,0,w,88,44);ctx.fill();ctx.stroke()
  ctx.fillStyle=color
  ctx.shadowColor=tint;ctx.shadowBlur=19
  ctx.beginPath();ctx.arc(47,44,15+5*Math.sin(Math.PI*ratio(p,0,.23)),0,Math.PI*2);ctx.fill()
  ctx.shadowBlur=0
  ui.text(name,80,59,font,color)
  ctx.restore()
}

// Render 2x native captures at a fixed scale across each edit. Only the
// text and the result change, so the viewer can follow the new line.
function crop(ctx,img,[x,y,w,h],left,top,width){
  ctx.drawImage(img,x*2,y*2,w*2,h*2,left,top,width,width*h/w)
}
function card(ctx,x,y,w,h,paint){
  ctx.save()
  ctx.beginPath();ctx.roundRect(x,y,w,h,27)
  ctx.fillStyle=light?'#fffdfa':'#17161c';ctx.shadowBlur=75;ctx.shadowOffsetY=32;ctx.shadowColor=light?'#77213c38':'#0008'
  ctx.fill();ctx.shadowColor='transparent';ctx.clip()
  paint()
  ctx.strokeStyle=light?'#5c192320':'#ffffff38';ctx.lineWidth=3;ctx.stroke()
  ctx.restore()
}
function headline(ui,first,last,p){
  const a=ramp(p,0,.35),b=ramp(p,.08,.5)
  const x=114+ui.text(first,114,268+28*(1-a),'800 120px Atlas',ui.paper,a,-6)
  ui.text(last,x+23,268+28*(1-b),'italic 525 128px Serif',ui.red,b,-4)
}
function actions(ui,t,shots){
  const {ctx}=ui
  if(t>=36.5){
    const [x,y]=tween(t,[[36.5,163,170],[37.09,277,76],[37.31,277,76],[37.72,334,138]])
    crop(ctx,shots[t<tabClick?5:4],[0,0,640,360],0,0,1920)
    cursor(ctx,[3*x,3*y],ease(t,36.5,36.68)*(1-ease(t,37.55,37.85)),t-tabClick)
    return
  }
  stage(ui,8,'#d3082b')
  headline(ui,'Draw with','Mermaid.',t-34)
  const step=diagramSteps.findLastIndex(at=>t>=at)
  card(ctx,105,380,1710,485,()=>{
    crop(ctx,shots[step],[0,113,345,221],105,380,760)
    crop(ctx,shots[step],[630,122,630,322],865,380,950)
  })
}
function agents(ui,t,shots){
  const {ctx,red,paper,text}=ui
  const step=agentSteps.findLastIndex(at=>t>=at)
  stage(ui,8+(t-38)*.1,'#c40730')
  headline(ui,'Give your agent','the pen.',t-38)
  const x=927,y=355
  card(ctx,x,y,884,548,()=>{
    crop(ctx,shots[step],[634,60,446,280],x,y,884)
    if(step){
      const pulse=1-ease(t,agentSteps[step],agentSteps[step]+.64)
      ctx.fillStyle='rgba(255,60,83,'+pulse*.18+')'
      ctx.fillRect(x,y+(step===1?383:448),884,65)
    }
  })
  const mono='525 37px Mono'
  text('CLI + MCP',115,438,'755 44px Atlas',paper,1,-1)
  const line=(cmd,detail,at,hit,base)=>{
    const n=Math.floor(ratio(t,at,hit-.18)*cmd.length)
    const w=text(cmd.slice(0,n),115,base,mono,commandInk,1,-.8)
    if(t>=at&&t<hit){
      ctx.fillStyle=red;ctx.fillRect(118+w,base-34,4,42)
    }
    text(detail,115,base+60,mono,paper,ramp(t,hit-.18,hit+.08),-1)
  }
  if(t<39.65){
    text('fullbleed read',115,538,mono,commandInk,ease(t,38.41,38.65)*(1-ease(t,39.43,39.65)),-.8)
  }
  line('fullbleed append','"- [ ] Publish the release notes"',39.65,agentSteps[1],538)
  line('fullbleed_append','"- [ ] Announce FullBleed"',42.43,agentSteps[2],717)
  const a=ramp(t,43.75,44.22)
  text('You decide when to save.',115,901+18*(1-a),'italic 510 58px Serif',paper,a,-1.4)
}

function cascade(ui,t,panels,shots,group,drop){
  const p=ratio(t,37,40)
  const approach=ramp(p,0,.45), rush=p**3
  stage(ui,t,'#920c32')
  ui.flare(960,541,1296,light?'#f696a4':'#eb1634',.60)
  const ids=[21,18,20,19,24,29,22,12,30,17]
  for(let i=1;i<panels.length;i++){
    const m=panels[i]
    const ring=(i-1)%6,depth=Math.floor((i-1)/6)
    const z=2-depth*4.2+7.8*rush-16*(1-approach)
    const angle=ring*Math.PI/3+.34*depth+.08+.40*p+.35*rush
    const edge=5.33+.28*depth
    m.pose(shots[ids[(i-1)%10]],[630,415,.674,960,540,0,0,0],t)
    m.position.set(edge*Math.cos(angle),edge*Math.sin(angle),z)
    m.rotation.set(.67,-.07,angle-Math.PI*.5,'ZXY')
    m.renderOrder=36-depth
  }
  drop.visible=true
  drop.position.set(0,-.27,-3.2+5.2*approach+7.18*rush**4)
  drop.tick(t*.9,.85)
  drop.scale.setScalar((.91+.16*Math.sin(t*3.1))*ease(p,0,.16))
  ui.render3d(group)
  const halo=ui.ctx.createRadialGradient(960,540,260,960,540,1130)
  halo.addColorStop(0,light?'#8e223500':'#05040a00')
  halo.addColorStop(1,light?'#8e22353a':'#030307cc')
  ui.fill(halo,.80)
  ui.fill('#e31b35',.23*p**16)
}

export async function demoFilm(){
  const loader=new T.TextureLoader()
  const shots=await Promise.all(frames.map(async(name,i)=>{
    if(!i)return null
    const tex=await loader.loadAsync(captureDir+String(i).padStart(2,'0')+'-'+name+'.png')
    tex.anisotropy=8
    return tex
  }))
  async function sequence(name,count){
    return Promise.all(Array.from({length:count},(_,i)=>
      new T.ImageLoader().loadAsync(captureDir+name+'-'+i+'.png')))
  }
  const diagram=await sequence('action',6),draft=await sequence('agent',3)
  const typing=[]
  for(const {name,start,open,keys,enter} of searches){
    for(const [n,time] of [start,open,...keys,enter].entries()){
      const shot=await loader.loadAsync(captureDir+'code-'+name+'-'+n+'.png')
      shot.anisotropy=8
      typing.push([time,shot,time>=open && time<enter])
    }
  }
  const group=new T.Group(),panels=Array.from({length:25},panel),drop=droplet()
  group.add(...panels,drop)
  function play(t,ui){
    panels.forEach(p=>{p.visible=false});drop.visible=false
    const scene=productScene(t)
    if(scene==='actions')return actions(ui,t,diagram)
    if(scene==='agents')return agents(ui,t,draft)
    const time=t
    t=editorTime(time)
    const search=scene==='languages'?timed(time,typing):null
    if(scene==='cascade')return cascade(ui,t,panels,shots,group,drop)
    if(scene==='themes')return themes(ui,t,panels,shots,group)
    const main=panels[0]
    const index=timed(t,edits)[1]
    stage(ui,Math.min(t,8),'#d3082b')
    const cameraPath=t<8?tween(t,entrance):timed(t,holds).slice(1)
    const wipe=timed(t,[[12.71,10,11,.28],[13.49,11,12,.39]])
    if(search){
      main.pose(search[1],t<18?cameraPath:codeView,8,search[2]?[824,304,245]:null)
    }else if(t>=wipe[0]&&t<wipe[0]+wipe[3]){
      main.pose(shots[wipe[1]],cameraPath,t,null,shots[wipe[2]],ratio(t,wipe[0],wipe[0]+wipe[3]))
      main.material.uniforms.wipe.value=wipe[1]-8
    }else main.pose(shots[index],cameraPath,Math.min(t,8),focus(t))
    ui.render3d(group)
    // Feather the capture into the studio background below the code sample.
    if(search){
      // Catch the first frame of each newly highlighted sample with
      // a brief reflection in the code block's accent color.
      const colors=['#ff3956','#63acff','#ac8bfd','#f33b57']
      searches.forEach(({enter},i)=>{
        const age=time-enter
        if(age>=0&&age<.38)ui.flare(610,655,840,colors[i],.16*(1-ease(age,0,.38)))
      })
    }
    if(t>=18&&search){
      const veil=ui.ctx.createLinearGradient(0,844,0,1075)
      veil.addColorStop(0,veilColor+'00')
      veil.addColorStop(1,veilColor+'ee')
      ui.fill(veil)
    }
    for(const [start,hit,keys] of motions){
      const a=ease(t,start,start+.16)*(1-ease(t,hit+.12,hit+.46))
      if(a>0)cursor(ui.ctx,main.project(...tween(t,keys),ui.camera),a,t-hit)
    }
    callout(ui,t,7.61,9.89,'Type','a slash.')
    callout(ui,t,9.88,11.8,'Pick','a size.')
    callout(ui,t,15,17,'Check','it off.')
    if(t>=20&&t<21.92){
      const a=ramp(t,20,20.28)*(1-ease(t,21.72,21.92))
      const veil=ui.ctx.createLinearGradient(1240,0,1920,0)
      const backdrop=light?veilColor:'#08060a'
      veil.addColorStop(0,backdrop+'00');veil.addColorStop(.4,backdrop+'e5');veil.addColorStop(1,backdrop)
      ui.fill(veil,a)
      ui.text('200+',1450,508+42*(1-a),'815 132px Atlas',ui.paper,a,-7)
      ui.text('languages',1450,614+33*(1-a),'italic 480 92px Serif',ui.red,a,-3.1)
    }
    if(scene==='builder'){
      const a=ramp(t,34,34.38),b=ramp(t,35.35,35.78)
      ui.text('Explore more',68,423+25*(1-a),'770 73px Atlas',ui.paper,a,-3.8)
      ui.text('themes.',68,506+25*(1-a),'770 73px Atlas',ui.paper,a,-3.8)
      ui.text('Or make',68,620+25*(1-b),'italic 525 88px Serif',ui.red,b,-3.2)
      ui.text('your own.',68,701+25*(1-b),'italic 525 88px Serif',ui.red,b,-3.2)
    }
  }
  return {group,play}
}
