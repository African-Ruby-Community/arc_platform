# frozen_string_literal: true

require 'test_helper'

class TwoFactorCredentialTest < ActiveSupport::TestCase
  setup do
    @user = users(:member)
    @credential = TwoFactorCredential.for_setup(@user)
    freeze_time
    @codes = @credential.enable!(otp_for(@user))
    travel 1.minute
  end

  test 'a code from the app works once, with a little clock difference' do
    code = otp_for(@user)
    travel 30.seconds
    assert @credential.verify(code.insert(3, ' '))
    assert_not @credential.verify(code), 'already used'
    travel 5.minutes
    assert_not @credential.verify(code), 'too old'
  end

  test 'each backup code works once' do
    assert_equal 10, @codes.uniq.size
    assert @credential.verify(@codes.first.upcase)
    assert_not @credential.verify(@codes.first)
    assert_equal 9, @credential.backup_codes.size
    assert_not_includes @credential.backup_codes.join, @codes.second.delete('-')

    @credential.replace_backup_codes!
    assert_not @credential.verify(@codes.second), 'replaced'
  end

  test 'after 5 wrong codes, even a right one is refused for 15 minutes' do
    ['000000', nil, '', 'abc', @codes.first.reverse].each { |code| assert_not @credential.verify(code) }
    assert @credential.blocked?
    assert_not @credential.verify(otp_for(@user))
    assert_not @credential.verify(@codes.first)

    travel 16.minutes
    assert @credential.verify(@codes.first)
  end

  test 'the secret is encrypted, and in no JSON' do
    stored = TwoFactorCredential.connection.select_value("SELECT otp_secret FROM two_factor_credentials WHERE id = #{@credential.id}")
    assert_not_includes stored, @credential.otp_secret
    assert_empty @credential.as_json.keys & %w[otp_secret backup_codes]
    assert_not_includes @credential.inspect, @credential.otp_secret
  end

  test 'an unfinished setup keeps its secret for an hour, and accepts no codes to sign in' do
    other = users(:chapter_admin)
    credential = TwoFactorCredential.for_setup(other)
    secret = credential.otp_secret
    assert_equal secret, TwoFactorCredential.for_setup(other).otp_secret
    assert_not credential.verify(otp_for(other))
    travel 2.hours
    assert_not_equal secret, TwoFactorCredential.for_setup(other.reload).otp_secret
  end
end
