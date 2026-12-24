const views = {
  source: ['⌘1', 'Edit the Markdown directly'],
  split: ['⌘2', 'Source and preview together'],
  preview: ['⌘3', 'Read the rendered document'],
  visual: ['⌘4', 'Edit the formatted page']
}
const shot = document.querySelector('#shot')
const theme = document.querySelector('.theme')
const buttons = document.querySelectorAll('[data-mode]')
const root = document.documentElement
let mode = 'split'

function update() {
  const light = root.dataset.theme === 'light'
  theme.title = light ? 'Use dark mode' : 'Use light mode'
  theme.setAttribute('aria-label', theme.title)
  document.querySelector('meta[name=theme-color]').content = light ? '#faf8f3' : '#0e0d0e'
  if (!shot) return
  for (const button of buttons) button.setAttribute('aria-pressed', String(button.dataset.mode === mode))
  document.querySelector('#shortcut').textContent = views[mode][0]
  document.querySelector('#caption').textContent = views[mode][1]
  shot.src = 'assets/' + mode + (light ? '-light' : '') + '.webp'
  shot.alt = 'Field notes in FullBleed, ' + mode + ' view, ' + (light ? 'light' : 'dark') + ' mode'
  shot.parentElement.href = shot.src
}
for (const button of buttons) {
  button.addEventListener('click', () => {
    mode = button.dataset.mode
    update()
  })
}
theme.addEventListener('click', () => {
  root.dataset.theme = root.dataset.theme === 'light' ? 'dark' : 'light'
  try {
    if (sessionStorage.getItem('fullbleed-preview')) {
      sessionStorage.setItem('fullbleed-preview', root.dataset.theme)
      const url = new URL(location.href)
      if (url.searchParams.has('theme')) {
        url.searchParams.set('theme', root.dataset.theme)
        history.replaceState(null, '', url)
      }
    } else localStorage.setItem('fullbleed-theme', root.dataset.theme)
  } catch {}
  update()
})
update()

// A blocked clipboard still leaves the example selected for manual copying.
function bindCopy(button, label, getCode) {
  const initial = label.textContent
  let timer
  function reset() {
    clearTimeout(timer)
    label.textContent = initial
  }
  button.addEventListener('click', async () => {
    const code = getCode()
    try {
      await navigator.clipboard.writeText(code.textContent)
      if (code !== getCode()) return
      label.textContent = 'Copied'
    } catch {
      if (code !== getCode()) return
      window.getSelection().selectAllChildren(code)
      label.textContent = 'Selected'
    }
    clearTimeout(timer)
    timer = setTimeout(reset, 1800)
  })
  return reset
}

function mountExamples(section) {
  const group = section.querySelector('.commands')
  const commands = group.querySelectorAll('button')
  const copy = section.querySelector('.copy-example')
  const reset = bindCopy(copy, copy.querySelector('span'), () => section.querySelector('.example > :not([hidden]) code'))
  const tasks = section.querySelector('.checklist')
  function updateTasks() {
    section.querySelector('#tasks code').textContent = Array.from(tasks.querySelectorAll('label'), label =>
      '- [' + (label.querySelector('input').checked ? 'x' : ' ') + '] ' + label.textContent
    ).join('\n')
    reset()
  }
  tasks.addEventListener('change', updateTasks)
  updateTasks()
  for (const command of commands) {
    command.addEventListener('click', () => {
      for (const item of commands) {
        item.setAttribute('aria-pressed', String(item === command))
        document.getElementById(item.getAttribute('aria-controls')).hidden = item !== command
      }
      reset()
    })
  }
  group.hidden = copy.hidden = false
}
const examples = document.querySelector('.examples')
if (examples) mountExamples(examples)

