# frozen_string_literal: true

require 'test_helper'

class TurnstileVerifierTest < ActiveSupport::TestCase
  test "Cloudflare's test keys stand in when we have none, but never in production" do
    Rails.application.credentials.stubs(:dig).with(:cloudflare_turnstile, :site_key).returns(nil)
    assert_equal TurnstileVerifier::TEST_KEYS[:site_key], TurnstileVerifier.key(:site_key)

    Rails.stubs(:env).returns(ActiveSupport::EnvironmentInquirer.new('production'))
    assert_nil TurnstileVerifier.key(:site_key)
  end

  test 'our own keys are used when we have them' do
    Rails.application.credentials.stubs(:dig).with(:cloudflare_turnstile, :secret_key).returns('ours')

    assert_equal 'ours', TurnstileVerifier.key(:secret_key)
  end
end
