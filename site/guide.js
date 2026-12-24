const links = document.querySelectorAll('.guide aside a')
const sections = Array.from(links, link => document.querySelector(link.hash))
function trackSection() {
  const atEnd = window.innerHeight + scrollY >= document.documentElement.scrollHeight - 2
  const section = atEnd ? sections.at(-1) : sections.findLast(item => item.getBoundingClientRect().top <= 86) || sections[0]
  for (const link of links) {
    if (link.hash === '#' + section.id) link.setAttribute('aria-current', 'location')
    else link.removeAttribute('aria-current')
  }
}
window.addEventListener('scroll', trackSection, {passive: true})
window.addEventListener('resize', trackSection)
trackSection()

for (const code of document.querySelectorAll('pre > code')) {
  const button = document.createElement('button')
  button.type = 'button'
  button.textContent = 'Copy'
  button.setAttribute('aria-live', 'polite')
  let timer
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(code.textContent)
      button.textContent = 'Copied'
    } catch {
      const range = document.createRange()
      range.selectNodeContents(code)
      const selection = window.getSelection()
      selection.removeAllRanges()
      selection.addRange(range)
      button.textContent = '⌘C'
    }
    clearTimeout(timer)
    timer = setTimeout(() => { button.textContent = 'Copy' }, 1800)
  })
  code.after(button)
}
