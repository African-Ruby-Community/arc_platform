# frozen_string_literal: true

require 'test_helper'

class TwoFactorTest < ActionDispatch::IntegrationTest
  setup do
    freeze_time
    @admin = users(:organization_admin)
  end

  def enter(code)
    post two_factor_challenge_url, params: { code: }
  end

  test 'organization admins set it up before anything else opens' do
    sign_in @admin, two_factor: false
    [root_url, events_url, edit_user_registration_url].each do |url|
      get url
      assert_redirected_to new_two_factor_url
    end
    get '/admin'
    follow_redirect! while response.redirect?
    assert_equal new_two_factor_path, path
    assert_select '#two-factor-qr svg'

    post two_factor_url, params: { code: '000000' }
    assert_response :unprocessable_content
    assert_emails(1) { post two_factor_url, params: { code: otp_for(@admin) } }
    assert_select '#backup-codes li', count: 10
    assert_select '#backup-codes-saved[href=?]', edit_user_registration_path
    assert_equal 'no-store', response.headers['Cache-Control']
    get '/admin'
    assert_response :success
  end

  test 'signing in with a password asks for the code, then goes where they were going' do
    @admin.update!(password: TEST_PASSWORD)
    enable_two_factor(@admin)
    get edit_user_registration_url
    with_turnstile(success: true) { post user_session_url, params: { user: { email: @admin.email, password: TEST_PASSWORD } } }
    follow_redirect!
    assert_redirected_to two_factor_challenge_url
    enter('123')
    assert_response :unprocessable_content
    get edit_user_registration_url
    assert_redirected_to two_factor_challenge_url

    enter(otp_for(@admin))
    assert_redirected_to edit_user_registration_path
    follow_redirect!
    assert_response :success
  end

  test 'signing in with GitHub asks for the code too' do
    enable_two_factor(@admin)
    @admin.update!(provider: 'github', uid: '4242')
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(provider: 'github', uid: '4242', info: { email: @admin.email, name: @admin.name, nickname: nil })
    post user_github_omniauth_authorize_url
    follow_redirect! while response.redirect? && path != two_factor_challenge_path
    assert_equal two_factor_challenge_path, path
    get '/admin'
    assert_redirected_to '/two_factor_challenge'
  ensure
    OmniAuth.config.mock_auth.delete(:github)
    OmniAuth.config.test_mode = false
  end

  test 'before the code, it can be neither replaced nor turned off, and the admin API is closed' do
    credential = enable_two_factor(@admin)
    sign_in @admin, two_factor: false
    get new_two_factor_url
    assert_redirected_to two_factor_url
    post two_factor_url, params: { code: otp_for(@admin) }
    follow_redirect!
    assert_redirected_to two_factor_challenge_url
    delete two_factor_url, params: { code: otp_for(@admin) }
    assert_redirected_to two_factor_challenge_url
    post backup_codes_two_factor_url, params: { code: otp_for(@admin) }
    assert_redirected_to two_factor_challenge_url
    post '/admin/api/data/chapters', params: { data: { name: 'Hacked' } }, as: :json
    assert_response :not_found
    assert_equal credential.otp_secret, @admin.reload.two_factor_credential.otp_secret
  end

  test 'signing out works before the code, and signing in again asks for a new one' do
    enable_two_factor(@admin)
    sign_in @admin, two_factor: false
    enter(otp_for(@admin))
    get edit_user_registration_url
    assert_response :success
    delete destroy_user_session_url
    sign_in @admin, two_factor: false
    get edit_user_registration_url
    assert_redirected_to two_factor_challenge_url
    delete destroy_user_session_url
    get edit_user_registration_url
    assert_redirected_to new_user_session_url
  end

  test 'members need nothing, but can turn it on, get new backup codes and turn it off' do
    member = users(:member)
    sign_in member
    get edit_user_registration_url
    assert_select '#two-factor-link[href=?]', two_factor_path
    get two_factor_url
    follow_redirect!
    post two_factor_url, params: { code: otp_for(member) }
    old = member.reload.two_factor_credential.backup_codes

    travel 1.minute
    post backup_codes_two_factor_url, params: { code: otp_for(member) }
    assert_select '#backup-codes li', count: 10
    assert_empty old & member.reload.two_factor_credential.backup_codes
    delete two_factor_url, params: { code: '000000' }
    assert_response :unprocessable_content
    travel 1.minute
    assert_emails(1) { delete two_factor_url, params: { code: otp_for(member) } }
    assert_not member.reload.two_factor_enabled?
    get edit_user_registration_url
    assert_response :success
  end

  test 'an organization admin resets it for someone else, who is told; others cannot' do
    member = users(:member)
    enable_two_factor(member)
    sign_in users(:chapter_admin)
    post member_two_factor_reset_url(member.profile_slug)
    assert member.reload.two_factor_enabled?

    sign_in @admin
    get member_url(member.profile_slug)
    assert_select '#reset-two-factor'
    assert_emails(1) { post member_two_factor_reset_url(member.profile_slug) }
    assert_equal [member.email], ActionMailer::Base.deliveries.last.to
    assert_not member.reload.two_factor_enabled?

    post member_two_factor_reset_url(@admin.profile_slug)
    assert @admin.reload.two_factor_enabled?, 'not their own: that needs a code'
  end

  test 'the admin does not show the credentials' do
    enable_two_factor(users(:member))
    sign_in @admin
    assert_raises(CanCan::AccessDenied) { get '/admin/api/data/two_factor_credentials' }
    get '/admin/api/data/users', params: { include: 'two_factor_credential' }
    assert_no_match(/otp_secret|backup_codes/, response.body)
  end

  test 'they are never sent to another site afterwards' do
    enable_two_factor(@admin)
    sign_in @admin, two_factor: false
    get '//evil.example/members'
    enter(otp_for(@admin))
    assert_match %r{\Ahttp://(www\.example\.com|localhost)}, response.location
    assert_no_match(%r{\Ahttps?://evil}, response.location)
  end

  test 'the pages and emails work in every language' do
    changes = %i[enabled disabled reset]
    { en: 'Two-step sign-in', fr: 'Connexion en deux étapes', sw: 'Kuingia kwa hatua mbili' }.each do |locale, title|
      credential = enable_two_factor(@admin)
      sign_in @admin, two_factor: false
      get two_factor_challenge_url(locale:)
      assert_select 'h1', title
      sign_in @admin
      get two_factor_url(locale:)
      assert_select 'h1', title
      assert_no_match(/translation.missing/i, css_select('main').to_html)
      credential.destroy!
      @admin.reload
      sign_in @admin, two_factor: false
      get new_two_factor_url(locale:)
      assert_no_match(/translation.missing/i, css_select('main').to_html)
      changes.each do |change|
        mail = I18n.with_locale(locale) { SecurityMailer.with(user: @admin, change:).two_factor_changed.message }
        assert_no_match(/translation.missing/i, mail.subject + mail.to_s)
      end
      delete destroy_user_session_url
    end
  end
end
