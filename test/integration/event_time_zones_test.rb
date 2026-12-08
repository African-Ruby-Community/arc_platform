# frozen_string_literal: true

require 'test_helper'

class EventTimeZonesTest < ActionDispatch::IntegrationTest
  def event_params(**attrs)
    { title: 'Nairobi Ruby Night', description: 'Talks', status: 'published', event_type: 'meetup',
      chapter_id: chapters(:one).id, start_datetime: '2027-05-21T18:00', end_datetime: '2027-05-21T21:00' }.merge(attrs)
  end

  test 'new events default to Nairobi time and form times are read in it' do
    sign_in users(:organization_admin)
    post events_path, params: { event: event_params }

    event = Event.find_by!(title: 'Nairobi Ruby Night')
    assert_equal 'Africa/Nairobi', event.timezone
    assert_equal Time.utc(2027, 5, 21, 15), event.start_datetime.utc # 18:00 EAT
    assert_equal '18:00 EAT', event.start_datetime.in_time_zone(event.time_zone).strftime('%H:%M %Z')
  end

  test 'organizers can pick another African time zone' do
    sign_in users(:organization_admin)
    post events_path, params: { event: event_params(timezone: 'Africa/Lagos') }

    event = Event.find_by!(title: 'Nairobi Ruby Night')
    assert_equal Time.utc(2027, 5, 21, 17), event.start_datetime.utc # 18:00 WAT
    assert_equal 'WAT', event.start_datetime.in_time_zone(event.time_zone).strftime('%Z')
  end

  test 'editing keeps the wall-clock time in the event zone' do
    sign_in users(:organization_admin)
    post events_path, params: { event: event_params }
    event = Event.find_by!(title: 'Nairobi Ruby Night')

    get edit_event_path(event)
    assert_select 'input[name="event[start_datetime]"][value^="2027-05-21T18:00"]'
    assert_select 'select[name="event[timezone]"] option[selected][value="Africa/Nairobi"]'

    patch event_path(event), params: { event: { title: 'Renamed', start_datetime: '2027-05-21T19:00' } }
    assert_equal '19:00', event.reload.start_datetime.in_time_zone(event.time_zone).strftime('%H:%M')
  end

  test 'pages show local time, not UTC' do
    event = open_cfp_event(start_datetime: Time.utc(2027, 5, 21, 15), end_datetime: Time.utc(2027, 5, 21, 18))

    get event_path(event)
    assert_match '+03:00', css_select('script[type="application/ld+json"]').first.text
    assert_no_match(/\bUTC\b/, css_select('main').text)

    get cfp_path(event)
    assert_match 'EAT', response.body
  end

  test 'a Lagos event shows Lagos time and gives the browser what it needs for the visitor time' do
    event = open_cfp_event(timezone: 'Africa/Lagos', start_datetime: Time.utc(2027, 5, 21, 17),
                           end_datetime: Time.utc(2027, 5, 21, 19))

    get event_path(event)
    assert_select 'header time[datetime=?]', '2027-05-21T18:00:00+01:00', text: '06:00 PM'
    assert_select 'header time[datetime=?]', '2027-05-21T20:00:00+01:00', text: '08:00 PM WAT'
    assert_select '[data-controller=local-time][hidden]' \
                  '[data-local-time-at-value="2027-05-21T18:00:00+01:00"]' \
                  '[data-local-time-end-value="2027-05-21T20:00:00+01:00"]' \
                  '[data-local-time-zone-value="Africa/Lagos"]'
  end

  test 'the CFP deadline offers the visitor time too' do
    event = open_cfp_event
    get cfp_path(event)
    assert_select '[data-controller=local-time][data-local-time-zone-value="Africa/Nairobi"]' \
                  '[data-local-time-at-value=?]', event.cfp_closes_at.in_time_zone('Africa/Nairobi').iso8601
  end

  test 'the app default time zone is Nairobi' do
    assert_equal 'Africa/Nairobi', Time.zone.tzinfo.identifier
  end

  test 'unknown time zones are rejected' do
    event = open_cfp_event
    event.timezone = 'UTC+3'
    assert_not event.valid?
    assert event.errors.key?(:timezone)
  end
end
