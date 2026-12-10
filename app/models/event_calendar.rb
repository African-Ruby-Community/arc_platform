# frozen_string_literal: true

# An iCalendar (.ics) file for one event, attached to confirmation emails so
# attendees can add it to their calendar (RFC 5545).
class EventCalendar
  def initialize(event, url:)
    @event = event
    @url = url
  end

  def filename
    "#{@event.slug}.ics"
  end

  def to_ics
    lines = [
      'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Africa Ruby Community//Events//EN',
      'CALSCALE:GREGORIAN', 'METHOD:PUBLISH',
      'BEGIN:VEVENT',
      "UID:event-#{@event.id}@rubycommunity.africa",
      "DTSTAMP:#{utc(Time.current)}",
      "DTSTART:#{utc(@event.start_datetime)}",
      "DTEND:#{utc(@event.end_datetime)}",
      "SUMMARY:#{escape(@event.title)}",
      ("LOCATION:#{escape(@event.location_name)}" if @event.location_name.present?),
      "URL:#{@url}",
      "DESCRIPTION:#{escape("#{@event.description.to_s.truncate(500)}\n\n#{@url}")}",
      'END:VEVENT', 'END:VCALENDAR'
    ]
    lines.compact.map { |line| fold(line) }.join("\r\n") << "\r\n"
  end

  private

  def utc(time)
    time.utc.strftime('%Y%m%dT%H%M%SZ')
  end

  # Text values: backslash, semicolon, comma and newlines are escaped
  def escape(text)
    text.to_s.gsub('\\', '\\\\\\').gsub(';', '\;').gsub(',', '\\,').gsub(/\r?\n/, '\\n')
  end

  # Lines longer than 75 bytes continue on the next line after a space
  def fold(line)
    chunks = []
    current = +''
    line.each_char do |char|
      if (current + char).bytesize > (chunks.empty? ? 75 : 74)
        chunks << current
        current = +''
      end
      current << char
    end
    chunks << current
    chunks.join("\r\n ")
  end
end
