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

  # --- Date ranges ---

  def text(html) = Nokogiri::HTML.fragment(html).text

  def ends_on(*) = @event.end_datetime = Time.utc(*)

  test 'event_date_range is the single date for a one-day event' do
    assert_equal 'March 01, 2027', text(event_date_range(@event))
    assert_equal 'Monday, March 1, 2027', text(event_date_range(@event, :long))
    assert_equal '1', event_badge_day(@event)
    assert_equal 'Mar', event_badge_month(@event)
  end

  test 'event_date_range covers every day of a multi-day event' do
    ends_on(2027, 3, 2, 15)
    assert_equal 'March 1 – 2, 2027', text(event_date_range(@event))
    assert_equal 'Monday, March 1 – Tuesday, March 2, 2027', text(event_date_range(@event, :long))
    assert_equal '1–2', event_badge_day(@event)
    assert_equal 'Mar', event_badge_month(@event)
    assert_select_in event_date_range(@event), 'time[datetime=?]', '2027-03-02T17:00:00+02:00'
  end

  test 'event_date_range across months and years' do
    ends_on(2027, 4, 1, 15)
    assert_equal 'March 1 – April 1, 2027', text(event_date_range(@event))
    assert_equal '1–1', event_badge_day(@event), 'two days, even with the same day number'
    assert_equal 'Mar–Apr', event_badge_month(@event)

    @event.start_datetime = Time.utc(2026, 12, 30, 8)
    ends_on(2027, 1, 2, 15)
    assert_equal 'December 30, 2026 – January 02, 2027', text(event_date_range(@event))
  end

  test 'event_date_range uses the event zone to decide the days' do
    # 23:30 UTC on March 1 is already March 2 in Johannesburg: one day, not two
    @event.start_datetime = Time.utc(2027, 3, 1, 23, 30)
    ends_on(2027, 3, 2, 10)
    assert_equal 'March 02, 2027', text(event_date_range(@event))
  end

  def assert_select_in(html, *selector)
    assert_not_empty Nokogiri::HTML.fragment(html).css(selector.first.sub('?', %("#{selector.last}"))), selector.inspect
  end
end
