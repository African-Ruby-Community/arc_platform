import { Controller } from "@hotwired/stimulus"

// Speakers on the event form: adds an empty set of fields, or hides one and
// marks it for deletion
export default class extends Controller {
  static targets = ["list", "speaker"]

  add() {
    const fields = this.speakerTargets[0].cloneNode(true)
    const index = Date.now()
    fields.style.display = ""
    fields.querySelectorAll("[name]").forEach((field) => {
      field.name = field.name.replace(/\[speakers_attributes\]\[\d+\]/, `[speakers_attributes][${index}]`)
      if (field.name.endsWith("[id]")) field.remove() // a new speaker, not a copy of a saved one
      else field.value = field.name.endsWith("[_destroy]") ? "false" : ""
    })
    fields.querySelectorAll("[id]").forEach((field) => { field.id = field.id.replace(/_\d+_/, `_${index}_`) })
    fields.querySelectorAll("label[for]").forEach((label) => { label.htmlFor = label.htmlFor.replace(/_\d+_/, `_${index}_`) })
    fields.querySelectorAll("img").forEach((image) => image.remove())
    this.listTarget.append(fields)
  }

  remove(event) {
    const fields = event.target.closest("[data-speaker-fields-target='speaker']")
    fields.querySelector("[name$='[_destroy]']").value = "1"
    fields.style.display = "none"
  }
}
