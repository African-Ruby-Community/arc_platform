# frozen_string_literal: true

require 'application_system_test_case'

class EventMessagesTest < ApplicationSystemTestCase
  test 'an organization admin messages the attendees' do
    event = events(:published_upcoming)
    event.update!(registration_enabled: true)
    event.registrations.create!(name: 'Amina', email: 'amina@example.com', consent: true, status: 'registered', confirmed_at: Time.current)

    sign_in users(:organization_admin)
    visit event_attendees_url(event)
    click_on 'Message attendees'
    fill_in 'Subject', with: 'New venue'
    fill_in 'Message', with: 'We moved to the second floor.'
    accept_confirm { click_on 'Send to 1 attendee' }

    assert_selector '#messages', text: 'We moved to the second floor.'
  end
end
