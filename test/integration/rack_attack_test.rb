# frozen_string_literal: true

require 'test_helper'

class RackAttackTest < ActionDispatch::IntegrationTest
  setup do
    @previous_store = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    Rack::Attack.enabled = true
    Rack::Attack.reset!
    GithubAccountVerifier.stubs(:exists?).returns(true)
  end

  teardown do
    Rack::Attack.enabled = false
    Rack::Attack.cache.store = @previous_store
  end

  def sign_up(index)
    with_turnstile(success: true) do
      post user_registration_path, params: {
        user: { email: "venue#{index}@example.com", name: "Attendee #{index}",
                password: 'password-1234', password_confirmation: 'password-1234' },
        'cf-turnstile-response': 'token'
      }
    end
  end

  test 'ten signups from one IP within an hour are not throttled' do
    10.times do |i|
      sign_up(i)
      assert_not_equal 429, response.status, "signup #{i + 1} was throttled"
    end
    assert_equal 10, User.where('email LIKE ?', 'venue%').count
  end

  test 'throttled requests get a friendly translated page' do
    20.times { |i| sign_up(i) }
    sign_up(21)

    assert_response :too_many_requests
    assert_match I18n.t('rate_limit.title'), response.body
    assert response.headers['Retry-After'].present?

    post user_registration_path, params: { locale: 'fr' }
    assert_response :too_many_requests
    assert_match I18n.t('rate_limit.title', locale: :fr), response.body
  end

  test 'talk proposal submissions are throttled per user' do
    event = open_cfp_event
    speaker = create_test_user(email: 'prolific@example.com')
    sign_in speaker

    10.times do |i|
      post event_talk_proposals_path(event), params: { talk_proposal: proposal_attributes(title: "Talk #{i}") }
      assert_not_equal 429, response.status
    end

    post event_talk_proposals_path(event), params: { talk_proposal: proposal_attributes(title: 'One too many') }
    assert_response :too_many_requests
  end
end
