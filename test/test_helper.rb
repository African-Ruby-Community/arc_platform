# frozen_string_literal: true

# Enable SimpleCov for coverage reporting
require 'simplecov'
SimpleCov.start

ENV['RAILS_ENV'] ||= 'test'
require_relative '../config/environment'
require 'rails/test_help'
require 'mocha/minitest'

# Base for all test cases
module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Load all fixtures in test/fixtures/*.yml
    fixtures :all

    # Include Devise test helpers
    include Devise::Test::IntegrationHelpers

    # Signs in past two-step sign-in, set up if the user must have it. With
    # two_factor: false, they still have to enter a code.
    def sign_in(user, two_factor: true, **)
      super(user, **)
      return unless two_factor

      enable_two_factor(user) if user.two_factor_mandatory? && !user.two_factor_enabled?
      Warden.on_next_request { |warden| TwoFactorSession.new(warden).pass! } if user.two_factor_enabled?
    end

    def enable_two_factor(user)
      TwoFactorCredential.for_setup(user).update!(enabled_at: Time.current)
      user.two_factor_credential
    end

    # The code the user's app shows now
    def otp_for(user)
      ROTP::TOTP.new(user.reload.two_factor_credential.otp_secret).now
    end

    # Shared test password
    TEST_PASSWORD = 'password-1234'

    # --- Common test helpers ---

    # Create and persist a test user with optional overrides.
    # Skips validations (e.g. github_username) to simplify setup.
    #
    # @param attrs [Hash] attributes to override defaults
    # @return [User] persisted test user
    def create_test_user(attrs = {})
      defaults = {
        email: 'user@example.com',
        password: TEST_PASSWORD,
        name: 'Test User',
        phone_number: '123-456-7890',
        confirmed_at: Time.current # mark user as confirmed
      }
      user = User.new(defaults.merge(attrs))
      user.save!(validate: false)
      user
    end
  end
end

# For integration (request) tests
module ActionDispatch
  class IntegrationTest
    # Stub Turnstile verification
    def with_turnstile(success:)
      TurnstileVerifier.any_instance.stubs(:verify).returns(success)
      yield
    ensure
      # reset after each test so it doesn't leak
      TurnstileVerifier.any_instance.unstub(:verify)
    end
  end
end

# Global mailer host so we don’t repeat in every test
ActionMailer::Base.default_url_options[:host] = 'localhost:3000'

# Helpers for talk proposal tests
module TalkProposalTestHelpers
  def open_cfp_event(**attrs)
    Event.create!({
      title: "CFP Event #{SecureRandom.hex(3)}", description: 'An event with an open CFP',
      start_datetime: 1.month.from_now, end_datetime: 1.month.from_now + 3.hours,
      status: 'published', event_type: 'meetup', chapter: chapters(:one),
      cfp_opens_at: 1.day.ago, cfp_closes_at: 1.week.from_now
    }.merge(attrs))
  end

  def proposal_attributes(**attrs)
    { title: 'Ractors in production', abstract: 'What we learned running Ractors.',
      details: 'Outline: ...', format: 'talk', level: 'intermediate',
      speaker_bio: 'Rubyist from Nairobi.', delivery: 'online', contact_email: 'speaker@example.com' }.merge(attrs)
  end

  def create_proposal(event:, user:, **attrs)
    TalkProposal.create!(proposal_attributes(**attrs).merge(event: event, user: user))
  end
end

module ActiveSupport
  class TestCase
    include TalkProposalTestHelpers
  end
end
