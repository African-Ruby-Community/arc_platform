# frozen_string_literal: true

require 'application_system_test_case'

# A member makes their profile public, then another member can open it.
class MembersTest < ApplicationSystemTestCase
  test 'making a profile public lets other members see it' do
    owner = users(:chapter_admin) # private
    viewer = users(:member)

    sign_in owner
    visit edit_user_registration_path
    fill_in 'user[bio]', with: 'Organizer in Kigali.'
    check 'user[profile_public]'
    click_on 'Update Account'

    visit member_path(owner.profile_slug)
    assert_selector 'h1', text: owner.name
    assert_no_selector '#private-profile-notice'

    sign_in viewer
    visit member_path(owner.profile_slug)
    assert_selector 'h1', text: owner.name
    assert_text 'Organizer in Kigali.'
  end
end
