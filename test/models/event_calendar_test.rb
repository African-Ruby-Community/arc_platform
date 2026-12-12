# frozen_string_literal: true

require 'test_helper'

class EventCalendarTest < ActiveSupport::TestCase
  test 'an .ics file for the event, in UTC, with escaped text and short lines' do
    event = events(:published_upcoming)
    event.assign_attributes(title: 'Rails; Hotwire, and more', location_name: 'iHub, Nairobi',
                            description: "Line one\nLine two #{'long ' * 40}")
    ics = EventCalendar.new(event, url: 'https://rubycommunity.africa/events/x').to_ics

    assert ics.start_with?("BEGIN:VCALENDAR\r\n")
    assert ics.end_with?("END:VCALENDAR\r\n")
    assert_includes ics, "DTSTART:#{event.start_datetime.utc.strftime('%Y%m%dT%H%M%SZ')}"
    assert_includes ics, "DTEND:#{event.end_datetime.utc.strftime('%Y%m%dT%H%M%SZ')}"
    assert_includes ics, 'SUMMARY:Rails\; Hotwire\, and more'
    assert_includes ics, 'LOCATION:iHub\, Nairobi'
    assert_includes ics, "UID:event-#{event.id}@rubycommunity.africa"
    assert(ics.split("\r\n").all? { |line| line.bytesize <= 75 }, 'lines are folded at 75 bytes')
    assert_includes ics.gsub("\r\n ", ''), 'DESCRIPTION:Line one\nLine two long'
  end
end
