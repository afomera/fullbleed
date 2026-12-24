import {chromium} from 'playwright'
import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'
const browser=await chromium.launch({channel:'chrome',headless:true})
try{
 for(const width of [1360,390,320,768]){
  const p=await browser.newPage({viewport:{width,height:820}})
  p.setDefaultTimeout(11000)
  p.on('pageerror',e=>console.error(e))
  const path=process.env.CHECK_URL||pathToFileURL(process.cwd()+'/site/index.html').href
  await p.goto(path)
  if(width===390 || width===768)await p.locator('.theme').click()
  const video=p.locator('.launch-sheet>video')
  const filmSource=async()=>{
    const mode=await p.locator('html').getAttribute('data-theme')==='light'?'light':'dark'
    const expected=mode==='light'?'assets/launch-film-light.mp4':'assets/launch.mp4'
    assert.equal(await video.getAttribute('src'),expected)
    assert.equal(await p.locator('.launch-teaser').getAttribute('href'),expected)
    return mode
  }
  const initial=await filmSource()
  assert.equal(await p.locator('.launch-time').innerText(),'1:17')
  const shot=async n=>p.screenshot({path:'.build/banner-'+width+'-'+n+'.png',clip:{x:0,y:0,width,height:n==='film'?740:340}})
  await p.evaluate(()=>document.fonts.ready)
  await shot('first')
  assert(await video.evaluate(v=>v.paused))
  const loop=p.locator('.launch-art video')
  await p.locator('.launch-teaser').hover()
  await p.waitForFunction(()=>document.querySelector('.launch-art video').currentTime>.15)
  assert.equal(await loop.getAttribute('src'),'assets/launch-'+initial+'.mp4')
  await shot('hover')
  await p.mouse.move(0,0)
  await p.waitForFunction(()=>document.querySelector('.launch-art video').paused)
  await p.emulateMedia({reducedMotion:'reduce'})
  await p.locator('.launch-teaser').hover()
  assert(await loop.evaluate(v=>v.paused))
  await p.locator('.launch-teaser').click()
  await p.waitForFunction(()=>document.querySelector('.launch-sheet>video').currentTime>.65)
  if(process.env.CHECK_URL){
    assert(Math.abs(await video.evaluate(v=>v.duration)-77)<.05)
    assert.equal(await video.evaluate(v=>v.muted),false)
    await video.evaluate(v=>{v.textTracks[0].mode='showing'})
    await p.waitForFunction(()=>document.querySelector('track').readyState===2)
    assert.equal(await video.evaluate(v=>v.textTracks[0].cues.length),21)
    await video.evaluate(v=>v.currentTime=10)
    await p.waitForFunction(()=>document.querySelector('.launch-sheet>video').currentTime>10.15)
  }
  await shot('film')
  if(process.env.CHECK_URL){
    const readyAt=async time=>p.waitForFunction(time=>{
      const v=document.querySelector('.launch-sheet>video')
      return v.readyState>=2 && !v.seeking && v.currentTime>=time-.04
    },time)
    await video.evaluate(v=>{
      v.muted=true
      v.volume=.36
      v.playbackRate=.75
      v.currentTime=73.6
    })
    await readyAt(73.6)
    const before=await video.evaluate(v=>v.currentTime)
    await p.locator('.theme').click()
    assert.notEqual(await filmSource(),initial)
    await readyAt(before+.15)
    assert(await video.evaluate(v=>!v.paused))
    assert(await video.evaluate(v=>v.currentTime)<before+1.8)
    assert.deepEqual(await video.evaluate(v=>[v.muted,v.volume,v.playbackRate,v.textTracks[0].mode]),[true,.36,.75,'showing'])
    await video.evaluate(v=>{v.pause();v.currentTime=74.45})
    await readyAt(74.45)
    await video.screenshot({path:'.build/finder-'+width+'-switched.png'})
    await p.locator('.theme').click()
    assert.equal(await filmSource(),initial)
    await readyAt(74.45)
    assert(await video.evaluate(v=>v.paused && Math.abs(v.currentTime-74.45)<.05))
    await video.screenshot({path:'.build/finder-'+width+'-restored.png'})
    await video.focus()
  }
  await p.keyboard.press('Escape')
  assert(await video.evaluate(v=>v.paused))
  await p.reload()
  assert.equal(await filmSource(),initial)
  const tab=p.locator('.launch-tab')
  await tab.waitFor({state:'visible'})
  await shot('folded')
  const {x,y}=await tab.boundingBox()
  await p.mouse.move(x+20,y+10)
  await p.mouse.down()
  await p.mouse.move(x+20,y+63,{steps:5})
  await p.mouse.up()
  await p.waitForFunction(()=>document.querySelector('.launch-sheet>video').currentTime>.15)
  await p.locator('.launch-dismiss').click()
  assert(await video.evaluate(v=>v.paused))
  assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
  await p.keyboard.press('Enter')
  assert(await video.isVisible())
  console.log('ok', width)
  await p.close()
 }
}finally{await browser.close()}
