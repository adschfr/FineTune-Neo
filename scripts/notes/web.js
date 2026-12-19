const main = document.querySelector('main')
const topics = main.querySelectorAll('section[id]')
if (topics.length) {
    const nav = document.createElement('nav')
    nav.setAttribute('aria-label', 'In this release')
    const links = document.createElement('div')
    for (const section of topics) {
        const link = document.createElement('a')
        link.href = '#' + section.id
        link.className = section.id
        link.textContent = section.querySelector('.tag')?.textContent || section.id
        links.append(link)
    }
    nav.append(links)
    main.prepend(nav)
}

const slider = main.querySelector('.scale input')
if (slider) {
    function drawTimers() {
        main.querySelector('output').value = slider.value
        const before = main.querySelector('.timers b')
        before.replaceChildren()
        for (let i = 0; i < slider.valueAsNumber; i++) before.append(document.createElement('i'))
        before.setAttribute('aria-label', slider.value + ' timers')
        main.querySelector('.timers b:last-child').setAttribute('aria-label', '1 timer')
    }
    slider.addEventListener('input', drawTimers)
    drawTimers()
}

const group = main.querySelector('.group')
if (group) {
    const play = document.createElement('button')
    play.id = 'play'
    const steps = []
    function reset() {
        steps.forEach(clearTimeout)
        steps.length = 0
        group.classList.remove('start', 'end')
        play.textContent = '▶ Play demo'
    }
    play.addEventListener('click', () => {
        if (steps.length) return reset()
        play.textContent = 'Reset demo'
        group.classList.add('start')
        steps.push(setTimeout(() => group.classList.remove('start'), 650))
        steps.push(setTimeout(() => group.classList.add('end'), 2150))
        steps.push(setTimeout(reset, 3400))
    })
    group.addEventListener('change', reset)
    group.append(play)
    reset()
}
