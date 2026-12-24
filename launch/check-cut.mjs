// Check the delivered files, including AAC encoder delay. Decode small
// frames and find the biggest frame difference near each hard cut.
import {spawnSync} from 'node:child_process'
import {resolve,dirname} from 'node:path'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
import {soundtrackTime,searches,diagramSteps,agentSteps,tabClick} from './timing.mjs'

const movie=process.argv[2]
if(!movie)throw Error('Pass a rendered MP4 as the first argument')
const mix=resolve(dirname(fileURLToPath(import.meta.url)),'../.build/launch/mix.wav')
function run(command,args){
  const result=spawnSync(command,['-v','error',...args],{maxBuffer:96*1024*1024})
  if(result.status!==0)throw result.error||Error(result.stderr.toString())
  return result.stdout
}
const [num,den]=run('ffprobe',['-select_streams','v:0','-show_entries','stream=r_frame_rate',
  '-of','csv=p=0',movie]).toString().trim().split('/').map(Number)
const fps=num/den
const pixels=160*90
const frames=run('ffmpeg',['-i',movie,'-an','-vf','scale=160:90','-pix_fmt','gray','-f','rawvideo','-'])
function audio(file){
  const pcm=run('ffmpeg',['-i',file,'-vn','-ac','1','-ar','8000','-f','s16le','-'])
  return new Int16Array(pcm.buffer,pcm.byteOffset,pcm.length/2)
}
const encoded=audio(movie),original=audio(mix)
function lagAt(t){
  // At 8 kHz a sample spans 0.125 ms. Search +/- 50 ms over 250 ms.
  const start=Math.round((t-.08)*8000)
  let best=-Infinity,offset
  for(let lag=-400;lag<=400;lag++){
    let dot=0,power=0
    for(let i=start;i<start+2000;i++){
      const sample=encoded[i+lag]
      dot+=sample*original[i]
      power+=sample*sample
    }
    const score=dot/Math.sqrt(power)
    if(score>best){best=score;offset=lag}
  }
  return offset/8
}
function changeAt(t){
  let best=-1,frame
  for(let n=Math.round(t*fps)-3;n<=Math.round(t*fps)+3;n++){
    let diff=0
    for(let i=n*pixels;i<(n+1)*pixels;i++)diff+=Math.abs(frames[i]-frames[i-pixels])
    if(diff>best){best=diff;frame=n}
  }
  assert(best>0)
  return frame
}
const events=[7.98,10,11.52,15,16,17,18,...searches.flatMap(s=>[s.open,s.enter]),
  ...diagramSteps,36.5,tabClick,...agentSteps,46,47,48,49,50,51.42,53]
const results=events.map(event=>{
  const t=soundtrackTime(event)
  const frame=changeAt(t)
  return {cue:t,frame,framesOff:+(frame-t*fps).toFixed(2),audioLagMs:lagAt(t)}
})
console.table(results)
assert(results.every(row=>Math.abs(row.audioLagMs)<=2),'Check encoded audio delay')
assert(results.every(row=>Math.abs(row.framesOff)<=1),'Check visual timing')
