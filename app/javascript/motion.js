// Small finishing touches: charts draw in, numbers count up, blocks below the fold fade in,
// the header gets a shadow once the page scrolls, home tiles follow the pointer.
// Nothing here is needed to read the page; with reduced motion only the header shadow runs.

const reduced = () => matchMedia("(prefers-reduced-motion: reduce)").matches

function onScroll() {
  const h = document.querySelector(".header")
  if (h) h.classList.toggle("scrolled", window.scrollY > 4)
}
addEventListener("scroll", onScroll, { passive: true })

let io
function watch(el, fn) {
  if (!io) {
    io = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (!e.isIntersecting) continue
        io.unobserve(e.target)
        e.target.__rsShow?.()
      }
    }, { rootMargin: "0px 0px -8% 0px" })
  }
  el.__rsShow = fn
  io.observe(el)
}

function drawCharts(root) {
  root.querySelectorAll("svg.spark, svg.chart").forEach((svg) => {
    if (svg.dataset.drawn) return
    svg.dataset.drawn = "1"
    const lines = svg.querySelectorAll(".line, .series")
    const rest = svg.querySelectorAll(".area, .dot")
    lines.forEach((l) => l.setAttribute("pathLength", "1"))
    rest.forEach((a) => a.classList.add("pending"))
    watch(svg, () => {
      requestAnimationFrame(() => {
        lines.forEach((l) => l.classList.add("drawn"))
        rest.forEach((a) => { a.classList.remove("pending"); a.classList.add("drawn") })
      })
    })
  })
}

// Count a number up from zero, keeping its own formatting (separators, units like 万 / M / 亿).
function countUp(el) {
  const text = el.textContent.trim()
  const m = text.match(/^([^\d-]*)(-?[\d,.]+)(.*)$/)
  if (!m) return
  const raw = m[2]
  const target = parseFloat(raw.replace(/,/g, ""))
  if (!isFinite(target) || target === 0) return
  const decimals = (raw.split(".")[1] || "").length
  const commas = raw.includes(",")
  const fmt = (v) => {
    let s = v.toFixed(decimals)
    if (commas) s = Number(s).toLocaleString("en-US", { minimumFractionDigits: decimals, maximumFractionDigits: decimals })
    return m[1] + s + m[3]
  }
  el.style.minWidth = el.offsetWidth + "px"
  el.textContent = fmt(0)
  const t0 = performance.now(), dur = 1100
  const step = (t) => {
    const p = Math.min(1, (t - t0) / dur)
    const e = 1 - Math.pow(1 - p, 4)
    el.textContent = p < 1 ? fmt(target * e) : text
    if (p < 1) requestAnimationFrame(step)
    else el.style.minWidth = ""
  }
  requestAnimationFrame(step)
}

function countNumbers(root) {
  root.querySelectorAll(".stat-item b, [data-count]").forEach((el) => {
    if (el.dataset.counted) return
    el.dataset.counted = "1"
    watch(el, () => countUp(el))
  })
}

// Blocks that start below the fold fade up as they come in; anything already visible stays put.
const REVEAL = ".card, .board-card, .panel, .quick, .board-summary, .podium-card, .similar-card, .rule-card, .article-card, .faq-item, .login-wall"
function reveal(root) {
  const fold = innerHeight * 0.92
  const seen = new Map()
  root.querySelectorAll(REVEAL).forEach((el) => {
    if (el.closest(".rv") || el.dataset.rv) return
    el.dataset.rv = "1"
    const top = el.getBoundingClientRect().top
    if (top < fold) return
    // Siblings arriving together come in one after another.
    const n = seen.get(el.parentElement) || 0
    seen.set(el.parentElement, n + 1)
    el.style.setProperty("--rv-delay", Math.min(n, 5) * 60 + "ms")
    el.classList.add("rv")
    watch(el, () => el.classList.add("rv-in"))
  })
}

function pointerGlow(root) {
  root.querySelectorAll(".quick").forEach((el) => {
    if (el.dataset.glow) return
    el.dataset.glow = "1"
    el.addEventListener("pointermove", (e) => {
      const r = el.getBoundingClientRect()
      el.style.setProperty("--mx", e.clientX - r.left + "px")
      el.style.setProperty("--my", e.clientY - r.top + "px")
    })
  })
}

function start() {
  onScroll()
  if (reduced() || !("IntersectionObserver" in window)) {
    document.documentElement.classList.remove("motion")
    return
  }
  document.documentElement.classList.add("motion")
  const main = document.querySelector("main") || document.body
  drawCharts(document)
  countNumbers(main)
  reveal(main)
  pointerGlow(main)
}

document.addEventListener("turbo:load", start)
document.addEventListener("turbo:frame-load", (e) => { if (!reduced()) { drawCharts(e.target); reveal(e.target) } })
if (document.readyState !== "loading") start()
