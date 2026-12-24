// Render the share card from the actual homepage typography and vector cover.
import { chromium } from '../launch/node_modules/playwright/index.mjs'
import { fileURLToPath } from 'node:url'

const browser = await chromium.launch({ channel: 'chrome' })
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 630 } })
  await page.route('**/*.js', route => route.abort())
  await page.goto(new URL('../site/index.html', import.meta.url).href)
  await page.evaluate(() => {
    const hero = document.querySelector('.hero')
    hero.prepend(document.querySelector('header .brand'))
    hero.querySelector('.intro p').innerHTML = 'A <mark>native editor for Mac</mark>.'
    hero.querySelector('.actions').remove()
    document.body.replaceChildren(hero)
  })
  await page.addStyleTag({ content: `
    .hero{width:100%;height:630px;display:flex;padding:48px 0 0 72px;overflow:hidden}
    .brand{position:absolute;left:72px;top:72px;font-size:34px;gap:14px}
    .brand img{width:46px;height:46px}
    .intro h1{font-size:102px}
    .intro p{margin:49px 0 0;font-size:28px}
    .art{width:620px;right:-12px}
  ` })
  await page.evaluate(async () => {
    await document.fonts.ready
    await document.querySelector('.brand img').decode()
    if ([...document.fonts].some(font => font.status === 'error')) throw Error('Missing Atlas font')
  })
  await page.screenshot({ path: fileURLToPath(new URL('../site/assets/fullbleed.png', import.meta.url)) })
} finally {
  await browser.close()
}
