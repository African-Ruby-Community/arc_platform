# frozen_string_literal: true

require 'application_system_test_case'

class EventMaterialsTest < ApplicationSystemTestCase
  test 'an organizer shares materials and an attendee finds them' do
    event = events(:published_upcoming)
    event.update!(registration_enabled: true)
    event.registrations.create!(name: 'Member', email: users(:member).email, user: users(:member), consent: true,
                                status: 'registered', confirmed_at: Time.current)

    sign_in users(:chapter_admin)
    visit event_url(event)
    click_on 'Event materials'
    fill_in 'Title', with: 'Setup instructions'
    fill_in 'Notes (optional)', with: 'Install Ruby 3.4'
    click_on 'Add'
    assert_selector '#materials', text: 'Install Ruby 3.4'
    accept_confirm { click_on 'Email the attendees' }
    assert_selector '#announced'

    sign_in users(:member)
    visit my_registrations_url
    click_on 'Event materials'
    assert_selector '#materials', text: 'Setup instructions'
  end
end
