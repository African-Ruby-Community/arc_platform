# frozen_string_literal: true

require 'application_system_test_case'

# These ran as inline scripts before the content security policy
class EventPageScriptsTest < ApplicationSystemTestCase
  test 'the event page shows the map, with the title as text' do
    event = events(:published_upcoming)
    event.update!(title: '<b>Ruby</b> Meetup')
    visit event_url(event)

    assert_selector '#event-map .leaflet-popup-content strong', text: '<b>Ruby</b> Meetup', visible: :all
  end

  test 'organizers add and remove speakers on the event form' do
    event = events(:published_upcoming)
    event.speakers.destroy_all
    event.speakers.create!(name: 'Kept Speaker', bio: 'Bio')
    sign_in users(:chapter_admin)
    visit edit_event_url(event)

    find('#add-speaker').click
    within(all('.speaker-form').last) do
      assert_equal '', find("input[name$='[name]']").value
      find("input[name$='[name]']").set('New Speaker')
      find("textarea[name$='[bio]']").set('New bio')
    end
    find('input[type=submit]').click
    assert_current_path event_path(event)
    assert_equal ['Kept Speaker', 'New Speaker'], event.speakers.reload.map(&:name).sort

    visit edit_event_url(event)
    find('.speaker-form', match: :first).find('.remove-speaker').click
    find('input[type=submit]').click
    assert_current_path event_path(event)
    assert_equal 1, event.speakers.reload.count
  end
end
