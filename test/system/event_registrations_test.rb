# frozen_string_literal: true

require 'application_system_test_case'

class EventRegistrationsTest < ApplicationSystemTestCase
  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true, registration_capacity: 20)
  end

  test 'a member registers from the event page and cancels from the email link' do
    member = users(:member)
    sign_in member

    visit event_url(@event)
    within('#event-registration') do
      assert_text '20 spots left'
      click_on 'Register'
    end

    check 'event_registration[consent]'
    click_on 'Register'
    assert_current_path event_path(@event) # back on the event page (it fades in after a form redirect)
    visit event_url(@event)
    assert_selector '#event-registration #already-registered', text: "You're registered."

    registration = @event.registrations.sole
    assert_equal member, registration.user
    visit attendee_registration_url(registration.generate_token_for(:manage))
    accept_confirm { click_on 'Cancel my registration' }
    assert_text 'Your registration is cancelled.'
    assert registration.reload.cancelled?
  end

  test 'an organizer opens the list of registrations from the event page' do
    registration = @event.registrations.create!(name: 'Amina Wanjiru', email: 'amina@example.com', consent: true,
                                                status: 'registered', confirmed_at: Time.current)
    sign_in users(:chapter_admin)

    visit event_url(@event)
    click_on 'Registrations (1)'

    assert_selector '#attendee-counts', text: '1 registered, 0 cancelled'
    within("##{dom_id(registration)}") { assert_text 'amina@example.com' }
    assert_link 'Download CSV'
  end

  test 'a guest confirms their registration from the email link' do
    registration, = EventRegistration.register(@event, { name: 'Amina Wanjiru', email: 'amina@example.com', consent: true })

    visit attendee_registration_url(registration.generate_token_for(:manage))
    assert_selector '#registration-pending'
    click_on 'Confirm my registration'

    assert_text "You're registered. We've emailed you the details"
    assert registration.reload.registered?
    visit event_url(@event)
    within('#event-registration') { assert_text '19 spots left' }
  end
end
