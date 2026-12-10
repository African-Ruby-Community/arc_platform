# frozen_string_literal: true

require 'application_system_test_case'

class ChapterTeamTest < ApplicationSystemTestCase
  test 'a chapter admin marks a member as organizer and they appear on the chapter page' do
    chapter = chapters(:one)
    member = users(:member)
    sign_in users(:chapter_admin)

    visit chapter_url(chapter)
    within('#chapter-organizers') { assert_no_text member.name }
    click_on 'Manage team'

    within("##{dom_id(users_chapters(:one))}") { click_on 'Mark as organizer' }

    assert_text "#{member.name} is now listed as an organizer of #{chapter.name}."
    within("##{dom_id(users_chapters(:one))}") { assert_selector '[data-role=organizer]' }

    visit chapter_url(chapter)
    within('#chapter-organizers') { assert_text member.name }
  end
end
