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
