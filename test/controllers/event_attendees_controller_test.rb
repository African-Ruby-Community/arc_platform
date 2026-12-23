# frozen_string_literal: true

require 'test_helper'
require 'csv'

class EventAttendeesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:published_upcoming) # chapter one
    @event.update!(registration_enabled: true)
    @guest = @event.registrations.create!(name: '=HYPERLINK("http://evil")', email: 'guest@example.com', consent: true,
                                          future_events_opt_in: true, status: 'registered', confirmed_at: Time.current)
    @member = @event.registrations.create!(name: users(:member).name, email: users(:member).email, consent: true,
                                           user: users(:member), future_events_opt_in: true, status: 'registered',
                                           confirmed_at: Time.current)
    @member.cancel!
    @unconfirmed = @event.registrations.create!(name: 'Not Confirmed', email: 'unconfirmed@example.com', consent: true)
    @not_me = @event.registrations.create!(name: 'Typed By Someone', email: 'not-me@example.com', consent: true)
    @not_me.cancel! # "This wasn't me": never confirmed
  end

  test 'only the people who can edit the event see who registered' do
    get event_attendees_url(@event)
    assert_redirected_to new_user_session_url

    sign_in users(:member)
    get event_attendees_url(@event)
    assert_redirected_to root_url

    sign_in users(:chapter_admin) # admin of chapter one
    get event_attendees_url(@event)
    assert_response :success
    assert_select "#attendees ##{dom_id(@guest)}", text: /guest@example.com/
    assert_select "#attendees ##{dom_id(@member)}", text: /Cancelled/
    assert_select '#attendee-counts', text: /1 registered, 1 cancelled/
    assert_select '#pending-count', text: '1 waiting for email confirmation'
    assert_select "##{dom_id(@unconfirmed)}", count: 0, message: 'unconfirmed addresses may not be theirs: not listed'
    assert_select "##{dom_id(@not_me)}", count: 0, message: '"This wasn\'t me" registrations are not listed either'
  end

  test 'organization admins download the list as CSV, safe to open in a spreadsheet' do
    sign_in users(:organization_admin)
    get event_attendees_url(@event, format: :csv)

    assert_response :success
    assert_equal 'text/csv', response.media_type
    assert_match "#{@event.slug}-attendees-", response.headers['Content-Disposition']
    rows = CSV.parse(response.body, headers: true)
    assert_equal EventAttendeesController::CSV_COLUMNS, rows.headers
    guest = rows.find { |row| row['email'] == 'guest@example.com' }
    assert_equal %('=HYPERLINK("http://evil")), guest['name'], 'formulas are neutralized'
    assert_equal 'true', guest['future_events_opt_in']
    member = rows.find { |row| row['email'] == users(:member).email }
    assert_equal %w[cancelled false true], member.values_at('status', 'future_events_opt_in', 'member'),
                 'cancelling stops the news'
    assert_nil rows.find { |row| row['email'] == 'unconfirmed@example.com' }, 'nor exported'
    assert_nil(rows.find { |row| row['email'] == 'not-me@example.com' }, '"This wasn\'t me" ones neither')
  end

  test 'guests whose details were deleted are counted, but not listed or exported' do
    @event.update_columns(start_datetime: 6.weeks.ago, end_datetime: 5.weeks.ago) # rubocop:disable Rails/SkipsModelValidations -- a past event
    @guest.clean_up!
    sign_in users(:chapter_admin)

    get event_attendees_url(@event)
    assert_select '#attendee-counts', text: /1 registered, 1 cancelled/
    assert_select '#anonymized-count', text: /1 guest .* 4 weeks after the event/
    assert_select "##{dom_id(@guest)}", count: 0

    get event_attendees_url(@event, format: :csv)
    assert_equal [@member.email], CSV.parse(response.body, headers: true).pluck('email')
  end

  test 'the list shows dates in French and Swahili' do
    sign_in users(:chapter_admin)
    %i[fr sw].each do |locale|
      get event_attendees_url(@event, locale:)
      assert_select "##{dom_id(@guest)}"
      assert_no_match(/translation.missing/i, css_select('main').to_html)
    end
  end

  test 'the event page shows the registration card and, to organizers, the list link' do
    get event_url(@event)
    assert_select '#event-registration #register-button[href=?]', event_register_path(@event)
    assert_select '#event-attendees-link', count: 0

    sign_in users(:chapter_admin)
    get event_url(@event)
    assert_select '#event-attendees-link[href=?]', event_attendees_path(@event), text: 'Registrations (1)'
    sign_in users(:member) # their registration was cancelled: they can register again
    get event_url(@event)
    assert_select '#already-registered', count: 0
    @member.update!(status: 'registered', cancelled_at: nil)
    get event_url(@event)
    assert_select '#event-registration #already-registered'
    assert_select '#register-button', count: 0
  end

  test 'organizers turn registration on from the event form' do
    @event.update!(registration_enabled: false)
    sign_in users(:chapter_admin)

    get edit_event_url(@event)
    assert_select '#registration-settings input[name=?]', 'event[registration_enabled]'

    patch event_url(@event), params: { event: {
      registration_enabled: '1', registration_capacity: '30', registration_intro: 'Bring a laptop',
      registration_closes_at: (@event.start_datetime - 1.day).in_time_zone(@event.time_zone).strftime('%Y-%m-%dT%H:%M')
    } }

    @event.reload
    assert @event.registration_enabled?
    assert_equal 30, @event.registration_capacity
    assert_equal 'Bring a laptop', @event.registration_intro
    assert_in_delta @event.start_datetime - 1.day, @event.registration_closes_at, 60
  end
end
