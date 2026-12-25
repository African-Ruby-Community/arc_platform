import { Controller } from "@hotwired/stimulus"

// Map of the venue, with Leaflet (loaded in the layout)
export default class extends Controller {
  static values = { latitude: Number, longitude: Number, title: String, place: String }

  connect() {
    if (!window.L) return // Leaflet didn't load: the address and directions link are still there

    const position = [this.latitudeValue, this.longitudeValue]
    this.map = window.L.map(this.element).setView(position, 15)
    window.L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", {
      attribution: "© OpenStreetMap contributors",
      maxZoom: 19
    }).addTo(this.map)
    window.L.marker(position).addTo(this.map).bindPopup(this.popup()).openPopup()
  }

  disconnect() {
    this.map?.remove()
    this.map = null
  }

  // Built as text, never as HTML: organizers type the title and the place
  popup() {
    const popup = document.createElement("div")
    const title = document.createElement("strong")
    title.textContent = this.titleValue
    popup.append(title, document.createElement("br"), this.placeValue)
    return popup
  }
}
