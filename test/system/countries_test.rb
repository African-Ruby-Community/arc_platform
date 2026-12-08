# frozen_string_literal: true

require 'application_system_test_case'

# Countries are managed in /admin; the public pages need a signed-in user.
class CountriesTest < ApplicationSystemTestCase
  setup do
    @country = countries(:one)
    sign_in users(:member)
  end

  test 'visiting the index' do
    visit countries_url

    assert_selector 'h1', text: 'Countries'
    assert_text @country.name
  end

  test 'guests are sent to sign in' do
    sign_out :user
    visit countries_url

    assert_current_path new_user_session_path
  end
end
