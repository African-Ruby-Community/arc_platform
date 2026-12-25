# frozen_string_literal: true

require 'application_system_test_case'

class TwoFactorSystemTest < ApplicationSystemTestCase
  test 'an organization admin sets it up, sees the backup codes, and signs in with one' do
    admin = users(:organization_admin)
    sign_in admin, two_factor: false
    visit events_url
    assert_selector '#two-factor-qr svg'
    fill_in 'code', with: otp_for(admin)
    find('#two-factor-form input[type=submit]').click
    code = first('#backup-codes li').text
    find('#backup-codes-saved').click
    assert_current_path events_path

    sign_in admin.reload, two_factor: false # another session
    TwoFactorCredential.update_all(enabled_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    visit events_url
    assert_current_path two_factor_challenge_path
    fill_in 'code', with: code
    find('#two-factor-form input[type=submit]').click
    assert_current_path events_path

    visit two_factor_url
    fill_in 'code', with: '000000'
    find('#turn-off-two-factor').click
    # Only on the answer: the page before it has the same form and status
    assert_selector '#flash_messages .alert-error', text: I18n.t('two_factor.wrong_code')
    assert admin.reload.two_factor_enabled?
  end
end
