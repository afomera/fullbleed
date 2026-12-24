import {extraCode, extraAgent, extraRipple, duration, animationTime} from './timing.mjs'
import {T,droplet,paperStack} from './objects.mjs'
import {nib,inkPool,beads,light} from './studio.mjs'
import {demoFilm} from './product.mjs'
const frame=document.querySelector('#frame')
const width=Number(new URLSearchParams(location.search).get('w')||1920)
frame.width=width; frame.height=width*9/16
const ctx=frame.getContext('2d',{alpha:false})
ctx.scale(width/1920,width/1920)
const gl=new T.WebGLRenderer({alpha:true,antialias:true,powerPreference:'high-performance'})
gl.setSize(frame.width,frame.height)
const scene=new T.Scene()
const camera=new T.PerspectiveCamera(38,16/9,.1,120)
camera.position.z=10
const ink=droplet(),book=paperStack(),pen=nib(),pool=inkPool(),sparks=beads()
const product=await demoFilm()
const water=inkPool(true),spray=beads()
const slots=[ink,book,pen,pool,sparks,product.group,water,spray]
scene.add(...slots)
// Brand colors and copy are kept outside the timeline.
const params=new URLSearchParams(location.search)
const installedSize=params.get('size')
const comparison=Number(params.get('comparison'))
const finder=comparison?await new T.ImageLoader().loadAsync(light?'/launch/finder-sizes-light.png':'/launch/finder-sizes.png'):null
const red=light?'#af062c':'#ff3c53', paper=light?'#191318':'#f6f0e9'
const ground=light?'#fcf8f1':'#0c090c', curtain=light?'#fcf8f1':'#060407'
const bloom=light?'#f3b7c0':null
document.body.style.backgroundColor=ground
const sans='800 140px Atlas', italic='italic 525 145px Serif', mono='530 29px Mono'
await Promise.all([sans,italic,mono,'480 47px Atlas','820 210px Atlas','590 135px Mono'].map(f=>document.fonts.load(f)))
let seed=40319
function random(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
const dust=Array.from({length:156},()=>[random()*1920,random()*1200,random()*3,random()*6.28])
const filmGrain=document.createElement('canvas')
filmGrain.width=filmGrain.height=256
const grain=filmGrain.getContext('2d')
const bits=grain.createImageData(256,256)
for(let i=0;i<bits.data.length;i+=4){
  const g=random()*255
  bits.data[i]=bits.data[i+1]=bits.data[i+2]=g;bits.data[i+3]=255
}
grain.putImageData(bits,0,0)
const pat=ctx.createPattern(filmGrain,'repeat')
const clamp=x=>Math.max(0,Math.min(x,1))
const val=(t,a,b)=>clamp((t-a)/(b-a))
const ease=x=>x*x*(3-2*x)
const step=(t,a,b)=>ease(val(t,a,b))
const land=x=>1-(1-clamp(x))**4
const fill=(color,a=1)=>{ctx.save();ctx.globalAlpha=clamp(a);ctx.fillStyle=color;ctx.fillRect(0,0,1920,1080);ctx.restore()}
function flare(x,y,r,color,a=1){
  const g=ctx.createRadialGradient(x,y,0,x,y,r)
  g.addColorStop(0,color)
  g.addColorStop(1,color+'00')
  fill(g,a)
}
function text(s,x,y,font,col=paper,a=1,tracking=0,align='left'){
  ctx.save();ctx.fillStyle=col;ctx.font=font;ctx.globalAlpha=clamp(a)
  ctx.textAlign=align;ctx.letterSpacing=tracking+'px'
  ctx.fillText(s,x,y)
  const w=ctx.measureText(s).width;ctx.restore()
  return w
}
function guide(x,y,r,a=1,c=red){
  ctx.save();ctx.globalAlpha=clamp(a);ctx.fillStyle=c
  ctx.fillRect(x-1,y-r,2,r*2);ctx.fillRect(x-r,y-1,2*r,2);ctx.restore()
}
function atmosphere(t,a=1){
  ctx.save();ctx.fillStyle=light?'#a63249':'#ffb5aa'
  for(let [x,y,r,s] of dust){
    ctx.globalAlpha=(.19+.17*Math.sin(t+s))*a
    ctx.beginPath();ctx.arc(x+18*Math.sin(t+s),(y+1200-t*9*r)%1200-50,.26+r*.56,0,Math.PI*2);ctx.fill()
  }
  ctx.restore()
}
function render3d(...items){
  for(const m of slots)m.visible=items.includes(m)
  gl.render(scene,camera)
  ctx.drawImage(gl.domElement,0,0,1920,1080)
}
// Light the ink on the two distinct transients of each heartbeat.
function heartbeat(seconds,hits){
  let pulse=0
  for(const hit of hits){
    const d=seconds-hit
    if(d>=0&&d<.43)pulse+=Math.exp(-d*9.5)
  }
  return pulse
}
function opening(t,seconds){
  const pulse=heartbeat(seconds,[0,.28,1.10,1.37,2.19,2.46,3.29,3.55])
  const tilt=step(t,.1,2.58)
  const move=step(t,3.72,5.18)
  const detach=step(t,4.0,4.58)
  const fall=val(t,4.17,5.10)**2
  const splash=val(t,5.08,6)
  const burst=step(t,5.18,6.12)
  const size=(1.45-.81*tilt+.052*Math.sin(2*t))*(1-.96*step(t,5.03,5.21))
  const x=(1.33+1.31*tilt)*(1-move),y=.16-.29*tilt-2.03*fall
  const z=1.3-1.13*tilt
  const u=960+x*1568.3/(10-z),v=540-y*1568.3/(10-z)
  flare(u,v,1120,bloom??'#670819',.58+.32*pulse)
  flare(u,v-375,716,light?'#fffefa':'#a0131f',.27)
  atmosphere(t,.68)
  pool.tick(t,x,-2.29+1.02*burst,.12+splash*5.1,.8+burst)
  pen.rotation.set(-.095,-.46+.55*tilt,.27-.45*tilt-.55*detach)
  pen.scale.setScalar(1.13+.21*tilt)
  pen.position.set(x,y+size*1.74+detach*(1.34+5.57*fall),z)
  ink.position.set(x,y,z)
  ink.scale.set(size*(1+.055*pulse),size*(1+.19*fall-.025*pulse),size)
  ink.tick(1.2*t,1-.876*detach)
  sparks.tick(t,2.6,.25,-1.6,1.08)
  if(t<5.12)render3d(ink,pen,pool,sparks)
  else {
    const scale=1+3.2*splash**4
    book.position.set(0,-2.15+2.93*land(splash),-1.8+splash*2.6)
    book.rotation.set(-1.43+1.34*land(splash),-.52+.52*splash,-.56*(1-splash))
    book.scale.setScalar(scale*.74)
    book.tick(t,.14-.07*burst,.43,.48,.22)
    sparks.tick(t*2,0,-2.02+splash*2,-.3,Math.min(1.4,.05+splash*3.9))
    render3d(book,pool,sparks)
  }
  const p=land(val(t,.45,1.58)),q=land(val(t,1.61,2.82))
  const opacity=1-step(t,3.6,4.21)
  text('Every draft',129-84*move,471+42*(1-p),sans,paper,p*opacity,-8)
  text('has a pulse.',130-84*move,624+51*(1-q),italic,red,q*opacity,-5)
  fill(light?curtain:'#050305',1-step(t,0,.24))
}
// Orbit around the actual point of impact, then push through the inner
// rings. The lens settles perpendicular to the pool as the cover surfaces.
function crane(age){
  const up=step(age,.92,3.48)
  const push=step(age,3.10,5.34)
  const orbit=.69*step(age,.92,4.98)
  const tilt=Math.atan2(2.35,10)*(1-up)+Math.PI*.5*up
  const radius=Math.hypot(10,2.35)+1.82*up-7.22*push
  camera.position.set(0,-2.35+radius*Math.sin(tilt),radius*Math.cos(tilt))
  camera.rotation.set(-tilt+(1-up)*(.23082-.106*step(age,-1.2,.32)),0,0)
  camera.rotateZ(-.113*Math.sin(up*Math.PI)+.102*Math.sin(push*Math.PI))
  // Roll the set below the camera around its vertical axis, leaving the
  // cover upright as the last wave opens beneath it.
  camera.position.applyAxisAngle(new T.Vector3(0,1,0),orbit)
  camera.rotateOnWorldAxis(new T.Vector3(0,1,0),orbit)
  camera.rotateZ(-orbit*up)
}
function resetCamera(){
  camera.position.set(0,0,10)
  camera.rotation.set(0,0,0)
}
function reveal(t){
  const a=t-41.4
  const p=land(val(a,0,1.78)),hold=step(a,1.55,6.6)
  crane(a+extraRipple)
  const size=.17+.032*p
  water.tick(41.4+extraRipple+a,0,-2.35,.24+2.74*a,.82,extraRipple+a)
  book.position.set(-.052*p,-3.48+1.75*p+.035*Math.sin(a*1.42),-.817*p)
  book.scale.setScalar(size)
  book.rotation.set(-Math.PI/2-.23*p,-.24+.16*hold,-.56+.36*p)
  book.tick(.71*a,.084+.28*(1-p),.37+1.08*(1-p),.44+.32*(1-p),.8)
  spray.spray(a-.16,-2.35)
  spray.scale.x=spray.scale.z=.8
  render3d(water,book,spray)
  spray.scale.set(1,1,1)
  resetCamera()
  flare(960,334,830,bloom??'#b5071b',(light ? .19 : .34)*p)
  atmosphere(t,.85)
  const shade=ctx.createLinearGradient(0,465,0,1070)
  shade.addColorStop(0,light?ground+'00':'#08050900')
  shade.addColorStop(.45,light?ground+'b9':'#080609b9')
  shade.addColorStop(1,light?ground+'df':'#09060ac7')
  fill(shade)
  const font='875 300px Atlas'
  const k=land(val(a,.28,1.36))
  ctx.save()
  ctx.font=font;ctx.letterSpacing='-16px'
  const width=ctx.measureText('FullBleed').width
  const left=(1920-width-46)/2
  const baseline=760+80*(1-k)
  ctx.beginPath();ctx.rect(0,0,1920,780);ctx.clip()
  ctx.shadowColor=light?'#a23b521c':'#160007';ctx.shadowBlur=23
  text('FullBleed',left,baseline,font,paper,k,-16)
  ctx.restore()
  const dot=left+width+45
  const stamp=step(a,.76,1.24)
  if(a>.76){
    ink.position.set((dot-960)/156.83,(540-733+165*(1-stamp))/156.83,0)
    ink.scale.setScalar(.193*stamp);ink.tick(a,.84*(1-stamp))
    render3d(ink)
  }
  const sub=land(val(a,1.13,1.95))
  text('Native Markdown for Mac.',960,876+24*(1-sub),'italic 525 78px Serif',paper,sub,-1.85,'center')
  const url=land(val(a,1.89,2.62))
  text('fullbleed.app',960,988+16*(1-url),'635 42px Mono',light?red:'#ff5266',url,-1,'center')
  fill(curtain,step(a,5.36,6.59))
}
// The original Finder capture has icon previews off. Keep the file
// names, size and kind columns. Leave the date column outside the crop.
function sizeComparison(t){
  const entrance=land(val(t,0,.23))
  const accent=land(val(t,.36,.68))
  flare(980,616,1260,bloom??'#790e20',.47)
  atmosphere(t,.6)
  const first='Smaller than',last='one headshot.'
  const a='815 110px Atlas',b='italic 535 119px Serif'
  const w1=text(first,0,0,a,paper,0,-5)
  const w2=text(last,0,0,b,red,0,-4)
  const x=(1920-w1-w2-26)/2
  text(first,x,322+25*(1-entrance),a,paper,entrance,-5)
  text(last,x+w1+26,322+25*(1-accent),b,red,accent,-4)
  ctx.save()
  ctx.translate(960,426+34*(1-entrance))
  ctx.scale(1.42,1.42)
  ctx.translate(-563,0)
  ctx.globalAlpha=entrance
  ctx.beginPath();ctx.roundRect(0,0,1126,298,28)
  ctx.fillStyle=light?'#fff':'#1e1e1e';ctx.shadowColor=light?'#7d273844':'#000c';ctx.shadowBlur=62
  ctx.shadowOffsetY=22;ctx.fill();ctx.shadowColor='transparent'
  ctx.clip()
  ctx.drawImage(finder,0,0,514,298,0,0,514,298)
  ctx.drawImage(finder,878,0,612,298,514,0,612,298)
  // Trace the installed size in red ink on the paper sound.
  const pen=step(t,.99,1.47)
  if(pen>0){
    ctx.beginPath()
    for(let i=0;i<=180*pen;i++){
      const rad=2.18+i*.039
      const px=716+(76-.055*i)*Math.cos(rad)
      const py=237+(30+.013*i)*Math.sin(rad)-.06*(px-716)
      ctx.lineTo(px,py)
    }
    ctx.lineWidth=4.2;ctx.strokeStyle=red;ctx.lineCap='round';ctx.stroke()
  }
  ctx.restore()
}
// Let the logo fade all the way out before the aside. The red ink drop
// lands on the decimal point, then the whole stack snaps down to pocket size.
function sizeEnding(t){
  fill(curtain)
  if(t>=3.71 && comparison){
    if(t<3.71+comparison)return sizeComparison(t-3.71)
    t-=comparison
  }
  if(t<.21 || t>=4.74)return
  if(t>=3.71){
    const line=t<3.99?'What':t<4.28?'What the':'What the f—'
    const kick=land(val(t,4.28,4.42))
    flare(1010,588,990,bloom??'#92051b',.14+.35*kick)
    text(line,960,608,'italic 525 215px Serif',paper,1,-9,'center')
    return
  }
  const p=step(t,1.28,1.76),q=land(val(t,1.76,2.13))
  const x=960-308*p
  const title=t<.82?'Oh…':'Oh… and it’s'
  text(title,x,585-218*p,'italic 525 130px Serif',paper,land(val(t,.21,.43)),-4,'center')
  if(t<1.28)return
  const font='820 286px Atlas'
  ctx.save();ctx.font=font;ctx.letterSpacing='-16px'
  const before=installedSize.split('.')[0]
  const left=x-ctx.measureText(installedSize).width/2
  const point=left+ctx.measureText(before+'.').width-20
  ctx.restore()
  const fall=val(t,1.28,1.76)**2
  const hit=1+.2*Math.exp(-7*(t-1.76))*Math.sin(21*(t-1.76))
  flare(1440,525,720,bloom??'#b9061f',.44*p)
  text(installedSize,left,675+48*(1-q),font,red,q,-16)
  text('installed',x,805,'520 52px Mono',paper,step(t,2.12,2.47),-1,'center')
  ink.position.set((point-960)/156.83,4.25-4.95*fall,0)
  ink.scale.setScalar(.244-.076*q);ink.tick(t,1-q)
  book.scale.setScalar(.37*p*(q>0?hit:1)-.17*step(t,2.46,2.79))
  book.position.set(3.21,.08+.11*Math.sin(4*t),0)
  book.rotation.set(-.33,-.36,-.31-1.1*(1-p)-6.28*step(t,2.46,2.79))
  book.tick(t,.18,.3,.45,.5)
  render3d(book,ink)
}
function quiet(t,seconds){
  const age=t-41.4
  const y=1.9-3.75*Math.pow(Math.max(0,(t-40)/1.4),1.74)
  const size=.73-.27*step(t,40.33,41.25)
  const pulse=heartbeat(seconds,[57.83,58.10,58.92,59.19])
  flare(960,540,650,bloom??'#86051a',.33+.34*Math.exp(-4*age*age)+.25*pulse)
  const r=.33+Math.max(0,age)*3.15
  water.tick(t,0,-2.35,r,.73+.22*pulse,age)
  ink.position.set(0,y,0);ink.scale.setScalar(size);ink.tick(t,.12+.41*step(t,40,41.4))
  sparks.tick(t,0,.2,-1.5,.78)
  sparks.scale.setScalar(1-step(age,-.26,.42))
  spray.spray(age,-2.35)
  if(age>.87){
    const dt=age-.87
    ink.position.y=-2.35+1.27+dt*(1.54-5.09*dt)
    ink.scale.setScalar(.135)
    ink.tick(t,.18)
  }
  if((age>.25&&age<=.87)||age>1.56)ink.scale.setScalar(0)
  // Follow the drop just enough to give the foreground rings room to spread.
  crane(age)
  render3d(ink,water,sparks,spray)
  sparks.scale.setScalar(1)
  resetCamera()
}
window.draw=seconds=>{
  const t=animationTime(seconds)
  fill(ground)
  if(t<6)opening(t,seconds)
  else if(t<40+extraCode+extraAgent)product.play(t,{ctx,red,paper,flare,fill,atmosphere,text,camera,render3d})
  else if(t<41.4+extraCode+extraAgent+extraRipple)quiet(t-extraCode-extraAgent,seconds)
  else if(t>=duration && installedSize)sizeEnding(t-duration)
  else reveal(t-extraCode-extraAgent-extraRipple)
  // Lens falloff and fixed grain unify the studio and product shots.
  const edge=ctx.createRadialGradient(960,540,510,960,540,1150)
  edge.addColorStop(0,light?'#9e354700':'#04020600')
  edge.addColorStop(1,light?'#9e35471c':'#0402065c')
  fill(edge,.68)
  ctx.save();ctx.globalAlpha=.018;ctx.fillStyle=pat
  ctx.fillRect(0,0,2176,1336);ctx.restore()
}
window.draw(0)
