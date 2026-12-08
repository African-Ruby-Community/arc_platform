import { Controller } from "@hotwired/stimulus"

// Shows an event time in the visitor's own time zone, next to the event's local
// time, when the two differ (e.g. a Nairobi event seen from Sydney). The page
// stays correct without JavaScript: it already shows the event's zone.
export default class extends Controller {
  static values = { at: String, end: String, zone: String, label: String }

  connect() {
    const viewerZone = Intl.DateTimeFormat().resolvedOptions().timeZone
    const start = new Date(this.atValue)
    if (!viewerZone || isNaN(start)) return
    if (this.#offset(start, viewerZone) === this.#offset(start, this.zoneValue)) return

    const locale = document.documentElement.lang || undefined
    const format = new Intl.DateTimeFormat(locale, {
      weekday: "short", month: "short", day: "numeric",
      hour: "numeric", minute: "2-digit", timeZoneName: "short", timeZone: viewerZone
    })
    const end = this.endValue ? new Date(this.endValue) : null
    const text = end && !isNaN(end) && format.formatRange ? format.formatRange(start, end) : format.format(start)

    this.element.textContent = this.labelValue.replace("%{time}", text)
    this.element.hidden = false
  }

  // "GMT+03:00": compares offsets at that moment, so zones with the same
  // offset (Nairobi and Kampala) don't show a redundant line
  #offset(date, timeZone) {
    try {
      return new Intl.DateTimeFormat("en-US", { timeZone, timeZoneName: "longOffset" })
        .formatToParts(date).find(part => part.type === "timeZoneName")?.value
    } catch (_error) {
      return null
    }
  }
}
