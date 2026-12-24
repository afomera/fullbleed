const gallery = document.querySelector('#gallery')
const preview = document.querySelector('dialog')
const search = document.querySelector('.search input')
const filters = document.querySelectorAll('[data-filter]')
const statusLine = document.querySelector('#status')
const lines = [
  '<strong># Field notes</strong>',
  '',
  'A <b>**quiet**</b> afternoon.',
  '',
  '<b>```js</b>',
  '<b>const</b> sky = <i>\'rose\'</i>',
  '<b>let</b> light = <u>42</u>',
  '<em>paint</em>(sky, light)',
  '<b>```</b>',
  '',
  '<strong>-</strong> [x] Save the sketch'
]
function source(element, full) {
  for (const [i, line] of lines.entries()) {
    if (!full && i >= 9) break
    const row = document.createElement('span')
    row.innerHTML = line
    element.append(row)
  }
}
source(preview.querySelector('.source'), true)
preview.querySelector('.close').onclick = () => preview.close()
preview.addEventListener('click', event => {
  if (event.target === preview && !preview.matches(':hover')) preview.close()
})
function styleSample(element, palette) {
  for (const [key, value] of Object.entries(palette)) {
    if (typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value)) element.style.setProperty('--p-' + key, value)
  }
}
const pairs = new Map()
const singles = [], families = []
let rules
function luminance(hex) {
  const [r, g, b] = hex.slice(1).match(/../g).map(value => {
    const c = parseInt(value, 16) / 255
    return c <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4
  })
  return .2126 * r + .7152 * g + .0722 * b
}
function contrastReport(theme) {
  const rows = []
  for (const {kind, on, colors} of rules) {
    for (const bg of on) for (const fg of colors) {
      const x = luminance(theme[fg]) + .05, y = luminance(theme[bg]) + .05
      const ratio = Math.max(x,y) / Math.min(x,y)
      const aa = ratio >= (kind === 'icon' ? 3 : 4.5)
      const grade = !aa ? 'Fail' : kind === 'text' && ratio >= 7 ? 'AAA' : 'AA'
      rows.push({bg, fg, kind, ratio, aa, grade})
    }
  }
  const report = document.createElement('section')
  const title = document.createElement('h3')
  title.textContent = theme.name + ' · ' + rows.filter(row => row.aa).length + '/' + rows.length + ' pass AA'
  report.append(title)
  rows.sort((a,b) => a.aa - b.aa || a.ratio - b.ratio)
  for (const {bg, fg, kind, ratio, grade} of rows) {
    const row = document.createElement('div')
    for (const value of [fg + ' on ' + bg + (kind === 'icon' ? ' (icon)' : ''), (Math.floor(ratio * 100) / 100).toFixed(2) + ':1', grade]) {
      const cell = document.createElement('span')
      cell.textContent = value
      row.append(cell)
    }
    if (grade === 'Fail') row.className = 'fail'
    report.append(row)
  }
  return report
}
function familyLink(link, pair) {
  link.hidden = !pair
  if (!pair) return
  link.href = 'fullbleed://family/' + pair.slug
  link.title = 'Install ' + pair.light.name + ' and ' + pair.dark.name
  link.setAttribute('aria-label', link.title + ' in FullBleed')
}
function links(element, slug, palette) {
  familyLink(element.querySelector('.pair'), pairs.get(slug))
  const open = element.querySelector('.open')
  open.href = 'fullbleed://theme/' + slug
  open.setAttribute('aria-label', 'Open ' + palette.name + ' in FullBleed')
  const download = element.querySelector('.json')
  download.href = 'data:application/json;charset=utf-8,' + encodeURIComponent(JSON.stringify(palette, null, 2) + '\n')
  download.download = slug + '.json'
  download.setAttribute('aria-label', 'Download ' + palette.name + ' JSON')
}

