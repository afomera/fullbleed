// Offline banner loops. The homepage only downloads the active loop on demand.
import {chromium} from 'playwright'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {readFile} from 'node:fs/promises'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('.',import.meta.url)))
const browser=await chromium.launch({executablePath:process.env.CHROMIUM,args:['--use-angle=metal','--enable-gpu']})
try {
  const page=await browser.newPage()
  await page.route('http://banner.local/**', async route=>{
    const name=new URL(route.request().url()).pathname.slice(1)
    if(!name)return route.fulfill({contentType:'text/html',body:'<canvas></canvas>'})
    if(!['objects.mjs','node_modules/three/build/three.module.js','node_modules/three/build/three.core.js'].includes(name))return route.abort()
    await route.fulfill({contentType:'text/javascript',body:await readFile(name)})
  })
  await page.goto('http://banner.local/')
  await page.evaluate(async()=>{
    const {T,droplet}=await import('/objects.mjs')
    const w=960,h=336
    const canvas=document.querySelector('canvas')
    canvas.width=w;canvas.height=h
    const ctx=canvas.getContext('2d')
    const gl=new T.WebGLRenderer({alpha:true,antialias:true})
    gl.setSize(w,h)
    const scene=new T.Scene(),camera=new T.PerspectiveCamera(35,w/h,.1,90)
    camera.position.z=10
    const drop=droplet()
    scene.add(drop)
    const tau=2*Math.PI
    // Exponential spacing gives a vanishing point. Advance six sheets
    // while rolling by exactly six angular steps so the seam disappears.
    window.frame=(light,t)=>{
      const a=t*tau
      ctx.save()
      ctx.translate(w/2,h/2)
      const glow=ctx.createRadialGradient(0,0,16,0,0,510)
      glow.addColorStop(0,light?'#fcbfb7':'#a30827')
      glow.addColorStop(.48,light?'#ffe5d7':'#4f0619')
      glow.addColorStop(1,light?'#f9efe2':'#160d11')
      ctx.fillStyle=glow
      ctx.fillRect(-w/2,-h/2,w,h)
      for(let j=-8;j<49;j++){
        const k=j+6*t
        const r=73*Math.exp(.054*k)
        const sheen=(1+Math.cos(.62*k-a))*.5
        const alpha=Math.min(1,Math.max(0,k/6))
        ctx.save()
        ctx.rotate(k*.082+.18+.18*Math.sin(a))
        ctx.fillStyle=light?'#fffdf703':'#19030a03'
        ctx.strokeStyle=light?'#c8213c':'#ff2449'
        ctx.lineWidth=(1.55+r*.005)
        ctx.globalAlpha=alpha*(light?.50:.83)
        ctx.strokeRect(-r,-r,2*r,2*r)
        ctx.fillRect(-r,-r,2*r,2*r)
        ctx.globalAlpha=alpha*(.2+sheen*.75)
        ctx.strokeStyle=light?'#df1331':'#ff8c81'
        ctx.beginPath();ctx.moveTo(-r,r);ctx.lineTo(-r,-r);ctx.lineTo(r,-r);ctx.stroke()
        ctx.restore()
      }
      ctx.restore()
      drop.tick(2.6+1.94*Math.sin(a),.89+.064*Math.sin(a))
      const beat=Math.pow(Math.max(0,Math.cos(a*2)),10)
      drop.scale.setScalar(1.14+.045*beat)
      drop.rotation.z=.085*Math.sin(a)
      drop.position.set(.07*Math.sin(a),-.30+.09*Math.sin(a*2),1)
      gl.render(scene,camera)
      ctx.drawImage(gl.domElement,0,0)
      return canvas.toDataURL('image/png').split(',')[1]
    }
  })
  for(const theme of ['dark','light']){
    const out='../site/assets/launch-'+theme
    const ff=spawn('ffmpeg',['-y','-v','error','-f','image2pipe','-framerate','36','-i','-','-an','-pix_fmt','yuv420p','-c:v','libx264','-crf','20','-preset','slow','-movflags','+faststart',out+'.mp4'],{stdio:['pipe','inherit','inherit']})
    const done=once(ff,'close')
    for(let i=0;i<108;i++){
      const frame=Buffer.from(await page.evaluate(([l,t])=>window.frame(l,t),[theme==='light',i/108]),'base64')
      if(!i){
        const still=spawn('magick',['png:-','-quality','92',out+'.webp'])
        still.stdin.end(frame)
        if((await once(still,'close'))[0])throw Error('Poster export failed')
      }
      if(!ff.stdin.write(frame))await once(ff.stdin,'drain')
    }
    ff.stdin.end()
    if((await done)[0])throw Error('Loop encoding failed')
  }
} finally {await browser.close()}
