# frozen_string_literal: true

require 'test_helper'

class PrivacyNoticeTest < ActionDispatch::IntegrationTest
  test 'the privacy notice is public and covers what the platform does' do
    get landing_privacy_url

    assert_response :success
    assert_select 'h1', 'Privacy notice'
    assert_select '#privacy-updated', /Last updated/
    %w[who-we-are what-we-collect why who-sees-it services events how-long your-rights children security changes contact].each do |section|
      assert_select "section##{section}"
    end
    assert_select 'a[href=?]', landing_code_of_conduct_path
    assert_select 'a[href=?]', 'mailto:organisers@rubycommunity.africa'
    assert_select '#privacy-language-note', count: 0
  end

  test 'in French or Swahili it says the notice is in English' do
    get landing_privacy_url(locale: 'fr')
    assert_select 'h1', 'Avis de confidentialité'
    assert_select '#privacy-language-note', /anglais/
  end

  test 'it is linked from the footer, the sitemap, sign-up and event registration' do
    get root_url
    assert_select '#footer-privacy[href=?]', landing_privacy_path

    get sitemap_url(format: :xml)
    assert_includes response.body, landing_privacy_url

    get new_user_registration_url
    assert_select '#signup-privacy a[href=?]', landing_privacy_path
    assert_select '#signup-privacy a[href=?]', landing_code_of_conduct_path

    event = events(:published_upcoming)
    event.update!(registration_enabled: true)
    get event_register_url(event)
    assert_select '#registration-privacy-link[href=?]', landing_privacy_path
  end
end
