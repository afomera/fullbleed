// Edit the original Sound takes against the native editor capture clock.
import {reviewSize} from './review.mjs'
import {existsSync, mkdirSync} from 'node:fs'
import {spawnSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {searches,duration,soundtrackTime,diagramSteps,tabClick,agentSteps} from './timing.mjs'
const dir=fileURLToPath(new URL('../.build/launch/',import.meta.url))
mkdirSync(dir,{recursive:true})
process.chdir(dir)
const ending=process.argv.includes('--ending')
const comparison=ending?reviewSize().comparison:0
const sources=ending?['mix','keyboard','foley','bleep']:['impact69','keyboard','foley']
function mix(...args){
  const ff=spawnSync('ffmpeg',['-v','error','-y',...args],{stdio:'inherit'})
  if(ff.status!==0)throw Error('Audio edit failed')
}
if(!sources.every(s=>existsSync(s+'.wav'))){
  // A clean checkout has the approved 77-second mix in the published movie.
  // The standalone ending overlaps the last four seconds of the main edit.
  const movie='../../site/assets/launch.mp4'
  const check=spawnSync('ffprobe',['-v','error','-show_entries','format=duration','-of','csv=p=0',movie])
  if(check.status!==0 || Math.abs(Number(check.stdout)-(duration+8))>.05)
    throw Error('Missing original recordings and matching site video')
  mix('-i',movie,'-map','0:a','-ss',ending?duration-4:0,'-t',ending?9+comparison:duration,
      '-c:a','pcm_s24le',ending?'ending.wav':'mix.wav')
  process.exit(0)
}
const tracks=[]
function cue(source,at,start,len,gain,rate=1,fade=.009){
  const id=sources.indexOf(source)
  const filters=['atrim=start='+start+':duration='+len,'asetpts=PTS-STARTPTS',
    'afade=t=in:d=0.002','afade=t=out:st='+(len-fade)+':d='+fade,
    ...(source==='impact69'?[
      "volume='if(lt(t,62.3),1,1.2)':eval=frame"
    ]:[]),
    'asetrate='+Math.round(rate*48000),'aresample=48000','volume='+gain,
    'adelay='+Math.round(at*1000)+':all=1']
  tracks.push('['+id+':a]'+filters.join(',')+'[c'+tracks.length+']')
}
// Offsets are attack positions within the source clips. Apply offsets
// after mapping the UI action, so even rapid cuts keep the same latency.
const at=time=>ending?time:soundtrackTime(time)
function click(time,soft=false){
  const start=soft?5.22:4.56
  cue('foley',at(time)-(soft ? .1 : .13),start,.42,.83)
}
const taps=[[1.49,2.75],[2.39,2.4],[4.28,2.1],[4.85,3.8],[3.17,1.28],[5.89,1.65]]
function tap(time,index){
  const [start,gain]=taps[index]
  cue('keyboard',at(time)-.019,start-.019,.182,gain)
}
if(ending){
  cue('mix',0,duration-4,4,1)
  tap(4.21,1);tap(4.82,3)
  cue('foley',5.73,12.76,1.88,.71)
  cue('foley',6.41,6,1.53,.68,1.54)
  if(comparison){
    click(7.71,true)
    cue('foley',8.69,9.62,.56,.66,1.17,.1)
  }
  tap(7.71+comparison,2);tap(7.99+comparison,4)
  cue('bleep',8.28+comparison,.16,.46,.46)
}else{
  cue('impact69',0,0,duration,.60,1,.48)
  cue('foley',at(5.10)-.08,12.75,2.1,.66)
  tap(7.98,0);tap(8.97,3);tap(9.24,1);tap(9.48,2);tap(10,5)
  click(11.52)
  for(const [i,time] of [12.16,12.71,12.8,13.1,13.49,13.65,13.77].entries())tap(time,i%5)
  click(16,true)
  for(const [i,{open,keys,enter}] of searches.entries()){
    click(open)
    keys.forEach((at,j)=>tap(at,(j+i)%5))
    tap(enter,5)
  }
  diagramSteps.slice(1).forEach((time,i)=>tap(time,i))
  click(tabClick,true)
  // Both command labels type in groups, then the draft changes.
  for(const [start,hit] of [[39.65,agentSteps[1]],[42.43,agentSteps[2]]]){
    for(let j=0;j<7;j++)tap(start+.08+j*(hit-start-.31)/6,j%5)
    tap(hit,5)
  }
  click(51.42,true)
  cue('foley',at(53),9,2.57,.62)
  cue('foley',at(57.4)-.08,12.75,3.25,.75,1,.36)
  cue('foley',at(57.4)+.16,11.72,1,.64,.74,.12)
}
const len=ending?9+comparison:duration
const master=tracks.map((_,i)=>'[c'+i+']').join('')+'amix=inputs='+tracks.length+
  ':normalize=0,volume='+(ending?1:1.5)+',alimiter=limit=0.87:level=false:latency=true,asetpts=N/SR/TB,apad=whole_dur='+len+',atrim=duration='+len+'[mix]'
mix(...sources.flatMap(s=>['-i',s+'.wav']),'-filter_complex',[...tracks,master].join(';'),'-map','[mix]','-c:a','pcm_s24le',ending?'ending.wav':'mix.wav')