// Animate in the SVG's own coordinates. The top sheet carries its ink and
// halftone together, while the pages beneath respond with increasing delay.
function paperStack(button) {
  const reduced = matchMedia('(prefers-reduced-motion: reduce)')
  const pin = pinball(button, reduced)
  const leaves = [...button.querySelectorAll('.leaves use'), button.querySelector('.cover')]
  const rest = leaves.map(node => node.getAttribute('transform') || '')
  const sheet = button.querySelector('#paper')
  const shape = sheet.getAttribute('d')
  let x = 0, y = 0, dx = 0, dy = 0, hover = 0, target = 0, frame = 0, last = 0
  let waves = []

  function settle() {
    leaves.forEach((node, i) => node.setAttribute('transform', rest[i]))
    sheet.setAttribute('d', shape)
    x = y = dx = dy = hover = target = last = 0
    waves = []
    cancelAnimationFrame(frame)
    frame = 0
  }

  function draw(now) {
    frame = 0
    const dt = last ? Math.min(50, now - last) : 16
    last = now
    const ease = 1 - Math.exp(-dt / 86)
    x += (dx - x) * ease
    y += (dy - y) * ease
    hover += (target - hover) * ease
    waves = waves.filter(w => now - w.at < 1150)
    if (!waves.length && !target && hover < .002) return settle()

    // The curl follows the pointer across the cover, even if it stops.
    const curl = hover * (y * 19 - 8)
    sheet.setAttribute('d', 'M89 273C202 ' + (275 + curl) + ' ' + (213 + x * 24) +
      ' 91 383 36L567 151C409 ' + (196 - curl) + ' ' + (395 + x * 24) + ' 385 238 392Z')
    leaves.forEach((node, i) => {
      const depth = i / (leaves.length - 1)
      let lift = 0, twist = 0
      for (const wave of waves) {
        const age = (now - wave.at - (1 - depth) * 295) / 850
        if (age <= 0 || age >= 1) continue
        const impulse = Math.sin(age * Math.PI * 2.55) * (1 - age) ** 2
        lift += impulse * 48
        twist += impulse * wave.side * 15
      }
      lift = Math.max(-16, Math.min(39, lift))
      twist = Math.max(-14, Math.min(14, twist))
      const fan = depth - .27
      const tx = x * fan * 20 + twist * .8
      const ty = fan * (y * 13 - hover * 15) - lift
      const angle = fan * (x * 5 + hover * 3) + twist
      node.setAttribute('transform', 'translate(' + tx + ' ' + ty + ') rotate(' +
        angle + ' 319 273) ' + rest[i])
    })
    if (waves.length || Math.abs(dx - x) + Math.abs(dy - y) + Math.abs(target - hover) > .001) wake()
    else last = 0
  }

  function wake() {
    if (!frame && !reduced.matches) frame = requestAnimationFrame(draw)
  }
  function point(event) {
    if (reduced.matches || event.pointerType === 'touch' || event.target === pin.ball) return
    const box = button.getBoundingClientRect()
    dx = (event.clientX - box.left) * 2 / box.width - 1
    dy = (event.clientY - box.top) * 2 / box.height - 1
    target = 1
    wake()
  }
  function leave() {
    target = dx = dy = 0
    wake()
  }
  button.addEventListener('pointerenter', point)
  button.addEventListener('pointermove', point)
  button.addEventListener('pointerleave', leave)
  button.addEventListener('pointercancel', leave)
  button.addEventListener('click', event => {
    if (reduced.matches) return
    if (event.target === pin.ball) return
    if (!event.detail) pin.launch()
    const box = button.getBoundingClientRect()
    const side = event.detail && event.clientX < box.left + box.width / 2 ? -1 : 1
    waves = [...waves.slice(-3), {at: performance.now(), side}]
    wake()
  })
  reduced.addEventListener('change', settle)
  document.addEventListener('visibilitychange', () => { if (document.hidden) settle() })
}

