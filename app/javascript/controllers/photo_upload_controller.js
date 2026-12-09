import { Controller } from "@hotwired/stimulus"

// Speaker photo form: checks type and size before anything is uploaded (so
// nobody waits for an upload that will be refused), then shows the progress of
// the direct upload to storage.
export default class extends Controller {
  static targets = ["input", "submit", "error", "progress", "bar"]
  static values = { types: Array, maxBytes: Number, typeError: String, sizeError: String, uploadError: String }

  connect() {
    this.element.addEventListener("direct-upload:progress", this.progress)
    this.element.addEventListener("direct-upload:error", this.failed)
    this.element.addEventListener("direct-uploads:start", this.started)
  }

  disconnect() {
    this.element.removeEventListener("direct-upload:progress", this.progress)
    this.element.removeEventListener("direct-upload:error", this.failed)
    this.element.removeEventListener("direct-uploads:start", this.started)
  }

  check() {
    const file = this.inputTarget.files[0]
    let message = ""
    if (file && !this.typesValue.includes(file.type)) message = this.typeErrorValue
    else if (file && file.size > this.maxBytesValue) message = this.sizeErrorValue

    this.showError(message)
    this.submitTarget.disabled = !file || message !== ""
  }

  started = () => {
    this.progressTarget.hidden = false
  }

  progress = (event) => {
    this.barTarget.value = Math.round(event.detail.progress)
  }

  failed = (event) => {
    event.preventDefault() // no browser alert
    this.progressTarget.hidden = true
    this.showError(this.uploadErrorValue)
  }

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = message === ""
  }
}
