// Regenerate the Finder background from the same vector cover and fonts as the site.
// The shipping DMG uses the checked-in TIFF, so packaging doesn't require Node.
import { chromium } from '../launch/node_modules/playwright/index.mjs'
import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

process.chdir(fileURLToPath(new URL('..', import.meta.url)))
const out = '.build/installer-art'
mkdirSync(out, {recursive:true})
const homepage = readFileSync('site/index.html','utf8')
const cover = homepage.match(/<button class="art"[^>]*>\s*(<svg[\s\S]*?<\/svg>)/)?.[1]
if (!cover) throw Error('Missing FullBleed cover on homepage')
const browser = await chromium.launch({channel:'chrome'})
try {
  for (const scale of [1,2]) {
    const page = await browser.newPage({viewport:{width:660,height:420},deviceScaleFactor:scale})
    await page.goto(new URL('installer.html', import.meta.url).href)
    await page.locator('#art').evaluate((el, svg) => { el.innerHTML = svg }, cover)
    await page.evaluate(async () => {
      await document.fonts.ready
      for (const font of document.fonts) {
        if (font.status === 'error') throw Error('Cannot load '+font.family)
      }
    })
    const file = out+'/background-'+scale+'x'
    await page.screenshot({path:file+'.png'})
    execFileSync('magick',[file+'.png','-alpha','off','-units','PixelsPerInch','-density',String(72*scale),'-compress','LZW',file+'.tiff'])
    await page.close()
  }
} finally {
  await browser.close()
}
execFileSync('tiffutil',['-cathidpicheck',out+'/background-1x.tiff',out+'/background-2x.tiff','-out','release/FullBleed.tiff'])
