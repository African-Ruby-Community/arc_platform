# frozen_string_literal: true

require 'application_system_test_case'

class EventStatusSystemTest < ApplicationSystemTestCase
  test 'a chapter admin finds their draft and publishes it from the event page' do
    draft = events(:draft_event).tap { |event| event.update!(chapter: chapters(:one)) }
    sign_in users(:chapter_admin)

    visit events_url
    within('#your-drafts') { click_on draft.title }

    within('#event-manage-bar') do
      assert_selector '#event-status[data-status=draft]'
      accept_confirm { click_on 'Publish' }
    end

    assert_text 'The event is published.'
    assert_selector '#event-status[data-status=published]'
    assert_equal 'published', draft.reload.status
  end
end
