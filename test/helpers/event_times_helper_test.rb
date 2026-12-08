# frozen_string_literal: true

require 'test_helper'

class EventTimesHelperTest < ActionView::TestCase
  setup do
    @event = Event.new(timezone: 'Africa/Johannesburg',
                       start_datetime: Time.utc(2027, 3, 1, 7, 30), end_datetime: Time.utc(2027, 3, 1, 9),
                       cfp_closes_at: Time.utc(2027, 1, 31, 21, 59))
  end

  test 'event_time renders a <time> tag in the event zone' do
    assert_dom_equal '<time datetime="2027-03-01T09:30:00+02:00">09:30 AM SAST</time>',
                     event_time(@event, :start_datetime, :time_zone)
  end

  test 'event_time_range shows start and end with the zone once' do
    assert_equal '09:30 AM – 11:00 AM SAST', Nokogiri::HTML.fragment(event_time_range(@event)).text
  end

  test 'event_time_range includes dates for multi-day events' do
    @event.end_datetime = Time.utc(2027, 3, 2, 15)
    assert_equal 'Mar 1, 09:30 AM – Mar 2, 05:00 PM SAST', Nokogiri::HTML.fragment(event_time_range(@event)).text
  end

  test 'cfp_deadline is plain text in the event zone, so it works in sentences and emails' do
    assert_equal '2027-01-31 23:59 SAST', cfp_deadline(@event)
  end

  test 'blank times render nothing' do
    @event.cfp_opens_at = nil
    assert_equal '', event_time(@event, :cfp_opens_at)
    assert_equal '', viewer_time_hint(@event, :cfp_opens_at)
    assert_nil cfp_deadline(@event, :cfp_opens_at)
  end
end
