// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import "motion"

// Show / hide a password box (the eye button next to it).
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-pw-toggle]")
  if (!b) return
  const input = b.parentElement.querySelector("input")
  const show = input.type === "password"
  input.type = show ? "text" : "password"
  b.setAttribute("aria-pressed", String(show))
  input.focus()
})

// Site suggestions for search boxes. The list sits in <datalist data-sites="a.com b.com ...">
// and only the few domains that match what was typed are offered, so an empty box shows no
// dropdown (a full list of hundreds of domains opened on every click).
document.addEventListener("input", (e) => {
  const input = e.target
  if (!(input instanceof HTMLInputElement) || !input.list?.dataset.sites) return
  const list = input.list
  const q = input.value.trim().toLowerCase().replace(/^https?:\/\//, "").replace(/^www\./, "")
  let matches = []
  if (q) {
    const all = list.dataset.sites.split(" ")
    matches = all.filter((d) => d.startsWith(q))
    if (matches.length < 8) matches = matches.concat(all.filter((d) => !d.startsWith(q) && d.includes(q)))
    matches = matches.filter((d) => d !== q).slice(0, 8)
  }
  list.replaceChildren(...matches.map((d) => Object.assign(document.createElement("option"), { value: d })))
})

// A page waiting for a result (<span data-refresh="6">) reloads itself every few seconds,
// unless someone is typing or has a list open.
let refreshTimer
document.addEventListener("turbo:load", () => {
  clearTimeout(refreshTimer)
  const wait = document.querySelector("[data-refresh]")
  if (!wait) return
  const again = () => {
    const busy = document.hidden || document.activeElement?.matches("input, textarea") || document.querySelector("details[open]")
    if (busy) refreshTimer = setTimeout(again, 3000)
    else window.Turbo.visit(location.href, { action: "replace" })
  }
  refreshTimer = setTimeout(again, Number(wait.dataset.refresh) * 1000)
})
document.addEventListener("turbo:before-visit", () => clearTimeout(refreshTimer))
