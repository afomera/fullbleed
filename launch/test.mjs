import assert from 'node:assert/strict'
import {editorTime, animationTime, soundtrackTime, cuts, productScene, searches, extraCode, duration} from './timing.mjs'

for(const fps of [30,60]){
  let previous=0
  const entrances=[],scenes=[]
  for(let frame=0;frame<duration*fps;frame++){
    const time=frame/fps
    const t=editorTime(time)
    const next=productScene(time)
    if(next!==scenes.at(-1)?.[1])scenes.push([time,next])
    assert(t>=previous && t-previous<=1/fps+1e-7)
    for(const cue of [26,28,29,30,32,33,34,35,36,37]){
      if(previous<cue && t>=cue)entrances.push(time)
    }
    previous=t
  }
  assert.deepEqual(scenes,[
    [0,'editor'],[17,'languages'],[34,'actions'],[38,'agents'],
    [46,'themes'],[50,'builder'],[53,'cascade']
  ])
  assert.deepEqual(entrances,[34,36,37,46,48,49,50,51,52,53])
}
let last=0
for(const {name,start,open,keys,enter} of searches){
  assert.equal(keys.length,name.length)
  for(const cue of [start,open,...keys,enter]){
    assert(cue>last && cue<26+extraCode)
    last=cue
  }
}

// Check the exported clock separately. Every cut, including every
// typed letter, must survive frame quantization in both versions.
for(const fps of [30,60]){
  let lastPicture=-1,lastAudio=-1
  for(const [picture,audio] of cuts){
    assert(picture>lastPicture && audio>lastAudio)
    assert.equal(animationTime(audio),picture)
    assert.equal(soundtrackTime(picture),audio)
    const first=Math.ceil(audio*fps)/fps
    assert(animationTime(first)>=picture)
    assert(animationTime(first-1/fps)<picture)
    lastPicture=picture
    lastAudio=audio
  }
  for(let frame=0;frame<fps*(duration+8);frame++){
    const time=frame/fps
    const picture=animationTime(time)
    assert(Math.abs(soundtrackTime(picture)-time)<1e-7)
    if(time>=duration)assert.equal(picture,time)
  }
}
for(const {keys,enter,open} of searches){
  for(const time of [open,...keys,enter])assert(cuts.some(([picture])=>picture===time))
}
assert.deepEqual([46,47,48,49].map(soundtrackTime),[45.81,46.91,48.01,49.08])