// Keep the simulation in nib coordinates so the paper can move independently.
function pinball(button, reduced) {
  const nib = button.querySelector('.nib')
  const ball = nib.querySelector('.ball')
  const thread = nib.querySelector('.thread')
  const outline = nib.querySelector('.drop')
  const home = ball.cy.baseVal.value
  const radius = ball.r.baseVal.value
  let x = 0, y = home, vx = 0, vy = 0
  let grip, frame, last, elapsed
  let wall

  function paint() {
    ball.setAttribute('cx', x)
    ball.setAttribute('cy', y)
    thread.setAttribute('d', 'M0 -102L' + (x - 3) + ' ' + (y + 3) + 'h6Z')
  }

  function reset() {
    cancelAnimationFrame(frame)
    if (grip && ball.hasPointerCapture(grip.id)) ball.releasePointerCapture(grip.id)
    grip = null
    x = 0
    y = home
    paint()
  }

  // Sample once, then reflect off the nearest point of the actual curved edge.
  function bounce() {
    if (!wall) {
      const length = outline.getTotalLength()
      wall = Array.from({length: 180}, (_, i) => outline.getPointAtLength(i * length / 180))
    }
    let closest = radius * radius, nx, ny
    for (let i = 0; i < wall.length; i++) {
      const a = wall[i], b = wall[(i + 1) % wall.length]
      const ex = b.x - a.x, ey = b.y - a.y
      const t = Math.max(0, Math.min(1, ((x - a.x) * ex + (y - a.y) * ey) / (ex * ex + ey * ey)))
      const dx = x - a.x - t * ex, dy = y - a.y - t * ey
      const d = dx * dx + dy * dy
      if (d >= closest) continue
      closest = d
      nx = dx / Math.sqrt(d)
      ny = dy / Math.sqrt(d)
    }
    if (nx === undefined) return
    const overlap = radius - Math.sqrt(closest)
    x += nx * overlap
    y += ny * overlap
    const impulse = 1.92 * Math.min(0, vx * nx + vy * ny)
    vx -= nx * impulse
    vy -= ny * impulse
  }

  function tick(now) {
    let dt = Math.min(.05, (now - last) / 1000)
    last = now
    // Small steps keep even the fastest shot within the droplet.
    while (dt > 0) {
      const step = Math.min(dt, 1 / 180)
      elapsed += step
      const spring = elapsed > .95 ? 155 : 3
      const drag = Math.exp(-(elapsed > .95 ? 12 : .85) * step)
      vx = (vx - x * spring * step) * drag
      vy = (vy + (home - y) * spring * step) * drag
      x += vx * step
      y += vy * step
      bounce()
      dt -= step
    }
    if (elapsed > 2.2) return reset()
    paint()
    frame = requestAnimationFrame(tick)
  }

  function launch() {
    if (grip || reduced.matches) return
    cancelAnimationFrame(frame)
    const pull = Math.hypot(x, y - home)
    const speed = Math.min(950, 340 + pull * 12)
    vx = pull < 4 ? 320 : -x * speed / pull
    vy = pull < 4 ? -600 : (home - y) * speed / pull
    last = performance.now()
    elapsed = 0
    frame = requestAnimationFrame(tick)
  }

  function local(event) {
    return new DOMPoint(event.clientX, event.clientY).matrixTransform(nib.getScreenCTM().inverse())
  }
  ball.addEventListener('pointerdown', event => {
    if (event.button !== 0 || grip || reduced.matches) return
    event.preventDefault()
    cancelAnimationFrame(frame)
    const p = local(event)
    grip = {id: event.pointerId, dx: p.x - x, dy: p.y - y}
    ball.setPointerCapture(grip.id)
  })
  ball.addEventListener('pointermove', event => {
    if (event.pointerId !== grip?.id) return
    const p = local(event)
    const dx = p.x - grip.dx, dy = p.y - grip.dy - home
    const scale = Math.min(1, 50 / Math.hypot(dx, dy))
    x = dx * scale
    y = home + dy * scale
    paint()
  })
  ball.addEventListener('pointerup', event => {
    if (event.pointerId !== grip?.id) return
    grip = null
    launch()
  })
  ball.addEventListener('lostpointercapture', event => {
    if (event.pointerId === grip?.id) reset()
  })
  reduced.addEventListener('change', reset)
  document.addEventListener('visibilitychange', () => { if (document.hidden) reset() })
  return {ball, launch}
}
if (document.querySelector('.art')) paperStack(document.querySelector('.art'))