function cardFor(palette) {
  const card = document.querySelector('#card').content.firstElementChild.cloneNode(true)
  card.dataset.tone = palette.dark ? 'dark' : 'light'
  card.querySelector('h2').textContent = palette.name
  styleSample(card, palette)
  source(card.querySelector('.source'), false)
  for (const key of ['accent', 'violet', 'blue', 'green', 'gold']) {
    const dot = document.createElement('i')
    dot.style.background = palette[key]
    card.querySelector('.swatches').append(dot)
  }
  const sample = card.querySelector('.sample')
  sample.setAttribute('aria-label', 'Preview ' + palette.name)
  return card
}
function showPreview(name, palettes) {
  const pair = palettes.length === 2
  preview.querySelector('.contrast').open = false
  preview.querySelector('.reports').replaceChildren(...palettes.map(contrastReport))
  preview.scrollTop = 0
  preview.querySelector('h2').textContent = name
  preview.querySelector('.spread').hidden = pair
  preview.querySelector('.duo').hidden = !pair
  preview.querySelector('.open').hidden = pair
  preview.querySelector('.json').hidden = pair
  preview.showModal()
}
function addCard(slug, palette) {
  const card = cardFor(palette)
  // Family names can differ from their members, e.g. IntelliJ and Darcula.
  card.dataset.family = pairs.get(slug)?.name || ''
  card.querySelector('.sample').onclick = () => {
    styleSample(preview, palette)
    links(preview, slug, palette)
    showPreview(palette.name, [palette])
  }
  links(card, slug, palette)
  singles.push(card)
}
function addFamily(pair) {
  const card = cardFor(pair.light)
  card.classList.add('family')
  card.querySelector('h2').textContent = pair.name
  card.dataset.variants = pair.light.name + ' ' + pair.dark.name
  const sample = card.querySelector('.sample')
  const night = document.createElement('span')
  night.className = 'night'
  night.setAttribute('aria-hidden', 'true')
  styleSample(night, pair.dark)
  night.append(...Array.from(sample.children, child => child.cloneNode(true)))
  sample.append(night)
  sample.setAttribute('aria-label', 'Preview ' + card.dataset.variants)
  card.querySelector('.swatches').remove()
  card.querySelector('.open').remove()
  card.querySelector('.json').remove()
  const link = card.querySelector('.pair')
  familyLink(link, pair)
  card.querySelector('.title-row').append(link)
  card.querySelector('.links').textContent = pair.light.name + ' + ' + pair.dark.name
  sample.onclick = () => {
    const duo = preview.querySelector('.duo')
    duo.replaceChildren()
    for (const variant of [pair.light, pair.dark]) {
      const panel = document.createElement('div')
      panel.className = 'source'
      styleSample(panel, variant)
      const title = document.createElement('h3')
      title.textContent = variant.name
      panel.append(title)
      source(panel, true)
      duo.append(panel)
    }
    familyLink(preview.querySelector('.pair'), pair)
    showPreview(pair.name, [pair.light, pair.dark])
  }
  families.push(card)
}

let tone = 'all'
const normalize = text => text.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f\s-]/g, '')
function filter() {
  let visible = 0
  const paired = tone === 'families'
  const cards = paired ? families : singles
  if (gallery.firstElementChild !== cards[0]) gallery.replaceChildren(...cards)
  for (const card of gallery.children) {
    const names = [card.querySelector('h2').textContent, card.dataset.variants, card.dataset.family].join(' ')
    card.hidden = (!paired && tone !== 'all' && tone !== card.dataset.tone) ||
      !normalize(names).includes(normalize(search.value))
    if (!card.hidden) visible++
  }
  const unit = paired ? (visible === 1 ? ' family' : ' families') : (visible === 1 ? ' theme' : ' themes')
  statusLine.textContent = visible ? visible + unit : 'No matching themes. Try another name or filter.'
  statusLine.classList.toggle('visually-hidden', visible > 0)
}
function selectFilter() {
  tone = [...filters].find(button => '#' + button.dataset.filter === location.hash)?.dataset.filter || 'all'
  for (const button of filters) button.setAttribute('aria-pressed', String(button.dataset.filter === tone))
  filter()
}
for (const button of filters) {
  button.onclick = () => {
    const url = new URL(location.href)
    url.hash = button.dataset.filter === 'all' ? '' : button.dataset.filter
    history.replaceState(null, '', url)
    selectFilter()
  }
}
window.addEventListener('hashchange', selectFilter)
search.oninput = filter

async function loadGallery() {
  const [palettes, catalog, checks] = await Promise.all(['palettes.json', 'families.json', 'contrast.json'].map(async path => {
    const response = await fetch(path)
    if (!response.ok) throw new Error('Could not load theme catalog')
    return response.json()
  }))
  rules = checks
  for (const [slug, {name, light, dark}] of Object.entries(catalog)) {
    const pair = {slug, name, light: palettes[light], dark: palettes[dark]}
    pairs.set(light, pair)
    pairs.set(dark, pair)
    addFamily(pair)
  }
  for (const [slug, palette] of Object.entries(palettes)) addCard(slug, palette)
  for (const button of filters) {
    const count = document.createElement('span')
    const key = button.dataset.filter
    count.textContent = key === 'all' ? singles.length : key === 'families' ? families.length :
      singles.filter(card => card.dataset.tone === key).length
    button.append(count)
  }
  // Each page of the swatch book uses the actual syntax colors.
  for (const [i, slug] of ['gruvbox-dark','catppuccin-mocha','nord','dracula','tokyo-night'].entries()) {
    const strip = document.createElement('i')
    styleSample(strip, palettes[slug])
    strip.style.setProperty('--angle', (i * 27 - 55) + 'deg')
    document.querySelector('.fan').append(strip)
  }
  selectFilter()
}
loadGallery().catch(() => {
  statusLine.textContent = 'Couldn’t load the themes. Refresh the page to try again.'
})
