import { Controller } from "@hotwired/stimulus";

const MAX_ERROR_RETRIES = 3

// Renders the Cloudflare Turnstile widget and keeps the form's submit button in
// step with it. The button is only enabled while there's a valid token, and the
// user always gets a message when verification can't happen (script blocked or
// slow, token expired, widget error).
const LOAD_TIMEOUT_MS = 10000
const POLL_INTERVAL_MS = 100

export default class extends Controller {
  static values = {
    sitekey: String,
    size: String,
    theme: String,
    loadFailedMessage: String,
    expiredMessage: String,
    errorMessage: String,
  }
  static targets = ["turnstile", "message"]

  connect() {
    this._widgetId = null
    this._pollHandle = null
    this._timeoutHandle = null

    // Provide sensible defaults if not specified
    this._size = this.hasSizeValue ? this.sizeValue : "flexible"
    this._theme = this.hasThemeValue ? this.themeValue : "light"

    if (!this.hasSitekeyValue || !this.sitekeyValue) {
      console.warn("Turnstile: Missing sitekey. Ensure credentials[:cloudflare_turnstile][:site_key] is set for this environment.")
    }

    this._disableSubmit()

    if (window.turnstile) {
      this._render()
      return
    }

    // The API script is loaded with `defer`; wait for it, but not forever.
    this._pollHandle = setInterval(() => {
      if (window.turnstile) {
        this._stopWaiting()
        this._render()
      }
    }, POLL_INTERVAL_MS)

    this._timeoutHandle = setTimeout(() => {
      this._stopWaiting()
      if (!window.turnstile) this._showMessage(this.loadFailedMessageValue)
    }, LOAD_TIMEOUT_MS)
  }

  disconnect() {
    this._stopWaiting()
    if (this._widgetId !== null && window.turnstile) {
      try { window.turnstile.remove(this._widgetId) } catch (_e) { /* already gone */ }
    }
    this._widgetId = null
  }

  _stopWaiting() {
    if (this._pollHandle) clearInterval(this._pollHandle)
    if (this._timeoutHandle) clearTimeout(this._timeoutHandle)
    this._pollHandle = null
    this._timeoutHandle = null
  }

  _render() {
    if (this._widgetId !== null || !this.hasTurnstileTarget) return

    try {
      this._widgetId = window.turnstile.render(this.turnstileTarget, {
        sitekey: this.sitekeyValue,
        size: this._size,
        theme: this._theme,
        callback: () => {
          this._errorCount = 0
          this._hideMessage()
          this._enableSubmit()
        },
        "expired-callback": () => {
          this._disableSubmit()
          this._showMessage(this.expiredMessageValue)
          this._reset()
        },
        "error-callback": () => {
          this._disableSubmit()
          this._showMessage(this.errorMessageValue)
          // Retry a few times for passing network errors, but don't loop on a
          // permanent one (bad sitekey or domain)
          this._errorCount = (this._errorCount || 0) + 1
          if (this._errorCount <= MAX_ERROR_RETRIES) this._reset()
          return true // handled; don't let Turnstile log it as uncaught
        },
      })
      this.element.setAttribute("data-turnstile-rendered", "true")
    } catch (e) {
      console.error("Turnstile: render failed", e)
      this._showMessage(this.errorMessageValue)
    }
  }

  _reset() {
    if (this._widgetId === null || !window.turnstile) return
    try { window.turnstile.reset(this._widgetId) } catch (_e) { /* widget gone */ }
  }

  _showMessage(text) {
    if (!this.hasMessageTarget || !text) return
    this.messageTarget.textContent = text
    this.messageTarget.classList.remove("hidden")
  }

  _hideMessage() {
    if (!this.hasMessageTarget) return
    this.messageTarget.textContent = ""
    this.messageTarget.classList.add("hidden")
  }

  _enableSubmit() {
    const btn = this.submitButton
    if (btn) btn.removeAttribute("disabled")
  }

  _disableSubmit() {
    const btn = this.submitButton
    if (btn) btn.setAttribute("disabled", "disabled")
  }

  get submitButton() {
    const form = this.element.closest("form")
    if (!form) return null
    return form.querySelector("button[type=submit], input[type=submit]") || form.querySelector("button")
  }
}
