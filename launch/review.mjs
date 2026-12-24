import {existsSync,lstatSync,readdirSync} from 'node:fs'
import {resolve} from 'node:path'
import {fileURLToPath} from 'node:url'

// Count the CLI symlink once, without following it into the main binary.
function installedBytes(path){
  const st=lstatSync(path)
  if(!st.isDirectory())return st.size
  return readdirSync(path).reduce((size,name)=>size+installedBytes(resolve(path,name)),0)
}

export function reviewSize(){
  const app=process.env.FILM_APP ? resolve(process.env.FILM_APP) :
    fileURLToPath(new URL('../.build/release/0.1.0-5/FullBleed.app/',import.meta.url))
  if(!existsSync(resolve(app,'Contents/MacOS/FullBleed')))throw Error('Set FILM_APP to the signed, stapled FullBleed.app')
  const mb=installedBytes(app)/1e6
  // Both Finder stills must be refreshed when the displayed value changes.
  if(mb.toFixed(1)!=='3.8')throw Error('Recapture both Finder stills for '+mb.toFixed(1)+' MB and update review.mjs')
  return {size:mb.toFixed(2)+' MB',comparison:3}
}
