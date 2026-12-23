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
  end

  test 'the whole notice is translated into French and Swahili' do
    { fr: ['Avis de confidentialité', 'Qui sommes-nous', 'Code de conduite'],
      sw: ['Taarifa ya faragha', 'Sisi ni nani', 'Kanuni za Maadili'] }.each do |locale, (title, first_section, code_of_conduct)|
      get landing_privacy_url(locale:)

      assert_select 'h1', title
      assert_select 'section#who-we-are h2', "1. #{first_section}"
      assert_select 'section#who-we-are a[href^=?]', landing_code_of_conduct_path, text: code_of_conduct
      assert_select 'section#contact a[href=?]', 'mailto:organisers@rubycommunity.africa'
      assert_select 'section', count: 12
      notice = css_select('#privacy-summary, nav[aria-label], section').map(&:to_html).join
      assert_no_match(/translation missing|Who we are|What we collect/i, notice)
    end
  end

  test 'it says when guest registrations are deleted, in every language' do
    { en: 'about 4 weeks after the event', fr: "environ 4 semaines après l'événement", sw: 'takriban wiki 4 baada ya tukio' }.each do |locale, period|
      get landing_privacy_url(locale:)
      assert_select 'section#how-long', text: /#{period}/
    end
  end

  test 'it covers the ticketing site, in every language' do
    { en: 'Our ticketing site', fr: 'Notre site de billetterie', sw: 'Tovuti yetu ya tiketi' }.each do |locale, name|
      get landing_privacy_url(locale:)
      assert_select 'section#what-we-collect', text: /ticketing\.rubycommunity\.africa/
      assert_select 'section#services', text: /#{name}/
    end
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