function mountLaunch(section) {
  const clip = section.querySelector('.launch-sheet > video')
  const sheet = section.querySelector('.launch-sheet')
  const teaser = section.querySelector('.launch-teaser')
  const dismiss = section.querySelector('.launch-dismiss')
  const tab = section.querySelector('.launch-tab')
  const key = 'fullbleed-launch-dismissed'
  const art = section.querySelector('.launch-art')
  const motion = matchMedia('(prefers-reduced-motion: no-preference)')
  const loop = document.createElement('video')
  loop.muted = loop.loop = loop.playsInline = true
  loop.preload = 'none'
  art.append(loop)

  // The two cuts share a timeline. Keep the playhead through rapid switches,
  // even if the previous source hasn't loaded its metadata yet.
  let resumeAt
  clip.addEventListener('loadedmetadata', () => {
    if (resumeAt > 0) clip.currentTime = resumeAt
    resumeAt = null
  })
  function matchFilm() {
    const src = root.dataset.theme === 'light' ? 'assets/launch-film-light.mp4' : 'assets/launch.mp4'
    teaser.href = src
    if (clip.getAttribute('src') === src) return
    const playing = !clip.paused && !clip.ended
    const rate = clip.playbackRate
    const captions = clip.textTracks[0]?.mode
    resumeAt = resumeAt ?? clip.currentTime
    // An unwatched teaser stays lazy. A paused film needs metadata to seek.
    if (resumeAt > 0) clip.preload = 'metadata'
    clip.src = src
    clip.playbackRate = rate
    if (captions) clip.textTracks[0].mode = captions
    if (playing) clip.play().catch(() => {
      if (clip.error) show('teaser')
    })
  }
  matchFilm()
  theme.addEventListener('click', matchFilm)

  function animate() {
    if (teaser.hidden || !motion.matches || document.hidden ||
        !(teaser.matches(':focus-visible') || teaser.matches(':hover'))) {
      loop.pause()
      loop.classList.remove('playing')
      return
    }
    const source = 'assets/launch-' + (root.dataset.theme === 'light' ? 'light' : 'dark') + '.mp4'
    if (loop.getAttribute('src') !== source) {
      loop.classList.remove('playing')
      loop.src = source
    }
    loop.play().catch(() => loop.classList.remove('playing'))
  }
  loop.addEventListener('playing', () => loop.classList.add('playing'))
  for (const type of ['pointerenter','pointerleave','focus','blur']) teaser.addEventListener(type, animate)
  teaser.addEventListener('pointermove', event => {
    const b = teaser.getBoundingClientRect()
    art.style.setProperty('--dx', ((event.clientX - b.left)/b.width - .5)*26 + 'px')
    art.style.setProperty('--dy', ((event.clientY - b.top)/b.height - .5)*7 + 'px')
  })
  motion.addEventListener('change', animate)
  theme.addEventListener('click', animate)
  document.addEventListener('visibilitychange', animate)
  function show(view) {
    section.dataset.view = view
    tab.hidden = view !== 'folded'
    tab.setAttribute('aria-expanded', String(view === 'film'))
    sheet.hidden = view === 'folded'
    clip.hidden = view !== 'film'
    teaser.hidden = view !== 'teaser'
    dismiss.hidden = sheet.hidden
    animate()
  }
  function fold() {
    clip.pause()
    show('folded')
    try { localStorage.setItem(key, '1') } catch {}
    tab.focus({preventScroll:true})
  }
  function play(event) {
    event.preventDefault()
    show('film')
    clip.focus({preventScroll:true})
    clip.play().catch(() => {
      if (clip.error) show('teaser')
    })
  }
  show('launchFolded' in root.dataset ? 'folded' : 'teaser')
  delete root.dataset.launchFolded
  teaser.addEventListener('click', event => {
    if (!clip.error && !event.metaKey && !event.ctrlKey && !event.shiftKey) play(event)
  })
  tab.addEventListener('click', play)
  dismiss.addEventListener('click', fold)
  section.addEventListener('keydown', event => {
    if (event.key === 'Escape' && !sheet.hidden && !document.fullscreenElement) fold()
  })
  let start
  tab.addEventListener('pointerdown', event => {
    if (!event.isPrimary || event.button !== 0) return
    start = event.clientY
    tab.setPointerCapture(event.pointerId)
  })
  tab.addEventListener('pointermove', event => {
    if (tab.hasPointerCapture(event.pointerId))
      tab.style.setProperty('--pull', Math.min(72,Math.max(0,event.clientY-start)) + 'px')
  })
  tab.addEventListener('lostpointercapture', () => tab.style.removeProperty('--pull'))
}
const launchSection = document.querySelector('.launch')
if (launchSection) mountLaunch(launchSection)
