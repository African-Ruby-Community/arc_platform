import { Controller } from "@hotwired/stimulus"

// Copy-link button, plus the phone's share sheet where the browser supports it
export default class extends Controller {
  static values = { url: String, text: String }
  static targets = ["label", "native"]

  connect() {
    if (navigator.share && this.hasNativeTarget) this.nativeTarget.classList.remove("hidden")
  }

  async copy() {
    try {
      await navigator.clipboard.writeText(this.urlValue)
      this.flash(this.data.get("copied") || "Copied!")
    } catch (_error) {
      window.prompt("Copy this link:", this.urlValue)
    }
  }

  select(event) {
    event.target.select()
  }

  async native() {
    try {
      await navigator.share({ title: this.textValue, text: this.textValue, url: this.urlValue })
    } catch (_error) {
      // Dismissed by the user: nothing to do
    }
  }

  flash(message) {
    if (!this.hasLabelTarget) return
    const original = this.labelTarget.textContent
    this.labelTarget.textContent = message
    setTimeout(() => { this.labelTarget.textContent = original }, 2000)
  }
}
