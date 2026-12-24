import {reviewSize} from './review.mjs'
import {duration as length} from './timing.mjs'
// The local server only exposes the film, its dependencies and the website artwork.
import { chromium } from 'playwright'
import { createServer } from 'node:http'
import { once } from 'node:events'
import { createReadStream, existsSync, mkdirSync, writeFileSync } from 'node:fs'
import { dirname, extname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { spawn } from 'node:child_process'
const root=resolve(dirname(fileURLToPath(import.meta.url)),'..')
const out=resolve(root,'.build/launch')
const theme=process.env.FILM_THEME || 'dark'
if (!['light','dark'].includes(theme)) throw Error('FILM_THEME must be light or dark')
mkdirSync(out,{recursive:true})
const types={'.mjs':'text/javascript','.js':'text/javascript','.html':'text/html','.ttf':'font/ttf','.webp':'image/webp','.png':'image/png'}
const server=createServer((req,res)=>{
  const name=new URL(req.url,'http://localhost').pathname
  const type=types[extname(name)]
  if (!type || !/^\/(launch|\.build\/launch\/demo(?:-light)?|site\/(assets|fonts))\//.test(name)) return res.writeHead(404).end()
  res.writeHead(200,{'Content-Type':type})
  createReadStream(resolve(root,name.slice(1))).on('error',()=>res.destroy()).pipe(res)
})
server.listen(0,'127.0.0.1')
await once(server,'listening')
const browserPath=process.env.CHROMIUM
const width=Number(process.env.WIDTH||1920)
const fps=Number(process.env.FPS||60)
// The alternate ending is an independent review export. Always measure
// the installed bundle, counting a CLI symlink once without following it.
const review=process.argv[2]==='--review'
const ending=process.argv[2]==='--ending'
const finale=process.argv[2]==='--finale'
const {size,comparison}=ending||review?reviewSize():{size:'',comparison:0}
if(size)console.log('Installed size:',size,'Finder comparison:',comparison,'seconds')
const samples=process.argv.slice(ending||finale||review?3:2).map(Number)
const start=ending?length-4:finale?length-13:0, duration=ending?9+comparison:review?length+5+comparison:length-start
let browser
try {
  browser=await chromium.launch({executablePath:browserPath,args:process.platform==='darwin'?['--use-angle=metal','--enable-gpu','--ignore-gpu-blocklist']:[]})
  const p=await browser.newPage()
  p.on('console',msg=>console.log(msg.text().slice(0,400)))
  p.on('pageerror',e=>console.error(e))
  const params=new URLSearchParams({w:width,size,comparison,theme})
  await p.goto('http://127.0.0.1:'+server.address().port+'/launch/index.html?'+params)
  await p.waitForFunction(()=>window.draw!==undefined)
  async function frame(t) {
    return Buffer.from(await p.evaluate(t=>{
      window.draw(t)
      return document.querySelector('#frame').toDataURL('image/jpeg',0.965).split(',')[1]
    },t),'base64')
  }
  if (samples.length) {
    for(let t of samples) writeFileSync(resolve(out,'test-'+t+'.jpg'),await frame(t))
  } else {
    const audio=resolve(out,ending?'ending.wav':'mix.wav')
    if(!existsSync(audio)) throw Error('Run mix.sh first.')
    const args=['-v','error','-y','-f','image2pipe','-c:v','mjpeg','-framerate',fps,'-i','-','-ss',String(finale?start:0),'-i',audio,
      ...(review?['-ss','4','-i',resolve(out,'ending.wav'),'-filter_complex','[1:a][2:a]concat=n=2:v=0:a=1[mix]','-map','0:v','-map','[mix]']:[]),
      ...(ending?['-af','apad','-t',String(duration)]:[]),
      '-vf','scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p',
      '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:v','libx264','-crf','18','-preset','medium',
      '-c:a','aac','-b:a','256k','-movflags','+faststart',resolve(out,review?'FullBleed-review-'+theme+'.mp4':ending?'Size-ending-bleep.mp4':finale?'Finale.mp4':'FullBleed-'+length+'.mp4')]
    const ff=spawn('ffmpeg',args,{stdio:['pipe','inherit','inherit']})
    const done=once(ff,'close')
    try {
      for(let i=0;i<duration*fps;i++){
        if (!ff.stdin.write(await frame(start+i/fps))) await once(ff.stdin,'drain')
        if (i%fps===0) console.log(i/fps+' / '+duration)
      }
    } finally {ff.stdin.end()}
    if ((await done)[0]!==0) throw Error('Encoding failed')
  }
} finally {await browser?.close();server.close()}
